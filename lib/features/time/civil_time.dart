import '../../core/usage.dart';

class CivilClock {
  CivilClock(Map<String, int> data)
    : now = data['now']!,
      start = data['start']!,
      end = data['end']!,
      wallTime = DateTime.fromMillisecondsSinceEpoch(
        data['now']! + data['offsetMs']!,
        isUtc: true,
      );

  final int now, start, end;
  final DateTime wallTime;
  DateTime get today => civil(wallTime);
  int get remainingMs => (end - now).clamp(0, end - start);
  double get dayFraction => remainingMs / (end - start);

  Duration get untilRefresh {
    final withinMinute = wallTime.second * 1000 + wallTime.millisecond;
    return Duration(milliseconds: (60000 - withinMinute).clamp(1, end - now));
  }
}

int completedYears(DateTime birth, DateTime today) {
  final monthEnd = DateTime.utc(today.year, birth.month + 1, 0).day;
  final anniversary = DateTime.utc(
    today.year,
    birth.month,
    birth.day.clamp(1, monthEnd),
  );
  return (today.year -
          birth.year -
          (civil(today).isBefore(anniversary) ? 1 : 0))
      .clamp(0, 9998);
}

class CalendarSpan {
  CalendarSpan.month(DateTime today)
    : this(
        today,
        DateTime.utc(today.year, today.month),
        DateTime.utc(today.year, today.month + 1),
      );

  CalendarSpan.year(DateTime today)
    : this(today, DateTime.utc(today.year), DateTime.utc(today.year + 1));

  CalendarSpan(DateTime today, this.first, DateTime end)
    : today = civil(today),
      days = end.difference(first).inDays;

  final DateTime today, first;
  final int days;
  int get leading => first.weekday - DateTime.monday;
  int get remaining => days - today.difference(first).inDays - 1;
  DateTime dateAt(int index) => civil(first, index);
  DayStatus status(int index) {
    final date = dateAt(index);
    if (date == today) return DayStatus.today;
    return date.isBefore(today) ? DayStatus.elapsed : DayStatus.future;
  }
}

enum DayStatus { elapsed, today, future }
