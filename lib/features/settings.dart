import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MissingPluginException;

import '../core/native_bridge.dart';
import '../core/setup_bridge.dart';
import '../core/usage.dart';
import 'doom_sounds.dart';
import 'mindfulness_activities.dart';
import 'setup/data_controls.dart';
import 'time/civil_time.dart';
import 'time/date_of_birth_picker.dart';
import 'usage_widgets.dart';

void showSaveError(BuildContext context) {
  ScaffoldMessenger.of(
    context,
  ).showSnackBar(const SnackBar(content: Text('Could not save this setting.')));
}

Future<bool?> _confirmAccessibility(BuildContext context) => showDialog<bool>(
  context: context,
  builder: (context) => AlertDialog(
    title: const Text('Enable tracking'),
    scrollable: true,
    content: const Text(
      'Stoppdoom uses Android accessibility to identify the active app, show '
      'configured interventions, and read visible control structure in Instagram '
      'and YouTube. Tracking data stays on this device. You can turn off '
      'Stoppdoom in Android Accessibility settings at any time.',
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, true),
        child: const Text('Agree and open settings'),
      ),
    ],
  ),
);

Future<void> openTrackingAccessibility(
  BuildContext context,
  NativeBridge bridge, {
  required bool enabling,
}) async {
  if (enabling && await _confirmAccessibility(context) != true) return;
  if (!context.mounted) return;
  try {
    await bridge.openProbeSettings();
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open Accessibility settings.'),
        ),
      );
    }
  }
}

enum SettingsSection {
  tracking('Tracking', Icons.track_changes_rounded),
  personalization('Personalization', Icons.palette_outlined),
  time('Time settings', Icons.schedule_rounded),
  privacy('Data & privacy', Icons.privacy_tip_outlined);

  const SettingsSection(this.title, this.icon);

  final String title;
  final IconData icon;
}

class SettingsHome extends StatelessWidget {
  const SettingsHome({required this.openSection, super.key});

  final ValueChanged<SettingsSection> openSection;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Settings')),
    body: SafeArea(
      top: false,
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 640,
                minHeight: (constraints.maxHeight - 20)
                    .clamp(0.0, double.infinity)
                    .toDouble(),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Card(
                        margin: EdgeInsets.zero,
                        child: Column(
                          children: [
                            for (final section in SettingsSection.values) ...[
                              if (section != SettingsSection.values.first)
                                const Divider(
                                  height: 1,
                                  indent: 68,
                                  endIndent: 16,
                                ),
                              SettingsLink(
                                icon: section.icon,
                                label: section.title,
                                onTap: () => openSection(section),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      const _HelpAndFeedback(),
                      const SizedBox(height: 12),
                      const _SupportSection(),
                    ],
                  ),
                  const Padding(
                    padding: EdgeInsets.only(top: 28),
                    child: _SettingsFooter(),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

Future<void> _openSettingsLink(
  BuildContext context,
  SettingsExternalLink link,
) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await const SetupBridge().openSettingsLink(link);
  } on MissingPluginException {
    if (!context.mounted) return;
    messenger.showSnackBar(
      const SnackBar(content: Text('Update Stoppdoom to open this link.')),
    );
  } catch (_) {
    if (!context.mounted) return;
    messenger.showSnackBar(
      const SnackBar(content: Text('Could not open the link in your browser.')),
    );
  }
}

class _HelpAndFeedback extends StatelessWidget {
  const _HelpAndFeedback();

  @override
  Widget build(BuildContext context) {
    void openFeedback() => _openSettingsLink(
      context,
      SettingsExternalLink.feedback,
    );

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Semantics(
                header: true,
                child: Text(
                  'Help & Feedback',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
            ),
            SettingsLink(
              icon: Icons.chat_bubble_outline_rounded,
              label: 'Share feedback',
              subtitle: 'Ideas, suggestions and general feedback.',
              trailingIcon: Icons.open_in_new_rounded,
              compact: true,
              onTap: openFeedback,
            ),
            const Divider(height: 1, indent: 60, endIndent: 16),
            SettingsLink(
              icon: Icons.bug_report_outlined,
              label: 'Report a bug',
              subtitle: 'Help us improve Stoppdoom.',
              trailingIcon: Icons.open_in_new_rounded,
              compact: true,
              onTap: openFeedback,
            ),
          ],
        ),
      ),
    );
  }
}

class _SupportSection extends StatelessWidget {
  const _SupportSection();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: const SettingsLink(
              icon: Icons.favorite_border_rounded,
              label: 'Support Stoppdoom',
              subtitle: 'Help keep Stoppdoom free and independent.',
            ),
          ),
          const Divider(height: 1, indent: 16, endIndent: 16),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                for (final (page, icon, title, subtitle) in const [
                  (
                    SettingsExternalLink.kulhad,
                    Icons.emoji_food_beverage_outlined,
                    'Buy me a chai',
                    'UPI · India',
                  ),
                  (
                    SettingsExternalLink.coffee,
                    Icons.coffee_outlined,
                    'Buy me a coffee',
                    'International',
                  ),
                ]) ...[
                  if (page == SettingsExternalLink.coffee)
                    const SizedBox(height: 8),
                  Material(
                    color: colors.surfaceContainerHigh,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: colors.outlineVariant),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: SettingsLink(
                      icon: icon,
                      label: title,
                      subtitle: subtitle,
                      trailingIcon: Icons.open_in_new_rounded,
                      compact: true,
                      onTap: () => _openSettingsLink(context, page),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingsFooter extends StatefulWidget {
  const _SettingsFooter();

  @override
  State<_SettingsFooter> createState() => _SettingsFooterState();
}

class _SettingsFooterState extends State<_SettingsFooter> {
  late final _status = const SetupBridge().status();

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(
        'stoppdoom.',
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
      FutureBuilder(
        future: _status,
        builder: (context, snapshot) => switch (snapshot.data?.version) {
          final String version => Caption('v$version Beta'),
          null => const SizedBox.shrink(),
        },
      ),
    ],
  );
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    required this.section,
    required this.bridge,
    required this.configuration,
    required this.openManageApps,
    required this.saveTheme,
    required this.saveIsland,
    required this.saveDateOfBirth,
    super.key,
  });

