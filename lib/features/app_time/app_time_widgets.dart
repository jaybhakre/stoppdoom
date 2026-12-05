import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/app_time_bridge.dart';
import '../../core/usage.dart';
import '../usage_widgets.dart';

String appDuration(int milliseconds) {
  final minutes = milliseconds ~/ 60000;
  return minutes < 60
      ? durationLabel(milliseconds)
      : '${minutes ~/ 60}h ${minutes % 60}m';
}

String appTimeMinutes(int minutes) {
  if (minutes < 60) return '$minutes min';
  final hours = minutes ~/ 60;
  final remainder = minutes % 60;
  return remainder == 0 ? '$hours h' : '$hours h $remainder min';
}

class AppTimeIcon extends StatefulWidget {
  const AppTimeIcon(
    this.packageId, {
    this.fallback = Icons.apps_outlined,
    this.placeholder,
    this.size = 34,
    super.key,
  });

  final String packageId;
  final IconData fallback;
  final Widget? placeholder;
  final double size;

  @override
  State<AppTimeIcon> createState() => _AppTimeIconState();
}

class _AppTimeIconState extends State<AppTimeIcon> {
  late Future<Uint8List?> icon = const AppTimeBridge().icon(widget.packageId);

  @override
  void didUpdateWidget(covariant AppTimeIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.packageId != widget.packageId) {
      icon = const AppTimeBridge().icon(widget.packageId);
    }
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: widget.size,
    child: FutureBuilder<Uint8List?>(
      future: icon,
      builder: (context, snapshot) {
        final bytes = snapshot.data;
        return bytes == null || bytes.isEmpty
            ? widget.placeholder ?? Icon(widget.fallback)
            : ExcludeSemantics(
                child: Image.memory(
                  bytes,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) =>
                      widget.placeholder ?? Icon(widget.fallback),
                ),
              );
      },
    ),
  );
}

class AppTimeAccess extends StatelessWidget {
  const AppTimeAccess(this.data, {required this.openUsageAccess, super.key});

  final AppTimeData data;
  final VoidCallback openUsageAccess;

  @override
  Widget build(BuildContext context) {
    final status = data.status;
    if (status == null) return const SizedBox.shrink();
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Caption(status),
          if (data.supported && !data.permission) ...[
            const SizedBox(height: 6),
            OutlinedButton(
              onPressed: openUsageAccess,
              child: const Text('Open Usage Access settings'),
            ),
          ],
        ],
      ),
    );
  }
}
