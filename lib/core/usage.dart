import 'dart:math' as math;

enum Feed {
  reels('REELS', 'Instagram', 'Reels', 'reels', 'com.instagram.android'),
  shorts(
    'SHORTS',
    'YouTube',
    'Shorts',
    'shorts',
    'com.google.android.youtube',
    filterLabel: 'YouTube Shorts',
  );

  const Feed(
    this.key,
    this.app,
    this.label,
    this.unit,
    this.packageId, {
    String? filterLabel,
  }) : filterLabel = filterLabel ?? app;
  final String key, app, label, unit, packageId, filterLabel;
}

enum EnforcementMode {
  awareness('Awareness', 'Track usage and show Doom Island when enabled.'),
  discipline(
    'Discipline',
    'Use optional cues when an app reaches its daily limit.',
  ),
  strict('Strict', 'Pause the feed when that app reaches its daily limit.');

  const EnforcementMode(this.label, this.description);
  final String label, description;
}

typedef ScrollPauseSettings = ({bool entry, int? every});
typedef Budget = ({bool enabled, int limit, ScrollPauseSettings pause});

class Usage {
  Usage(Map<Object?, Object?> data)
    : views = data['views'] as int,
      elapsed = data['elapsedMs'] as int,
      longest = data['longestSessionMs'] as int,
      peak = data['peakHour'] as int,
      theme = data['theme'] as String,
      mode = EnforcementMode.values.firstWhere(
        (mode) => mode.name == data['mode'],
        orElse: () => EnforcementMode.awareness,
      ),
      dob = data['dob'] as String?,
      island = data['island'] as bool? ?? true,
      streak = StreakSummary(data['streak'] as Map?),
      bins = [
        for (final row in data['bins'] as List)
          (
            date: row['date'] as String,
            hour: row['hour'] as int,
            platform: row['platform'] as String,
            views: row['views'] as int,
          ),
      ],
      _sessions = [
        for (final row in data['sessions'] as List? ?? const [])
          (
            platform: row['platform'] as String,
            elapsed: row['elapsedMs'] as int,
          ),
      ],
      budgets = {
        for (final row in data['platforms'] as List)
          Feed.values.byName((row['platform'] as String).toLowerCase()): (
            enabled: row['enabled'] as bool,
            limit: row['budget'] as int,
            pause: (
              entry: row['pauseOnEntry'] as bool? ?? false,
              every: row['pauseEvery'] as int?,
            ),
          ),
      };

  final int views, elapsed, longest, peak;
  final String theme;
  final EnforcementMode mode;
  final String? dob;
  final bool island;
  final StreakSummary streak;
  final List<({String date, int hour, String platform, int views})> bins;
  final List<({String platform, int elapsed})> _sessions;
  final Map<Feed, Budget> budgets;

  int count({Feed? feed, DateTime? date, int? hour}) {
    final key = date == null ? null : dateKey(date);
    return bins
        .where(
          (bin) =>
              (feed == null || bin.platform == feed.key) &&
              (key == null || bin.date == key) &&
              (hour == null || bin.hour == hour),
        )
        .fold(0, (sum, bin) => sum + bin.views);
  }

  int elapsedFor(Feed? feed) {
    if (feed == null) return elapsed;
    return _sessions
        .where((session) => session.platform == feed.key)
        .fold(0, (sum, session) => sum + session.elapsed);
  }

  ({int limit, int used, int remaining}) allowance(DateTime today) {
    var limit = 0, used = 0, remaining = 0;
    for (final feed in Feed.values) {
      final budget = budgets[feed]!;
      if (!budget.enabled) continue;
      final watched = count(feed: feed, date: today);
      limit += budget.limit;
      used += watched;
      remaining += math.max(0, budget.limit - watched);
    }
    return (limit: limit, used: used, remaining: remaining);
  }
}

class StreakSummary {
  StreakSummary(Map? data)
    : count = data?['count'] as int? ?? 0,
      todayCovered = data?['todayCovered'] as bool? ?? false,
      completed = Map<String, bool>.from(
        data?['completed'] as Map? ?? const {},
      );

  final int count;
  final bool todayCovered;
  final Map<String, bool> completed;
}

// UTC dates represent civil labels, so adding one day is independent of DST.
DateTime civil(DateTime date, [int offset = 0]) =>
    DateTime.utc(date.year, date.month, date.day + offset);

String dateKey(DateTime date) => date.toIso8601String().split('T').first;

enum Period {
  day('Day'),
  week('Week'),
  month('Month');

  const Period(this.label);
  final String label;

  PeriodWindow window(DateTime now) {
    final today = civil(now);
    final start = switch (this) {
      day => today,
      week => civil(today, 1 - today.weekday),
      month => DateTime.utc(now.year, now.month),
    };
    final previous = switch (this) {
      day => civil(start, -1),
      week => civil(start, -7),
      month => DateTime.utc(now.year, now.month - 1),
    };
    final end = switch (this) {
      day => start,
      week => civil(start, 6),
      month => DateTime.utc(now.year, now.month + 1, 0),
    };
    final offset = today.difference(start).inDays;
    final previousLast = civil(start, -1);
    final equivalent = civil(previous, offset);
    return (
      start: start,
      end: end,
      today: today,
      previous: previous,
      previousEnd: equivalent.isAfter(previousLast) ? previousLast : equivalent,
      before: equivalent.isAfter(previousLast)
          ? null
          : now.toIso8601String().split('T').last.replaceAll('Z', ''),
      daysElapsed: offset + 1,
    );
  }
}

typedef PeriodWindow = ({
  DateTime start,
  DateTime end,
  DateTime today,
  DateTime previous,
  DateTime previousEnd,
  String? before,
  int daysElapsed,
});

String durationLabel(int milliseconds) {
  final seconds = milliseconds ~/ 1000;
  if (seconds < 60) return '${seconds}s';
  final minutes = seconds ~/ 60;
  if (minutes < 60) return '${minutes}m';
  return '${minutes ~/ 60}h ${minutes % 60}m';
}

String comparison(int views, int baseline, Period period) {
  if (baseline == 0) return 'No previous usage to compare';
  final change = ((views - baseline) * 100 / baseline).round();
  if (change == 0) {
    return 'About the same as last ${period.label.toLowerCase()}';
  }
  return '${change.abs()}% ${change < 0 ? 'less' : 'more'} than last ${period.label.toLowerCase()}';
}
