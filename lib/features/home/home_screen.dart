import 'package:flutter/material.dart';

import '../../core/usage.dart';
import '../activity_bars.dart';
import 'daily_metrics.dart';
import 'home_cards.dart';

export 'home_cards.dart' show TrackingStatus;

class HomeDashboard extends StatelessWidget {
  const HomeDashboard({
    required this.today,
    required this.daily,
    required this.weekly,
    required this.trackingStatus,
    required this.openSettings,
    required this.openTrackingSettings,
    required this.enableTracking,
    this.retry,
    super.key,
  });

  final DateTime today;
  final Usage? daily, weekly;
  final TrackingStatus trackingStatus;
  final VoidCallback openSettings;
  final VoidCallback openTrackingSettings;
  final ValueChanged<bool> enableTracking;
  final VoidCallback? retry;

  @override
  Widget build(BuildContext context) {
    final day = daily;
    final budgets = day?.budgets;
    final enabled = budgets?.values.where((budget) => budget.enabled).toList();
    final status = switch (trackingStatus) {
      TrackingStatus.active when enabled == null => TrackingStatus.checking,
      TrackingStatus.active when enabled?.isEmpty == true =>
        TrackingStatus.inactive,
      _ => trackingStatus,
    };
    final active = status == TrackingStatus.active;
    final limit =
        enabled != null &&
            enabled.isNotEmpty &&
            enabled.every((budget) => budget.limit > 0)
        ? enabled.fold(0, (sum, budget) => sum + budget.limit)
        : null;
    final used = day == null
        ? null
        : Feed.values
              .where((feed) => budgets?[feed]?.enabled == true)
              .fold(0, (sum, feed) => sum + day.count(feed: feed));
    final availableCount = active || (used ?? 0) > 0 ? used : null;
    final streak = weekly?.streak;
    final loc = MaterialLocalizations.of(context);
    final samples = [
      for (var offset = -6; offset <= 0; offset++)
        _sample(
          civil(today, offset),
          loc,
          current: offset == 0,
          active: active,
        ),
    ];

    return SafeArea(
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            key: const PageStorageKey('home-scroll'),
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            children: [
              _HomeHeader(
                date: homeDate(today, loc),
                status: status,
                openSettings: openSettings,
                openTrackingSettings: openTrackingSettings,
              ),
              const SizedBox(height: 14),
              MascotCard(
                feedback: MascotFeedback.forDay(day, active: active),
                status: status,
                onEnableTracking: status == TrackingStatus.inactive
                    ? () =>
                          enableTracking(trackingStatus == TrackingStatus.active)
                    : null,
              ),
              const SizedBox(height: 14),
              ConsumptionCard(
                views: availableCount,
                limit: limit,
                retry: retry,
              ),
              const SizedBox(height: 14),
              DailyMetrics(
                reels: _feedCount(Feed.reels, active),
                shorts: _feedCount(Feed.shorts, active),
                elapsed: _recorded(day?.elapsed, active),
                longest: _recorded(day?.longest, active),
              ),
              const SizedBox(height: 14),
              _ScrollingActivityCard(samples),
              const SizedBox(height: 14),
              StreakCard(today: today, streak: streak),
            ],
          ),
        ),
      ),
    );
  }

  int? _feedCount(Feed feed, bool active) => _recorded(
    daily?.count(feed: feed),
    active && daily?.budgets[feed]?.enabled == true,
  );

  int? _recorded(int? value, bool available) =>
      available || (value ?? 0) > 0 ? value : null;

  ActivitySample _sample(
    DateTime date,
    MaterialLocalizations loc, {
    required bool current,
    required bool active,
  }) {
    final streak = weekly?.streak;
    final complete = current
        ? active && streak?.todayCovered == true
        : streak?.completed.containsKey(dateKey(date)) ?? false;
    final value = weekly?.count(date: date);
    return ActivitySample(
      label: homeDate(date, loc),
      shortDate: _dayMonthYear(date, loc),
      tick: loc.narrowWeekdays[date.weekday % 7],
      views: _recorded(value, complete),
      complete: complete,
    );
  }
}

class _ScrollingActivityCard extends StatelessWidget {
  const _ScrollingActivityCard(this.samples);

  final List<ActivitySample> samples;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final loc = MaterialLocalizations.of(context);
    final total = samples.fold(0, (sum, sample) => sum + (sample.views ?? 0));
    final hasData = samples.any((sample) => sample.views != null);
    final summary = hasData
        ? 'Last 7 days · ${loc.formatDecimal(total)} ${total == 1 ? 'view' : 'views'}'
        : 'Last 7 days';
    return HomeCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const HomeCardTitle('Scrolling activity'),
                    const SizedBox(height: 2),
                    HomeCaption(summary),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.onSurface.withValues(alpha: .07),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const SizedBox.square(
                  dimension: 32,
                  child: Icon(Icons.bar_chart_rounded, size: 18),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ActivityBars(
            samples,
            highlight: samples.length - 1,
            tintRecordedBars: true,
          ),
        ],
      ),
    );
  }
}

String homeDate(DateTime date, MaterialLocalizations loc) {
  const days = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  return '${days[date.weekday - 1]}, ${_dayMonthYear(date, loc)}';
}

String _dayMonthYear(DateTime date, MaterialLocalizations loc) =>
    '${loc.formatDecimal(date.day)} ${loc.formatMonthYear(date)}';

class _HomeHeader extends StatelessWidget {
  const _HomeHeader({
    required this.date,
    required this.status,
    required this.openSettings,
    required this.openTrackingSettings,
  });

  final String date;
  final TrackingStatus status;
  final VoidCallback openSettings;
  final VoidCallback openTrackingSettings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final active = status == TrackingStatus.active;
    final label = switch (status) {
      TrackingStatus.active => 'Active',
      TrackingStatus.inactive => 'Enable tracking',
      TrackingStatus.checking => 'Checking',
      TrackingStatus.unavailable => 'Unavailable',
    };
    final dot = active
        ? theme.brightness == Brightness.dark
              ? const Color(0xff84ca9b)
              : const Color(0xff267647)
        : colors.outline;
    final indicator = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
          child: const SizedBox.square(dimension: 8),
        ),
        const SizedBox(width: 7),
        Flexible(child: Text(label, style: theme.textTheme.labelLarge)),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    'stoppdoom.',
                    style: theme.textTheme.headlineLarge!.copyWith(
                      fontSize: 36,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -1.8,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            IconButton.filledTonal(
              tooltip: 'Settings',
              style: IconButton.styleFrom(
                fixedSize: const Size.square(48),
                padding: EdgeInsets.zero,
                shape: const CircleBorder(),
                backgroundColor: colors.surfaceContainer,
              ),
              onPressed: openSettings,
              icon: const Icon(Icons.settings_outlined, size: 23),
            ),
          ],
        ),
        const SizedBox(height: 4),
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 4,
            children: [
              FittedBox(
                alignment: AlignmentDirectional.centerStart,
                fit: BoxFit.scaleDown,
                child: Text(
                  date,
                  maxLines: 1,
                  softWrap: false,
                  style: theme.textTheme.bodyMedium,
                ),
              ),
              Semantics(
                liveRegion: true,
                child: status == TrackingStatus.inactive
                    ? TextButton(
                        onPressed: openTrackingSettings,
                        style: TextButton.styleFrom(
                          minimumSize: const Size(0, 48),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        child: indicator,
                      )
                    : Semantics(
                        label: 'Tracking $label',
                        excludeSemantics: true,
                        child: indicator,
                      ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
