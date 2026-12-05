import 'package:flutter/material.dart';

import '../../app/motion.dart';
import '../../core/app_time_bridge.dart';
import '../limit_sheets.dart';
import '../settings.dart' show showSaveError;
import '../usage_widgets.dart' show Caption;
import 'app_time_widgets.dart';

class AppTimeEditor extends StatefulWidget {
  const AppTimeEditor(this.app, {super.key});

  final TrackedApp app;

  @override
  State<AppTimeEditor> createState() => _AppTimeEditorState();
}

class _AppTimeEditorState extends State<AppTimeEditor> {
  late bool limitEnabled = widget.app.limitMinutes != null;
  late int limit = widget.app.limitMinutes ?? 30;
  late bool strict = widget.app.canIntervene && widget.app.strict;
  late bool entry = widget.app.canIntervene && widget.app.savedEntryPause;
  late int? session = widget.app.canIntervene
      ? widget.app.savedSessionPauseMinutes
      : null;
  late bool? pausePointsEnabled = widget.app.canIntervene
      ? widget.app.pausePointsEnabled
      : null;
  bool saving = false;

  bool get pausesEnabled => pausePointsEnabled ?? (entry || session != null);

  void changePauses(bool enabled) {
    setState(() {
      if (enabled && pausePointsEnabled == null && !entry && session == null) {
        session = 5;
      }
      pausePointsEnabled = enabled;
    });
  }

  void changeEntry(bool enabled) {
    setState(() {
      entry = enabled;
      pausePointsEnabled = true;
    });
  }

  Future<void> changeSession() async {
    final minutes = await showSessionIntervalSheet(context, session);
    if (!mounted || saving || minutes == null) return;
    setState(() {
      session = minutes == 0 ? null : minutes;
      pausePointsEnabled = true;
    });
  }

  Future<void> editLimit() async {
    final minutes = await showDailyLimitSheet(context, limit);
    if (mounted && minutes != null) setState(() => limit = minutes);
  }

  Future<void> save() async {
    if (saving) return;
    setState(() => saving = true);
    try {
      await const AppTimeBridge().configure(
        widget.app.id,
        limitMinutes: limitEnabled ? limit : null,
        strict: limitEnabled && strict,
        entryPause: entry,
        sessionPauseMinutes: session,
        pausePointsEnabled: pausePointsEnabled,
      );
      if (mounted) Navigator.of(context).pop(true);
    } on Exception {
      if (!mounted) return;
      setState(() => saving = false);
      showSaveError(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopScope(
      canPop: !saving,
      child: Scaffold(
        appBar: AppBar(
          toolbarHeight: 52,
          automaticallyImplyLeading: false,
          leading: saving
              ? null
              : Center(
                  child: IconButton.filledTonal(
                    tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                    onPressed: () => Navigator.maybePop(context),
                    icon: const Icon(Icons.arrow_back_rounded, size: 20),
                  ),
                ),
        ),
        body: SafeArea(
          top: false,
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                children: [
                  Center(child: AppTimeIcon(widget.app.id, size: 88)),
                  const SizedBox(height: 8),
                  Text(
                    widget.app.name,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Set daily limit and pause points.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 28),
                  _dailySettings(),
                  const SizedBox(height: 12),
                  _pauseSettings(),
                ],
              ),
            ),
          ),
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          maintainBottomViewPadding: true,
          child: Align(
            alignment: Alignment.center,
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: saving ? null : save,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 56),
                      textStyle: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    child: Text(saving ? 'Saving…' : 'Save changes'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _dailySettings() {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile(
            secondary: const Icon(Icons.schedule_rounded),
            title: const Text('Daily time limit'),
            subtitle: Caption(
              limitEnabled ? 'Total time you can use per day.' : 'No daily limit.',
            ),
            value: limitEnabled,
            onChanged: saving
                ? null
                : (enabled) => setState(() => limitEnabled = enabled),
          ),
          _expand(
            limitEnabled,
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      IconButton.filledTonal(
                        tooltip: 'Decrease daily limit by one minute',
                        onPressed: saving || limit <= 1
                            ? null
                            : () => setState(() => limit--),
                        icon: const Icon(Icons.remove_rounded),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Tooltip(
                          message: 'Edit daily limit duration',
                          child: FilledButton.tonal(
                            style: FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 10,
                              ),
                            ),
                            onPressed: saving ? null : editLimit,
                            child: Text(
                              appTimeMinutes(limit),
                              textAlign: TextAlign.center,
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filledTonal(
                        tooltip: 'Increase daily limit by one minute',
                        onPressed: saving || limit >= 1440
                            ? null
                            : () => setState(() => limit++),
                        icon: const Icon(Icons.add_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SegmentedButton<bool>(
                    showSelectedIcon: false,
                    segments: [
                      const ButtonSegment(value: false, label: Text('Monitor')),
                      ButtonSegment(
                        value: true,
                        label: const Text('Strict'),
                        enabled: widget.app.canIntervene,
                      ),
                    ],
                    selected: {strict},
                    onSelectionChanged: saving
                        ? null
                        : (values) => setState(() => strict = values.single),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _pauseSettings() {
    final canChange = widget.app.canIntervene && !saving;
    return Card(
      margin: EdgeInsets.zero,
      child: Column(
        children: [
          SwitchListTile(
            secondary: const Icon(Icons.layers_outlined),
            title: const Text('Pause points'),
            subtitle: Caption(
              widget.app.canIntervene
                  ? 'Take mindful pauses while using.'
                  : 'Pause points are unavailable for this app.',
            ),
            value: pausesEnabled,
            onChanged: canChange ? changePauses : null,
          ),
          _expand(
            widget.app.canIntervene && pausesEnabled,
            Column(
              children: [
                const Divider(indent: 14, endIndent: 14, height: 1),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final selector = _intervalSelector(canChange);
                    final stacked =
                        constraints.maxWidth < 300 ||
                        MediaQuery.textScalerOf(context).scale(14) > 19;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        ListTile(
                          leading: const Icon(Icons.timer_outlined),
                          title: const Text('During usage'),
                          subtitle: Caption(
                            session == null
                                ? 'Off'
                                : 'Pause every ${appTimeMinutes(session!)}.',
                          ),
                          trailing: stacked ? null : selector,
                        ),
                        if (stacked)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                            child: selector,
                          ),
                      ],
                    );
                  },
                ),
                const Divider(indent: 14, endIndent: 14, height: 1),
                SwitchListTile(
                  secondary: const Icon(Icons.login_rounded),
                  title: const Text('On app opening'),
                  subtitle: const Caption('Pause before entering.'),
                  value: entry,
                  onChanged: canChange ? changeEntry : null,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _expand(bool visible, Widget child) => AnimatedSize(
    duration: AppMotion.duration(context, AppMotion.quick),
    curve: Curves.easeInOutCubic,
    alignment: Alignment.topCenter,
    child: visible ? child : const SizedBox.shrink(),
  );

  Widget _intervalSelector(bool enabled) => Tooltip(
    message: 'Change pause interval',
    child: Material(
      color: Theme.of(context).colorScheme.surface,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: enabled ? changeSession : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                session != null
                    ? appTimeMinutes(session!)
                    : 'Off',
              ),
              const SizedBox(width: 4),
              const Icon(Icons.expand_more_rounded, size: 18),
            ],
          ),
        ),
      ),
    ),
  );
}
