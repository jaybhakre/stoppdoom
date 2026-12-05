import 'package:flutter/material.dart';

import '../../core/app_time_bridge.dart';
import '../../core/usage.dart';
import '../settings.dart' show showSaveError;
import '../usage_widgets.dart';
import 'app_time_widgets.dart';

class ManageAppsScreen extends StatefulWidget {
  const ManageAppsScreen({
    required this.scrollUsage,
    required this.saveFeed,
    super.key,
  });

  final Usage? scrollUsage;
  final Future<bool> Function(Feed, bool) saveFeed;

  @override
  State<ManageAppsScreen> createState() => _ManageAppsScreenState();
}

class _ManageAppsScreenState extends State<ManageAppsScreen>
    with WidgetsBindingObserver {
  static const bridge = AppTimeBridge();
  AppTimeData? data;
  var query = '';
  var unavailable = false;
  var scrollSaving = false;
  final saving = <String>{};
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
      final snapshot = await bridge.read(allApps: true);
      if (!mounted || request != revision) return;
      setState(() {
        data = snapshot;
        unavailable = false;
      });
    } on Exception {
      if (!mounted || request != revision) return;
      setState(() => unavailable = true);
    }
  }

  Future<void> select(TrackedApp app, bool selected) async {
    setState(() => saving.add(app.id));
    try {
      await bridge.select(app.id, selected);
      await refresh();
    } on Exception {
      if (mounted) showSaveError(context);
    } finally {
      if (mounted) setState(() => saving.remove(app.id));
    }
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
    final scroll = widget.scrollUsage;
    final needle = query.trim().toLowerCase();
    final matches = snapshot?.apps
        .where(
          (app) =>
              app.name.toLowerCase().contains(needle) ||
              app.id.toLowerCase().contains(needle),
        )
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Manage Apps')),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                  sliver: SliverList.list(
                    children: [
                      const Caption(
                        'Stoppdoom records app time only for apps you select.',
                      ),
                      const SizedBox(height: 12),
                      if (snapshot != null && snapshot.status != null) ...[
                        AppTimeAccess(
                          snapshot,
                          openUsageAccess: openUsageAccess,
                        ),
                        const SizedBox(height: 12),
                      ],
                      if (scroll != null && needle.isEmpty) ...[
                        Card(
                          margin: EdgeInsets.zero,
                          child: ExpansionTile(
                            title: const Text('Scroll tracking'),
                            subtitle: const Text(
                              'Reels and Shorts view counts',
                            ),
                            children: [
                              for (final feed in Feed.values)
                                SwitchListTile(
                                  title: Text(feed.app),
                                  subtitle: Text(feed.label),
                                  value: scroll.budgets[feed]!.enabled,
                                  onChanged: scrollSaving
                                      ? null
                                      : (value) async {
                                          setState(() => scrollSaving = true);
                                          final saved = await widget.saveFeed(
                                            feed,
                                            value,
                                          );
                                          if (!mounted) return;
                                          setState(() => scrollSaving = false);
                                          if (!saved && context.mounted) {
                                            showSaveError(context);
                                          }
                                        },
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      TextField(
                        decoration: const InputDecoration(
                          labelText: 'Search installed apps',
                          prefixIcon: Icon(Icons.search),
                        ),
                        onChanged: (value) => setState(() => query = value),
                      ),
                      if (unavailable) ...[
                        const Caption('Installed apps are unavailable.'),
                        OutlinedButton(
                          onPressed: refresh,
                          child: const Text('Retry'),
                        ),
                      ] else if (snapshot == null)
                        const Padding(
                          padding: EdgeInsets.only(top: 20),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      else if (matches!.isEmpty)
                        const Padding(
                          padding: EdgeInsets.only(top: 12),
                          child: Caption('No matching apps.'),
                        ),
                    ],
                  ),
                ),
                if (matches != null)
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                    sliver: SliverList.builder(
                      itemCount: matches.length,
                      itemBuilder: (context, index) {
                        final app = matches[index];
                        return Card(
                          key: ValueKey(app.id),
                          margin: const EdgeInsets.only(bottom: 8),
                          child: SwitchListTile(
                            secondary: AppTimeIcon(app.id),
                            title: Text(app.name),
                            subtitle: Text(app.id),
                            value: app.selected,
                            onChanged:
                                saving.contains(app.id) ||
                                    snapshot?.supported != true
                                ? null
                                : (value) => select(app, value),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