  final SettingsSection section;
  final NativeBridge bridge;
  final Usage? configuration;
  final VoidCallback openManageApps;
  final Future<bool> Function(String) saveTheme;
  final Future<bool> Function(bool) saveIsland;
  final Future<bool> Function(DateTime?) saveDateOfBirth;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen>
    with WidgetsBindingObserver {
  late Future<bool> readiness = widget.bridge.trackingReady();
  bool saving = false;
  @override
  void initState() {
    super.initState();
    if (widget.section == SettingsSection.tracking) {
      WidgetsBinding.instance.addObserver(this);
    }
  }

  @override
  void dispose() {
    if (widget.section == SettingsSection.tracking) {
      WidgetsBinding.instance.removeObserver(this);
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      setState(() => readiness = widget.bridge.trackingReady());
    }
  }

  Future<void> save(Future<bool> Function() operation) async {
    setState(() => saving = true);
    final saved = await operation();
    if (!mounted) return;
    setState(() => saving = false);
    if (!saved) showSaveError(context);
  }

  Future<void> changeDateOfBirth(
    DateTime? current, {
    bool remove = false,
  }) async {
    if (saving) return;
    setState(() => saving = true);
    try {
      DateTime? date;
      if (remove) {
        if (await confirmDateOfBirthRemoval() != true || !mounted) return;
      } else {
        final today = CivilClock(await widget.bridge.civilClock()).today;
        if (!mounted) return;
        date = await pickDateOfBirth(context, today: today, current: current);
        if (date == null || !mounted) return;
      }
      final saved = await widget.saveDateOfBirth(date);
      if (!saved && mounted) showSaveError(context);
    } catch (_) {
      if (mounted) showSaveError(context);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<bool?> confirmDateOfBirthRemoval() => showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Remove date of birth?'),
      content: const Text(
        'This clears your saved date and hides your age on Time.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Remove'),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.section.title)),
    body: ScreenList(switch (widget.section) {
      SettingsSection.tracking => _tracking(),
      SettingsSection.personalization => _personalization(),
      SettingsSection.time => _time(),
      SettingsSection.privacy => const [DataControls()],
    }),
  );

