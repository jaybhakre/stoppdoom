import 'package:flutter/material.dart';

import '../core/usage.dart';
import 'app_time/app_time_sections.dart';
import 'app_time/app_time_widgets.dart';
import 'limit_sheets.dart';
import 'usage_widgets.dart';

class LimitsScreen extends StatefulWidget {
  const LimitsScreen(
    this.daily,
    this.saveBudget, {
    required this.saveMode,
    required this.saveScrollPause,
    required this.openManageApps,
    super.key,
  });
  final Usage daily;
  final Future<bool> Function(Feed, int) saveBudget;
  final ValueChanged<EnforcementMode> saveMode;
  final Future<void> Function(Feed, ScrollPauseSettings) saveScrollPause;
  final Future<void> Function() openManageApps;

  @override
  State<LimitsScreen> createState() => _LimitsScreenState();
}

enum _LimitsTab {
  scroll('Scroll limits'),
  time('Time limits');

  const _LimitsTab(this.label);
  final String label;
}

class _LimitsScreenState extends State<LimitsScreen> {
  var _selected = _LimitsTab.scroll;
  var _openedTimeLimits = false;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      children: [
        SafeArea(
          top: false,
          bottom: false,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
              child: Material(
                color: colors.surfaceContainerHighest,
                shape: const StadiumBorder(),
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding: const EdgeInsets.all(3),
                  child: Row(
                    children: [
                      for (final tab in _LimitsTab.values)
                        Expanded(
                          child: Semantics(
                            selected: tab == _selected,
                            child: TextButton(
                              style: TextButton.styleFrom(
                                minimumSize: const Size(0, 48),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 8,
                                ),
                                backgroundColor: tab == _selected
                                    ? colors.secondary
                                    : null,
                                foregroundColor: tab == _selected
                                    ? colors.onSecondary
                                    : colors.onSurfaceVariant,
                              ),
                              onPressed: () => setState(() {
                                _selected = tab;
                                if (tab == _LimitsTab.time) {
                                  _openedTimeLimits = true;
                                }
                              }),
                              child: Text(
                                tab.label,
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: PrimaryScrollController.none(
            child: Stack(
              fit: StackFit.expand,
              children: [
                Visibility(
                  visible: _selected == _LimitsTab.scroll,
                  maintainState: true,
                  child: _scrollLimits(context),
                ),
                if (_openedTimeLimits)
                  Visibility(
                    visible: _selected == _LimitsTab.time,
                    maintainState: true,
                    child: ScreenList([
                      AppTimeSections(openManageApps: widget.openManageApps),
                    ], key: const PageStorageKey('time-limits')),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _scrollLimits(BuildContext context) {
    final daily = widget.daily;
    final colors = Theme.of(context).colorScheme;
    return ScreenList(key: const PageStorageKey('scroll-limits'), [
      const Caption('Make scrolling intentional.'),
      Text('Scroll Budgets', style: Theme.of(context).textTheme.titleMedium),
      Column(
        children: [
          for (final feed in Feed.values)
            Card(
              margin: EdgeInsets.only(bottom: feed == Feed.reels ? 8 : 0),
              child: Column(
                children: [
                  ListTile(
                    leading: AppTimeIcon(
                      feed == Feed.reels
                          ? 'com.instagram.android'
                          : 'com.google.android.youtube',
                      fallback: feed == Feed.reels
                          ? Icons.camera_alt_outlined
                          : Icons.play_arrow_rounded,
                    ),
                    title: Text(
                      feed.app,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    subtitle: Caption(
                      daily.budgets[feed]!.enabled
                          ? '${daily.count(feed: feed)} ${feed.unit} watched today'
                          : 'Tracking off',
                    ),
                    trailing: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: colors.secondary,
                        foregroundColor: colors.onSecondary,
                        textStyle: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      onPressed: () async {
                        final limit = await showScrollBudgetSheet(
                          context,
                          feed,
                          daily.budgets[feed]!.limit,
                        );
                        if (limit != null) await widget.saveBudget(feed, limit);
                      },
                      child: Semantics(
                        label: 'Edit ${feed.app} daily budget',
                        child: Text('${daily.budgets[feed]!.limit}'),
                      ),
                    ),
                  ),
                  _ScrollPauseControls(
                    key: ValueKey(feed),
                    feed: feed,
                    settings: daily.budgets[feed]!.pause,
                    onSave: (settings) =>
                        widget.saveScrollPause(feed, settings),
                  ),
                ],
              ),
            ),
        ],
      ),
      _ScrollModeControl(mode: daily.mode, onChanged: widget.saveMode),
    ]);
  }
}

class _ScrollPauseControls extends StatefulWidget {
  const _ScrollPauseControls({
    required this.feed,
    required this.settings,
    required this.onSave,
    super.key,
  });

  final Feed feed;
  final ScrollPauseSettings settings;
  final Future<void> Function(ScrollPauseSettings) onSave;

  @override
  State<_ScrollPauseControls> createState() => _ScrollPauseControlsState();
}

class _ScrollPauseControlsState extends State<_ScrollPauseControls> {
  bool _saving = false;

  Future<void> _save(ScrollPauseSettings settings) async {
    setState(() => _saving = true);
    try {
      await widget.onSave(settings);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _editInterval() async {
    final count = await showScrollPauseIntervalSheet(
      context,
      widget.feed,
      widget.settings.every,
    );
    if (mounted && count != null) {
      await _save((
        entry: widget.settings.entry,
        every: count == 0 ? null : count,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = widget.settings;
    final unit = widget.feed.unit;
    return ExpansionTile(
      key: PageStorageKey('scroll-pauses-${widget.feed.key}'),
      leading: const Icon(Icons.pause_circle_outline),
      title: const Text('Pause Points'),
      subtitle: const Caption('Take breaks while scrolling'),
      children: [
        SwitchListTile(
          title: const Text('Entry pause'),
          subtitle: Text('Show a pause when entering $unit.'),
          value: settings.entry,
          onChanged: _saving
              ? null
              : (value) => _save((entry: value, every: settings.every)),
        ),
        ListTile(
          title: const Text('Pause every'),
          subtitle: Text('Show a pause after this many $unit.'),
          trailing: Tooltip(
            message: 'Change scroll pause interval',
            child: FilledButton.tonalIcon(
              onPressed: _saving ? null : _editInterval,
              iconAlignment: IconAlignment.end,
              icon: const Icon(Icons.expand_more_rounded, size: 18),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              label: Text(
                settings.every == null ? 'Off' : '${settings.every} $unit',
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ScrollModeControl extends StatelessWidget {
  const _ScrollModeControl({required this.mode, required this.onChanged});

  final EnforcementMode mode;
  final ValueChanged<EnforcementMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Enforcement Mode', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          DecoratedBox(
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: LayoutBuilder(
                builder: (context, bounds) {
                  final horizontal =
                      bounds.maxWidth >=
                      218 * MediaQuery.textScalerOf(context).scale(14) / 14;

                  Widget option(EnforcementMode item) {
                    final selected = item == mode;
                    final icon = switch (item) {
                      EnforcementMode.awareness => Icons.monitor_heart_outlined,
                      EnforcementMode.discipline =>
                        Icons.notifications_outlined,
                      EnforcementMode.strict => Icons.lock_outline,
                    };
                    return Semantics(
                      selected: selected,
                      child: TextButton(
                        style: TextButton.styleFrom(
                          minimumSize: const Size(0, 48),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 6,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                          backgroundColor: selected ? colors.secondary : null,
                          foregroundColor: selected
                              ? colors.onSecondary
                              : colors.onSurfaceVariant,
                        ),
                        onPressed: () {
                          if (!selected) onChanged(item);
                        },
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(icon, size: 18),
                            const SizedBox(height: 2),
                            Text(item.label, textAlign: TextAlign.center),
                          ],
                        ),
                      ),
                    );
                  }

                  return horizontal
                      ? Row(
                          children: [
                            for (final item in EnforcementMode.values)
                              Expanded(child: option(item)),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final item in EnforcementMode.values)
                              option(item),
                          ],
                        );
                },
              ),
            ),
          ),
          const SizedBox(height: 8),
          Caption(mode.description),
        ],
      ),
    );
  }
}
