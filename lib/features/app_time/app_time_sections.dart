import 'package:flutter/material.dart';

import '../../app/motion.dart';
import '../../core/app_time_bridge.dart';
import '../settings.dart' show showSaveError;
import '../usage_widgets.dart';
import 'app_time_editor.dart';
import 'app_time_widgets.dart';

class AppTimeSections extends StatefulWidget {
  const AppTimeSections({required this.openManageApps, super.key});

  final Future<void> Function() openManageApps;

  @override
  State<AppTimeSections> createState() => _AppTimeSectionsState();
}

class _AppTimeSectionsState extends State<AppTimeSections>
    with WidgetsBindingObserver {
  static const bridge = AppTimeBridge();
  AppTimeData? data;
  bool failed = false;
  int revision = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) refresh();
  }

  Future<void> refresh() async {
    final request = ++revision;
    try {
      final snapshot = await bridge.read();
      if (!mounted || request != revision) return;
      setState(() {
        data = snapshot;
        failed = false;
      });
    } on Exception {
      if (!mounted || request != revision) return;
      setState(() => failed = true);
    }
  }

  Future<void> edit(TrackedApp app) async {
    final saved = await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => AppTimeEditor(app)));
    if (saved == true && mounted) await refresh();
  }

  Future<void> openUsageAccess() async {
    try {
      await bridge.openUsageAccess();
    } on Exception {
      if (mounted) showSaveError(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = data;
    final apps = snapshot?.apps.where((app) => app.selected).toList() ?? [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Managed apps',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            TextButton.icon(
              onPressed: () async {
                await widget.openManageApps();
                if (mounted) await refresh();
              },
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Add app'),
            ),
          ],
        ),
        if (failed)
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Caption('App usage is unavailable.'),
                OutlinedButton(onPressed: refresh, child: const Text('Retry')),
              ],
            ),
          )
        else if (snapshot == null)
          const Center(child: CircularProgressIndicator())
        else ...[
          if (snapshot.status != null) ...[
            AppTimeAccess(snapshot, openUsageAccess: openUsageAccess),
            const SizedBox(height: 12),
          ],
          if (apps.isEmpty)
            const Panel(
              child: Caption(
                'Add an app to track its time and set pause points.',
              ),
            ),
          for (final app in apps) ...[
            _ManagedAppCard(
              app,
              key: ValueKey(app.id),
              ready: snapshot.sourceReady,
              onPressed: () => edit(app),
            ),
            const SizedBox(height: 10),
          ],
        ],
      ],
    );
  }
}

class _ManagedAppCard extends StatelessWidget {
  const _ManagedAppCard(
    this.app, {
    required this.ready,
    required this.onPressed,
    super.key,
  });

  final TrackedApp app;
  final bool ready;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final limit = app.limitMinutes;
    final interval = app.sessionPauseMinutes;
    final allowance = limit == null ? 'No daily limit' : appTimeMinutes(limit);
    final used = appDuration(app.usageMs);
    final usage = !ready
        ? 'Usage unavailable · $allowance'
        : limit == null
        ? '$used today · $allowance'
        : '$used / $allowance today';
    return PressFeedback(
      child: Card(
        margin: EdgeInsets.zero,
        child: InkWell(
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    AppTimeIcon(app.id),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(app.name, style: theme.textTheme.titleSmall),
                          Caption(usage),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Icon(Icons.chevron_right_rounded),
                  ],
                ),
                if (limit != null && ready) ...[
                  const SizedBox(height: 10),
                  ExcludeSemantics(
                    child: Meter(app.usageMs, limit * 60000, label: usage),
                  ),
                ],
                const SizedBox(height: 10),
                if (app.canIntervene)
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      _PauseStatus(
                        icon: app.entryPause
                            ? Icons.login_rounded
                            : Icons.block_outlined,
                        text: app.entryPause ? 'On opening' : 'On opening off',
                      ),
                      _PauseStatus(
                        icon: interval == null
                            ? Icons.timer_off_outlined
                            : Icons.timer_outlined,
                        text: interval == null
                            ? 'During usage off'
                            : 'Every ${appTimeMinutes(interval)}',
                      ),
                    ],
                  )
                else
                  const Caption('Pause points unavailable'),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PauseStatus extends StatelessWidget {
  const _PauseStatus({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16),
            const SizedBox(width: 6),
            Flexible(child: Text(text, style: theme.textTheme.labelMedium)),
          ],
        ),
      ),
    );
  }
}
