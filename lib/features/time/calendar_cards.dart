import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/mascot_accent.dart';
import '../usage_widgets.dart';
import 'civil_time.dart';

class LifeYears extends StatelessWidget {
  const LifeYears(this.years, {required this.today, super.key});

  final int years;
  final DateTime today;

  static const _reflections = [
    "Your feed is infinite. Your time isn't.",
    "Don't spend a lifetime watching other people live theirs.",
    'You can always watch another reel. You can never live this moment again.',
    "One day, you'll wish you had more time. Today, you do.",
    'Make memories, not just screen time.',
    'Life is happening beyond your screen.',
    "You are the youngest you'll ever be again.",
  ];

  @override
  Widget build(BuildContext context) {
    final accent = MascotAccent.of(context);
    final theme = Theme.of(context);
    final age = '$years ${years == 1 ? 'year' : 'years'}';
    // Index the local date on a UTC calendar so daylight saving time cannot skip a quote.
    final dayIndex = DateTime.utc(today.year, today.month, today.day)
            .millisecondsSinceEpoch ~/
        Duration.millisecondsPerDay;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Figure(age, size: 32),
        if (years > 0) ...[
          const SizedBox(height: 12),
          ExcludeSemantics(
            child: Wrap(
              spacing: 4,
              runSpacing: 5,
              children: List.generate(
                years,
                (_) => Container(
                  width: 9,
                  height: 22,
                  decoration: ShapeDecoration(
                    color: accent.accent,
                    shape: const StadiumBorder(),
                  ),
                ),
              ),
            ),
          ),
        ],
        const Divider(height: 24),
        Text(
          "You've already lived $age.",
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          _reflections[dayIndex % _reflections.length],
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            height: 1.4,
          ),
        ),
      ],
    );
  }
}

class MonthCard extends StatelessWidget {
  const MonthCard({required this.span, super.key});
  final CalendarSpan span;

  @override
  Widget build(BuildContext context) {
    final loc = MaterialLocalizations.of(context);
    final slots = ((span.leading + span.days + 6) ~/ 7) * 7;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CalendarHeader(loc.formatMonthYear(span.first), span.remaining),
          const SizedBox(height: 8),
          for (var row = -1; row < slots ~/ 7; row++)
            Row(
              children: [
                for (var weekday = 0; weekday < 7; weekday++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: row < 0
                          ? ExcludeSemantics(
                              child: Center(
                                child: Caption(
                                  loc.narrowWeekdays[(weekday + 1) % 7],
                                ),
                              ),
                            )
                          : _monthCell(
                              context,
                              row * 7 + weekday - span.leading,
                            ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _monthCell(BuildContext context, int index) {
    if (index < 0 || index >= span.days) return const SizedBox.shrink();
    final date = span.dateAt(index);
    final status = span.status(index);
    final colors = Theme.of(context).colorScheme;
    final accent = MascotAccent.of(context);
    return Semantics(
      container: true,
      label:
          '${MaterialLocalizations.of(context).formatFullDate(date)}, ${status.name}',
      child: ExcludeSemantics(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: _dayColor(colors, accent, status),
            borderRadius: BorderRadius.circular(6),
            border: status == DayStatus.today
                ? Border.all(color: accent.accent, width: 2)
                : null,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '${date.day}',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: switch (status) {
                    DayStatus.elapsed => colors.onSurface,
                    DayStatus.today => accent.onContainer,
                    DayStatus.future => accent.foreground,
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class YearCard extends StatelessWidget {
  const YearCard({required this.span, super.key});
  final CalendarSpan span;

  @override
  Widget build(BuildContext context) => Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _CalendarHeader('${span.today.year}', span.remaining),
        const SizedBox(height: 12),
        Semantics(
          label:
              '${span.days} dates in ${span.today.year}, ${span.days - span.remaining - 1} elapsed, today outlined, ${span.remaining} remaining',
          child: CustomPaint(
            size: const Size(double.infinity, 58),
            painter: _YearGrid(
              span,
              Theme.of(context).colorScheme,
              MascotAccent.of(context),
            ),
          ),
        ),
        const SizedBox(height: 10),
        const Caption('One square, one day.'),
      ],
    ),
  );
}

class _CalendarHeader extends StatelessWidget {
  const _CalendarHeader(this.label, this.remaining);
  final String label;
  final int remaining;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    spacing: 8,
    runSpacing: 4,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Caption(label.toUpperCase()),
      Text(
        '$remaining ${remaining == 1 ? 'day' : 'days'} left',
        style: Theme.of(
          context,
        ).textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w700,
          color: MascotAccent.of(context).onContainer,
        ),
      ),
    ],
  );
}

Color _dayColor(ColorScheme colors, MascotAccent accent, DayStatus status) =>
    switch (status) {
      DayStatus.elapsed => colors.onSurface.withValues(alpha: .16),
      DayStatus.today => accent.container,
      DayStatus.future => accent.accent,
    };

class _YearGrid extends CustomPainter {
  _YearGrid(this.span, this.colors, this.accent);
  final CalendarSpan span;
  final ColorScheme colors;
  final MascotAccent accent;

  @override
  void paint(Canvas canvas, Size size) {
    final weeks = (span.leading + span.days + 6) ~/ 7;
    final dx = size.width / weeks;
    final dy = size.height / 7;
    final inset = math.min(1.0, dx / 5);
    final paint = Paint();
    for (var index = 0; index < span.days; index++) {
      final slot = index + span.leading;
      final rect = Rect.fromLTWH(
        (slot ~/ 7) * dx + inset,
        (slot % 7) * dy + 1,
        dx - 2 * inset,
        dy - 2,
      );
      final cell = RRect.fromRectAndRadius(rect, const Radius.circular(1.5));
      final status = span.status(index);
      paint
        ..style = PaintingStyle.fill
        ..color = _dayColor(colors, accent, status);
      canvas.drawRRect(cell, paint);
      if (status == DayStatus.today) {
        paint
          ..color = accent.accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1;
        canvas.drawRRect(cell, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _YearGrid oldDelegate) =>
      oldDelegate.span.today != span.today ||
      oldDelegate.colors != colors ||
      oldDelegate.accent != accent;
}
