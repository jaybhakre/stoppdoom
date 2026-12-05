import 'package:flutter/material.dart';

import '../app/mascot_accent.dart';
import '../core/usage.dart';
import 'activity_bars.dart';
import 'feed_icon.dart';
import 'usage_widgets.dart';

class InsightsDashboard extends StatefulWidget {
  const InsightsDashboard({
    required this.period,
    required this.onPeriod,
    required this.window,
    required this.currentHour,
    required this.usage,
    required this.previous,
    this.error = false,
    super.key,
  });

  final Period period;
  final ValueChanged<Period> onPeriod;
  final PeriodWindow window;
  final int currentHour;
  final Usage? usage, previous;
  final bool error;

  @override
  State<InsightsDashboard> createState() => _InsightsDashboardState();
}

class _InsightsDashboardState extends State<InsightsDashboard> {
  Feed? feed;

  @override
  Widget build(BuildContext context) {
    final data = widget.usage;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return ScreenList([
      DecoratedBox(
        decoration: ShapeDecoration(
          shape: const StadiumBorder(),
          color: colors.surfaceContainer,
        ),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Row(
            children: [
              for (final item in Period.values)
                Expanded(
                  child: Semantics(
                    selected: widget.period == item,
                    child: TextButton(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 2,
                          vertical: 8,
                        ),
                        backgroundColor: widget.period == item
                            ? colors.secondary
                            : null,
                        foregroundColor: widget.period == item
                            ? colors.onSecondary
                            : colors.onSurfaceVariant,
                      ),
                      onPressed: () => widget.onPeriod(item),
                      child: Text(item.label, textAlign: TextAlign.center),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      if (widget.error)
        const Panel(child: Caption('Insights unavailable'))
      else if (data == null)
        const Center(child: CircularProgressIndicator())
      else
        ..._content(context, data),
    ]);
  }

  List<Widget> _content(BuildContext context, Usage data) {
    final period = widget.period;
    final window = widget.window;
    final loc = MaterialLocalizations.of(context);
    final hourly = period == Period.day;
    final hourCounts = [
      for (var i = 0; i < 24; i++) data.count(feed: feed, hour: i),
    ];
    // Iterating in hour order retains the earliest hour on ties.
    var peak = -1;
    var peakCount = 0;
    for (var i = 0; i < hourCounts.length; i++) {
      if (hourCounts[i] > peakCount) {
        peak = i;
        peakCount = hourCounts[i];
      }
    }
    String hourLabel(int hour) => loc.formatTimeOfDay(
      TimeOfDay(hour: hour % 24, minute: 0),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    String hourRange(int hour) => '${hourLabel(hour)} – ${hourLabel(hour + 1)}';

    final days = List.generate(
      window.end.difference(window.start).inDays + 1,
      (i) => civil(window.start, i),
    );
    final samples = hourly
        ? [
            for (var i = 0; i < 24; i++)
              ActivitySample(
                label: hourRange(i),
                tick: '',
                views: i > widget.currentHour && hourCounts[i] == 0
                    ? null
                    : hourCounts[i],
                complete: true,
                upcoming: i > widget.currentHour && hourCounts[i] == 0,
              ),
          ]
        : [
            for (final date in days)
              ActivitySample(
                label: loc.formatFullDate(date),
                shortDate:
                    '${loc.formatDecimal(date.day)} ${loc.formatMonthYear(date)}',
                tick: loc.narrowWeekdays[date.weekday % 7],
                views: date.isAfter(window.today)
                    ? null
                    : data.count(feed: feed, date: date),
                complete: true,
                upcoming: date.isAfter(window.today),
              ),
          ];
    final views = feed == null ? data.views : data.count(feed: feed);
    final previous = widget.previous;
    final baseline = feed == null
        ? previous?.views
        : previous?.count(feed: feed);
    return [
      Panel(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LayoutBuilder(
              builder: (context, constraints) => Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Caption('Total views'),
                        const SizedBox(height: 6),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: Figure(loc.formatDecimal(views), size: 42),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: constraints.maxWidth * .62,
                    ),
                    child: _PlatformFilter(
                      selected: feed,
                      onSelected: (value) => setState(() => feed = value),
                    ),
                  ),
                ],
              ),
            ),
            if (baseline != null) Caption(comparison(views, baseline, period)),
            const SizedBox(height: 12),
            if (views == 0)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Caption('No scrolling activity in this period'),
              )
            else
              ActivityBars(
                samples,
                key: ValueKey((period, feed, window.start)),
                highlight: hourly ? peak : window.daysElapsed - 1,
                highlightLabel: hourly ? 'Peak hour' : 'Today',
                showCoverageHelp: false,
                sparseTicks: switch (period) {
                  Period.day || Period.week => null,
                  Period.month => {
                    for (final day in [1, 8, 15, 22, window.end.day])
                      day - 1: loc.formatDecimal(day),
                  },
                },
              ),
          ],
        ),
      ),
      _PeakHourCard(
        range: peak < 0 ? null : hourRange(peak),
        views: peakCount,
      ),
      Metrics([
        (
          value: durationLabel(data.elapsedFor(feed)),
          label: 'Time scrolling',
        ),
        (
          value: (views / window.daysElapsed).toStringAsFixed(1),
          label: 'Daily average',
        ),
      ]),
    ];
  }
}

