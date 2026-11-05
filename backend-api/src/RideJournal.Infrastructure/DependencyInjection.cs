using System.Text;
using RideJournal.Application.Interfaces;
using RideJournal.Domain.Interfaces;
using RideJournal.Infrastructure.Persistence;
using RideJournal.Infrastructure.Repositories;
using RideJournal.Infrastructure.Services;
using RideJournal.Infrastructure.Settings;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Microsoft.IdentityModel.Tokens;

namespace RideJournal.Infrastructure;

public static class DependencyInjection
{
    public static IServiceCollection AddInfrastructure(
        this IServiceCollection services,
        IConfiguration configuration)
    {
        // Settings
        services.Configure<MongoDbSettings>(configuration.GetSection("MongoDb"));
        services.Configure<JwtSettings>(configuration.GetSection("Jwt"));
        services.Configure<GoogleAuthSettings>(configuration.GetSection("GoogleAuth"));
        services.Configure<RideEvaluationSettings>(configuration.GetSection("RideEvaluation"));

        // Validated rather than merely bound: an empty PublicBaseUrl still binds
        // happily and yields share links like "/ride/{token}" — relative, silently
        // unopenable for the recipient, and only discovered once someone sends one.
        // Refusing to start is the cheaper failure.
        services.AddOptions<AppSettings>()
            .Bind(configuration.GetSection("App"))
            .Validate(
                settings => Uri.TryCreate(settings.PublicBaseUrl, UriKind.Absolute, out var uri)
                            && (uri.Scheme == Uri.UriSchemeHttp || uri.Scheme == Uri.UriSchemeHttps),
                "App:PublicBaseUrl must be an absolute http(s) URL — share links are "
                + "built from it and are unusable without a host.")
            .ValidateOnStart();

        // MongoDB
        services.AddSingleton<MongoDbContext>();

        // Repositories
        services.AddScoped<IUserRepository, UserRepository>();
        services.AddScoped<IRideRepository, RideRepository>();
        services.AddScoped<IFollowRepository, FollowRepository>();
        services.AddScoped<IRefreshTokenRepository, RefreshTokenRepository>();

        // Services
        services.AddScoped<IJwtService, JwtService>();
        services.AddScoped<IPasswordHasher, PasswordHasher>();
        services.AddHttpClient<IGoogleAuthService, GoogleAuthService>();
        services.AddSingleton<IShareTokenGenerator, ShareTokenGenerator>();
        services.AddSingleton<IShareLinkBuilder, ShareLinkBuilder>();

        // Singleton, and registered before the worker that reads it: the queue is
        // the hint channel, so a scoped registration would give the producer and
        // the consumer different channels and every hint would be lost.
        services.AddSingleton<IRideEvaluationQueue, ChannelRideEvaluationQueue>();
        services.AddHostedService<RideEvaluationBackgroundService>();

        // JWT Authentication
        var jwtSettings = configuration.GetSection("Jwt").Get<JwtSettings>()!;
        services.AddAuthentication(options =>
        {
            options.DefaultAuthenticateScheme = JwtBearerDefaults.AuthenticationScheme;
            options.DefaultChallengeScheme = JwtBearerDefaults.AuthenticationScheme;
        })
        .AddJwtBearer(options =>
        {
            options.TokenValidationParameters = new TokenValidationParameters
            {
                ValidateIssuer = true,
                ValidateAudience = true,
                ValidateLifetime = true,
                ValidateIssuerSigningKey = true,
                ValidIssuer = jwtSettings.Issuer,
                ValidAudience = jwtSettings.Audience,
                IssuerSigningKey = new SymmetricSecurityKey(
                    Encoding.UTF8.GetBytes(jwtSettings.Secret)),
                ClockSkew = TimeSpan.Zero
            };
        });

        services.AddAuthorization();

        return services;
    }
}