  List<Widget> _tracking() => [
    const BudgetNotificationSetting(),
    Panel(
      child: FutureBuilder(
        future: readiness,
        builder: (context, snapshot) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              snapshot.hasError
                  ? 'Tracking status unavailable'
                  : !snapshot.hasData
                  ? 'Checking tracking status…'
                  : snapshot.data!
                  ? 'Tracking active'
                  : 'Tracking inactive',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Stoppdoom accessibility'),
              subtitle: const Text(
                'Opens Android Accessibility settings',
              ),
              value: snapshot.data == true,
              onChanged: snapshot.connectionState == ConnectionState.done
                  ? (enabled) =>
                        openTrackingAccessibility(
                          context,
                          widget.bridge,
                          enabling: enabled,
                        )
                  : null,
            ),
          ],
        ),
      ),
    ),
    Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        title: const Text('Tracked apps'),
        subtitle: const Text('Manage app time and scroll tracking'),
        trailing: const Icon(Icons.chevron_right),
        onTap: widget.openManageApps,
      ),
    ),
    Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        title: const Text('Mindfulness Activities'),
        subtitle: const Text('Exercises for Scroll and Time Pause Points'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) =>
                MindfulnessActivitiesScreen(bridge: widget.bridge),
          ),
        ),
      ),
    ),
  ];

  List<Widget> _personalization() {
    final data = widget.configuration;
    return [
      if (data != null) ...[
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Appearance', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, constraints) {
                  final textSize = MediaQuery.textScalerOf(context).scale(14);
                  final stack = constraints.maxWidth < 276 || textSize > 19;
                  return SegmentedButton<String>(
                    direction: stack ? Axis.vertical : Axis.horizontal,
                    expandedInsets: EdgeInsets.zero,
                    showSelectedIcon: false,
                    style: const ButtonStyle(
                      minimumSize: WidgetStatePropertyAll(Size(0, 48)),
                      padding: WidgetStatePropertyAll(
                        EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                      ),
                    ),
                    segments: const [
                      ButtonSegment(
                        value: 'system',
                        icon: Icon(Icons.brightness_auto_outlined),
                        label: Text('System'),
                        tooltip: 'Follow device appearance',
                      ),
                      ButtonSegment(
                        value: 'light',
                        icon: Icon(Icons.light_mode_outlined),
                        label: Text('Light'),
                      ),
                      ButtonSegment(
                        value: 'dark',
                        icon: Icon(Icons.dark_mode_outlined),
                        label: Text('Dark'),
                      ),
                    ],
                    selected: {data.theme},
                    onSelectionChanged: saving
                        ? null
                        : (selection) =>
                              save(() => widget.saveTheme(selection.single)),
                  );
                },
              ),
            ],
          ),
        ),
        Card(
          margin: EdgeInsets.zero,
          child: SwitchListTile(
            title: const Text('Doom Island'),
            subtitle: const Text('Show daily progress in Reels and Shorts'),
            value: data.island,
            onChanged: saving
                ? null
                : (enabled) => save(() => widget.saveIsland(enabled)),
          ),
        ),
      ] else
        const Panel(
          child: Caption('Appearance and Doom Island are unavailable.'),
        ),
      Card(
        margin: EdgeInsets.zero,
        child: ListTile(
          title: const Text('Doom Sounds'),
          subtitle: const Text('Discipline cues and previews'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => const DoomSoundsScreen()),
          ),
        ),
      ),
    ];
  }

  List<Widget> _time() {
    final data = widget.configuration;
    if (data == null) {
      return const [Panel(child: Caption('Date of birth settings unavailable.'))];
    }
    final dob = DateTime.tryParse(data.dob ?? '');
    return [
      Card(
        margin: EdgeInsets.zero,
        child: Column(
          children: [
            SwitchListTile(
              title: const Text('Show age in Time'),
              subtitle: const Text(
                'Uses your date of birth to show completed years',
              ),
              value: dob != null,
              onChanged: saving
                  ? null
                  : (enabled) => changeDateOfBirth(dob, remove: !enabled),
            ),
            if (dob != null)
              ListTile(
                title: const Text('Edit date of birth'),
                trailing: const Icon(Icons.edit_outlined),
                onTap: saving ? null : () => changeDateOfBirth(dob),
              ),
          ],
        ),
      ),
    ];
  }
}
