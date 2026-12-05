import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/mascot_accent.dart';
import '../../app/motion.dart';
import '../../core/usage.dart';
import '../feed_icon.dart';
import 'home_cards.dart';

class DailyMetrics extends StatelessWidget {
  const DailyMetrics({
    required this.reels,
    required this.shorts,
    required this.elapsed,
    required this.longest,
    super.key,
  });

  final int? reels, shorts, elapsed, longest;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final accent = MascotAccent.of(context);
    final loc = MaterialLocalizations.of(context);
    final scale = MediaQuery.textScalerOf(context);
    final valueStyle = theme.textTheme.titleLarge!.copyWith(
      fontSize: 24,
      fontWeight: FontWeight.w700,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final labelStyle = theme.textTheme.bodySmall!.copyWith(
      color: colors.onSurfaceVariant,
    );
    final metrics = [
      (
        icon: const CustomPaint(painter: _ReelsMark()),
        value: reels == null ? null : loc.formatDecimal(reels!),
        label: 'Reels watched',
      ),
      (
        icon: const FeedIcon(Feed.shorts, size: 24),
        value: shorts == null ? null : loc.formatDecimal(shorts!),
        label: 'Shorts watched',
      ),
      (
        icon: const Icon(Icons.schedule_outlined),
        value: elapsed == null ? null : durationLabel(elapsed!),
        label: 'Scrolling time',
      ),
      (
        icon: const Icon(Icons.bolt_rounded),
        value: longest == null ? null : durationLabel(longest!),
        label: 'Longest session',
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 12.0;
        final cardWidth = (constraints.maxWidth - gap) / 2;
        final compact = cardWidth < 150;
        const iconSide = 24.0;
        const iconTileSide = 32.0;
        final iconGap = compact ? 8.0 : 10.0;
        final padding = EdgeInsets.symmetric(
          horizontal: compact ? 12 : 16,
          vertical: 10,
        );
        final insideWidth = cardWidth - padding.horizontal;
        final inlineTextWidth = insideWidth - iconTileSide - iconGap;
        final stack = inlineTextWidth < 56 || scale.scale(14) > 20;
        final textWidth = math.max(1.0, stack ? insideWidth : inlineTextWidth);
        final measure = TextPainter(
          textDirection: Directionality.of(context),
          textScaler: scale,
        );
        double height(String text, TextStyle style) {
          measure.text = TextSpan(text: text, style: style);
          measure.layout(maxWidth: textWidth);
          return measure.height.ceilToDouble();
        }

        var valueHeight = 0.0;
        var labelHeight = 0.0;
        for (final item in metrics) {
          valueHeight = math.max(
            valueHeight,
            height(item.value ?? '—', valueStyle),
          );
          labelHeight = math.max(labelHeight, height(item.label, labelStyle));
        }
        measure.dispose();
        const lineGap = 2.0;
        final blockHeight = valueHeight + lineGap + labelHeight;
        final minHeight = stack
            ? blockHeight + iconTileSide + iconGap
            : math.max(blockHeight, 60.0);

        Widget metric(int index) {
          final item = metrics[index];
          final icon = Container(
            width: iconTileSide,
            height: iconTileSide,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: accent.container,
              borderRadius: BorderRadius.circular(8),
            ),
            child: SizedBox.square(
              dimension: iconSide,
              child: IconTheme.merge(
                data: IconThemeData(size: iconSide, color: accent.onContainer),
                child: item.icon,
              ),
            ),
          );
          final details = ConstrainedBox(
            constraints: BoxConstraints(minHeight: blockHeight),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(minHeight: valueHeight),
                  child: AnimatedSwitcher(
                    duration: AppMotion.duration(context, AppMotion.quick),
                    transitionBuilder: AppMotion.valueTransition,
                    child: Text(
                      item.value ?? '—',
                      key: ValueKey(item.value),
                      style: valueStyle,
                    ),
                  ),
                ),
                const SizedBox(height: lineGap),
                Text(item.label, style: labelStyle),
              ],
            ),
          );
          return Expanded(
            child: Semantics(
              label: '${item.label}: ${item.value ?? 'Unavailable'}',
              excludeSemantics: true,
              child: HomeCard(
                padding: padding,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: minHeight),
                  child: stack
                      ? Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            icon,
                            SizedBox(height: iconGap),
                            details,
                          ],
                        )
                      : Row(
                          children: [
                            icon,
                            SizedBox(
                              height: iconTileSide,
                              child: VerticalDivider(
                                width: iconGap,
                                thickness: 1,
                              ),
                            ),
                            Expanded(child: details),
                          ],
                        ),
                ),
              ),
            ),
          );
        }

        return Column(
          children: [
            Row(
              children: [
                metric(0),
                const SizedBox(width: gap),
                metric(1),
              ],
            ),
            const SizedBox(height: gap),
            Row(
              children: [
                metric(2),
                const SizedBox(width: gap),
                metric(3),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _ReelsMark extends CustomPainter {
  const _ReelsMark();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    final line = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.bottomLeft,
        end: Alignment.topRight,
        colors: [Color(0xffffc14d), Color(0xffe84478), Color(0xff6145dc)],
      ).createShader(const Rect.fromLTWH(0, 0, 24, 24))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(2, 2, 22, 22),
        const Radius.circular(5),
      ),
      line,
    );
    canvas.drawLine(const Offset(2, 8), const Offset(22, 8), line);
    canvas.drawLine(const Offset(7, 2), const Offset(10, 8), line);
    canvas.drawLine(const Offset(14, 2), const Offset(17, 8), line);
    canvas.drawPath(
      Path()
        ..moveTo(10, 11.5)
        ..lineTo(16, 15)
        ..lineTo(10, 18.5)
        ..close(),
      line..style = PaintingStyle.fill,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ReelsMark oldDelegate) => false;
}
