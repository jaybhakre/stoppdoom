import 'package:flutter/material.dart';

enum _Expression { resting, protected, curious, happy }

/// The onboarding poses share the Stoppdoom sprout, round face and paws.
class OnboardingMascot extends StatelessWidget {
  const OnboardingMascot.resting({required this.height, super.key})
    : _expression = _Expression.resting;

  const OnboardingMascot.protected({required this.height, super.key})
    : _expression = _Expression.protected;

  const OnboardingMascot.curious({required this.height, super.key})
    : _expression = _Expression.curious;

  const OnboardingMascot.happy({required this.height, super.key})
    : _expression = _Expression.happy;

  final _Expression _expression;
  final double height;

  @override
  Widget build(BuildContext context) => Center(
    child: ExcludeSemantics(
      child: SizedBox(
        height: height,
        child: AspectRatio(
          aspectRatio: 1.28,
          child: CustomPaint(
            painter: _PlantPainter(_expression, Theme.of(context).brightness),
          ),
        ),
      ),
    ),
  );
}

class _PlantPainter extends CustomPainter {
  const _PlantPainter(this.expression, this.brightness);

  final _Expression expression;
  final Brightness brightness;

  @override
  void paint(Canvas canvas, Size size) {
    final dark = brightness == Brightness.dark;
    final ink = dark ? const Color(0xff141815) : const Color(0xff191b17);
    final paper = dark ? const Color(0xffe9e8dc) : const Color(0xfff8f6ef);
    final leaf = dark ? const Color(0xffa6bd82) : const Color(0xffa6c77e);
    final halo = dark ? const Color(0xff394638) : const Color(0xffe5eed8);
    final shield = expression == _Expression.protected;
    final stroke = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint();
    void shape(Path path, Color color) {
      canvas.drawPath(path, fill..color = color);
      canvas.drawPath(path, stroke);
    }

    canvas.save();
    canvas.scale(size.width / 240, size.height / 188);
    canvas.drawPath(
      Path()
        ..moveTo(20, 151)
        ..cubicTo(11, 99, 53, 55, 118, 52)
        ..cubicTo(185, 47, 225, 100, 218, 151)
        ..close(),
      fill..color = halo,
    );
    canvas.drawOval(
      const Rect.fromLTWH(39, 168, 163, 14),
      fill..color = halo.withValues(alpha: .65),
    );

    canvas.drawLine(const Offset(24, 85), const Offset(15, 80), stroke);
    canvas.drawLine(const Offset(36, 71), const Offset(29, 63), stroke);
    canvas.drawLine(const Offset(50, 63), const Offset(47, 54), stroke);
    canvas.drawLine(const Offset(21, 151), const Offset(221, 151), stroke);

    canvas.drawPath(
      Path()
        ..moveTo(119, 68)
        ..quadraticBezierTo(120, 50, 131, 36),
      stroke,
    );
    shape(
      Path()
        ..moveTo(126, 44)
        ..cubicTo(102, 44, 97, 13, 107, 18)
        ..cubicTo(122, 18, 128, 29, 126, 44)
        ..close(),
      leaf,
    );
    shape(
      Path()
        ..moveTo(128, 43)
        ..cubicTo(133, 25, 146, 26, 155, 31)
        ..cubicTo(153, 41, 140, 49, 128, 43)
        ..close(),
      leaf,
    );
    shape(
      Path()
        ..moveTo(50, 151)
        ..cubicTo(37, 100, 79, 65, 120, 65)
        ..cubicTo(165, 65, 199, 102, 190, 151)
        ..close(),
      paper,
    );

    final resting = expression == _Expression.resting;
    final happy = expression == _Expression.happy;
    for (final x in [94.0, 147.0]) {
      if (expression == _Expression.curious && x > 120) {
        canvas.drawOval(
          Rect.fromCenter(center: Offset(x, 111), width: 7, height: 10),
          fill..color = ink,
        );
      } else {
        final y = shield ? 103.0 : 114.0;
        canvas.drawPath(
          Path()
            ..moveTo(x - 11, y)
            ..quadraticBezierTo(
              x,
              y +
                  (resting
                      ? 15
                      : happy
                      ? -20
                      : -15),
              x + 11,
              y,
            ),
          stroke,
        );
      }
    }

    if (shield) {
      shape(
        Path()
          ..moveTo(120, 115)
          ..quadraticBezierTo(136, 123, 153, 126)
          ..quadraticBezierTo(154, 156, 120, 173)
          ..quadraticBezierTo(86, 156, 87, 126)
          ..quadraticBezierTo(104, 123, 120, 115)
          ..close(),
        leaf,
      );
      canvas.drawArc(
        const Rect.fromLTWH(114, 133, 12, 14),
        3.14,
        3.14,
        false,
        stroke,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(111, 140, 18, 13),
          const Radius.circular(2),
        ),
        stroke,
      );
    } else if (happy) {
      canvas.drawPath(
        Path()
          ..moveTo(111, 130)
          ..quadraticBezierTo(120, 138, 129, 130),
        stroke,
      );
    }

    for (final x in shield ? [86.0, 154.0] : [69.0, 171.0]) {
      shape(
        Path()..addOval(
          Rect.fromCenter(
            center: Offset(x, shield ? 139 : 147),
            width: shield ? 25 : 39,
            height: shield ? 23 : 28,
          ),
        ),
        paper,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PlantPainter oldDelegate) =>
      expression != oldDelegate.expression ||
      brightness != oldDelegate.brightness;
}