class _PeakHourCard extends StatelessWidget {
  const _PeakHourCard({required this.range, required this.views});

  final String? range;
  final int views;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final loc = MaterialLocalizations.of(context);
    final accent = MascotAccent.of(context);
    return Panel(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SizedBox.square(
                dimension: 32,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: accent.container,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.schedule_rounded, size: 18),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Peak scrolling hour',
                  style: theme.textTheme.titleSmall,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              Text(
                range ?? 'No activity yet',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (range != null)
                DecoratedBox(
                  decoration: ShapeDecoration(
                    color: accent.container,
                    shape: const StadiumBorder(),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    child: Text(
                      '${loc.formatDecimal(views)} ${views == 1 ? 'view' : 'views'}',
                      style: theme.textTheme.labelMedium,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PlatformFilter extends StatelessWidget {
  const _PlatformFilter({required this.selected, required this.onSelected});

  final Feed? selected;
  final ValueChanged<Feed?> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final accent = MascotAccent.of(context);
    final label = selected?.filterLabel ?? 'All apps';
    final labelColor = selected == null ? colors.onSurface : accent.onContainer;
    return PopupMenuButton<String>(
      tooltip: 'Filter views by platform',
      borderRadius: BorderRadius.circular(24),
      position: PopupMenuPosition.under,
      offset: const Offset(0, 4),
      menuPadding: const EdgeInsets.symmetric(vertical: 5),
      color: colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      constraints: const BoxConstraints(minWidth: 176, maxWidth: 240),
      onSelected: (key) =>
          onSelected(key.isEmpty ? null : Feed.values.byName(key)),
      itemBuilder: (context) => [
        for (final platform in [null, ...Feed.values])
          PopupMenuItem(
            value: platform?.name ?? '',
            padding: const EdgeInsets.symmetric(horizontal: 5),
            child: Semantics(
              selected: platform == selected,
              child: Ink(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                decoration: BoxDecoration(
                  color: platform == selected
                      ? accent.container
                      : null,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    _PlatformIcon(platform, size: 22),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        platform?.filterLabel ?? 'All apps',
                        style: platform == selected
                            ? TextStyle(color: accent.onContainer)
                            : null,
                      ),
                    ),
                    if (platform == selected) ...[
                      const SizedBox(width: 6),
                      Icon(
                        Icons.check_rounded,
                        size: 18,
                        color: accent.onContainer,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
      ],
      child: Semantics(
        button: true,
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: ShapeDecoration(
            color: selected == null
                ? colors.surfaceContainerHighest
                : accent.container,
            shape: StadiumBorder(side: BorderSide(color: accent.accent)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _PlatformIcon(selected, size: 18),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: labelColor,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 18,
                color: labelColor,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlatformIcon extends StatelessWidget {
  const _PlatformIcon(this.feed, {required this.size});

  final Feed? feed;
  final double size;

  @override
  Widget build(BuildContext context) => switch (feed) {
    null => Icon(Icons.grid_view_rounded, size: size),
    final Feed platform => FeedIcon(platform, size: size),
  };
}
