import 'package:agecalculator/services/link_opener.dart';
import 'package:flutter/material.dart';

/// Shown instead of the app when the owner requires a newer build.
///
/// Saved events stay on the phone, and reminders and the home screen
/// widget keep working; only the app's screens wait for the update.
class UpdateRequiredScreen extends StatelessWidget {
  const UpdateRequiredScreen({super.key, this.openLink = openLinkExternally});

  final LinkOpener openLink;

  Future<void> _update(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    if (await openLink(playStoreLink)) return;
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        const SnackBar(
          content: Text("Couldn't open Google Play. Please update from there."),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(
                    Icons.system_update_rounded,
                    size: 64,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Update needed',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'This version of Age Calculator is no longer supported. '
                    'Your events are safe on this phone and will be here '
                    'after you update.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 24),
                  FilledButton.icon(
                    onPressed: () => _update(context),
                    icon: const Icon(Icons.open_in_new_rounded),
                    label: const Text('Update on Google Play'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
