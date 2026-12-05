import 'package:flutter_test/flutter_test.dart';
import 'package:stoppdoom/features/time/civil_time.dart';

void main() {
  test('Completed years honor leap birthdays and century boundaries', () {
    final birth = DateTime.utc(2000, 2, 29);
    expect(completedYears(birth, DateTime.utc(2100, 2, 27)), 99);
    expect(completedYears(birth, DateTime.utc(2100, 2, 28)), 100);
    expect(completedYears(birth, DateTime.utc(2004, 2, 28)), 3);
    expect(completedYears(birth, DateTime.utc(2004, 2, 29)), 4);
    expect(completedYears(birth, birth), 0);
    expect(completedYears(birth, DateTime.utc(1999)), 0);
  });

  test('Calendar slots align to Monday and include every real date', () {
    final leapDay = DateTime.utc(2000, 2, 29);
    final month = CalendarSpan.month(leapDay);
    expect(month.leading, 1);
    expect(month.days, 29);
    expect(month.remaining, 0);
    expect(month.status(27), DayStatus.elapsed);
    expect(month.status(28), DayStatus.today);
    final year = CalendarSpan.year(leapDay);
    expect(year.days, 366);
    expect(year.dateAt(59), leapDay);
    expect(year.status(60), DayStatus.future);
    expect(CalendarSpan.year(DateTime.utc(2100)).days, 365);
    expect(CalendarSpan.year(DateTime.utc(2026, 12, 31)).remaining, 0);
  });

  test('Countdown uses actual 23- and 25-hour days and the current offset', () {
    const hour = Duration.millisecondsPerHour;
    for (final duration in [23, 25]) {
      final start = DateTime.utc(2026, 3, 8, 5).millisecondsSinceEpoch;
      final clock = CivilClock({
        'start': start,
        'end': start + duration * hour,
        'now': start + (duration - 12) * hour,
        'offsetMs': -4 * hour,
      });
      expect(clock.remainingMs, 12 * hour);
      expect(clock.dayFraction, 12 / duration);
      expect(clock.today, DateTime.utc(2026, 3, 8));
      expect(clock.untilRefresh, const Duration(minutes: 1));
    }
    final instant = DateTime.utc(2026, 12, 31, 23, 50).millisecondsSinceEpoch;
    final local = CivilClock({
      'start': instant - 60 * 60000,
      'end': instant + 23 * hour,
      'now': instant,
      'offsetMs': hour,
    });
    expect(local.today, DateTime.utc(2027));
  });
}
