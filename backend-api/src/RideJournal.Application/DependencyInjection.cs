using RideJournal.Application.Behaviors;
using RideJournal.Application.Interfaces;
using RideJournal.Application.Services;
using FluentValidation;
using MediatR;
using Microsoft.Extensions.DependencyInjection;

namespace RideJournal.Application;

public static class DependencyInjection
{
    public static IServiceCollection AddApplication(this IServiceCollection services)
    {
        var assembly = typeof(DependencyInjection).Assembly;

        services.AddMediatR(cfg => cfg.RegisterServicesFromAssembly(assembly));
        services.AddAutoMapper(assembly);
        services.AddValidatorsFromAssembly(assembly);
        services.AddTransient(typeof(IPipelineBehavior<,>), typeof(ValidationBehavior<,>));

        // Evaluation pipeline. The two pipes and the outline generator are pure
        // functions over a track, so they are singletons; the pipeline itself is
        // scoped because it takes a repository.
        services.AddSingleton<IRoutePointNormalizer, RoutePointNormalizer>();
        services.AddSingleton<IRideSummaryEvaluator, RideSummaryEvaluator>();
        services.AddSingleton<IRouteOutlineGenerator, RouteOutlineGenerator>();
        services.AddScoped<IRideEvaluationPipeline, RideEvaluationPipeline>();

        return services;
    }
}
