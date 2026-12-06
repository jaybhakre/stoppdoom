import 'package:flutter/material.dart';

import '../../core/native_bridge.dart';

Future<void> openTrackingAccessibility(
  BuildContext context,
  NativeBridge bridge, {
  required bool enabling,
}) async {
  if (enabling) {
    final agreed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Accessibility disclosure'),
        scrollable: true,
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Stoppdoom uses Android Accessibility to identify the foreground '
              'app and show the limits and pauses you configure for selected apps.',
            ),
            SizedBox(height: 12),
            Text(
              'In Instagram and YouTube, it checks visible control structure '
              'and scroll positions to recognize Reels and Shorts and count '
              'views. It does not read message or password text or capture screenshots.',
            ),
            SizedBox(height: 12),
            Text(
              'Stoppdoom can show Doom Island or a pause over another app. '
              'If you choose Leave, it can use Android Back or Home to leave the feed or app.',
            ),
            SizedBox(height: 12),
            Text(
              'Tracking history is stored on this device. Stoppdoom does not '
              'send it to the developer. You can decline, or turn off Stoppdoom '
              'in Android Accessibility settings at any time.',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Agree and open settings'),
          ),
        ],
      ),
    );
    if (agreed != true) return;
  }

  if (context.mounted) {
    await bridge.openProbeSettings(acceptedDisclosure: enabling);
  }
}
