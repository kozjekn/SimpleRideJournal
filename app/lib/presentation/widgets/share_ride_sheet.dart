import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

/// Share options for one ride.
///
/// Shown as a sheet rather than acting immediately, because creating a link is
/// not a neutral act: it makes a private ride readable by anyone holding the
/// URL, and the sheet is where that is stated.
class ShareRideSheet extends StatefulWidget {
  final String rideName;
  final Future<String> Function() createLink;
  final Future<void> Function() revokeLink;

  const ShareRideSheet({
    super.key,
    required this.rideName,
    required this.createLink,
    required this.revokeLink,
  });

  static Future<void> show(
    BuildContext context, {
    required String rideName,
    required Future<String> Function() createLink,
    required Future<void> Function() revokeLink,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => ShareRideSheet(
        rideName: rideName,
        createLink: createLink,
        revokeLink: revokeLink,
      ),
    );
  }

  @override
  State<ShareRideSheet> createState() => _ShareRideSheetState();
}

class _ShareRideSheetState extends State<ShareRideSheet> {
  String? _link;
  bool _busy = false;
  String? _error;

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Share this ride', style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(
              'Anyone with the link can see this ride. It stays out of your '
              'followers feed either way.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 20),

            if (_error != null) ...[
              Text(
                _error!,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: theme.colorScheme.error),
              ),
              const SizedBox(height: 12),
            ],

            if (_link == null)
              FilledButton.icon(
                onPressed: _busy
                    ? null
                    : () => _run(() async {
                          final link = await widget.createLink();
                          if (mounted) setState(() => _link = link);
                        }),
                icon: const Icon(Icons.link),
                label: Text(_busy ? 'Creating link…' : 'Create link'),
              )
            else ...[
              SelectableText(_link!, style: theme.textTheme.bodySmall),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => SharePlus.instance.share(
                  ShareParams(uri: Uri.parse(_link!), subject: widget.rideName),
                ),
                icon: const Icon(Icons.ios_share),
                label: const Text('Share link'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: _link!));
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Link copied')),
                  );
                },
                icon: const Icon(Icons.copy),
                label: const Text('Copy link'),
              ),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: _busy
                    ? null
                    : () => _run(() async {
                          await widget.revokeLink();
                          if (mounted) setState(() => _link = null);
                        }),
                icon: const Icon(Icons.link_off),
                label: const Text('Revoke link'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
