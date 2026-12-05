import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderAbstractViewport;

import '../../app/mascot_accent.dart';
import '../../app/motion.dart';
import '../usage_widgets.dart';
import 'civil_time.dart';

class DailyCountdown extends StatelessWidget {
  const DailyCountdown({required this.clock, required this.active, super.key});

  final CivilClock clock;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final minutes = clock.remainingMs ~/ Duration.millisecondsPerMinute;
    final remaining = switch (minutes) {
      0 => '<1m',
      < 60 => '${minutes}m',
      _ => '${minutes ~/ 60}h ${minutes % 60}m',
    };
    final percent = (clock.dayFraction * 100).round();
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Caption('TODAY'),
        const SizedBox(height: 12),
        Figure(remaining, size: 32),
        const Caption('remaining today'),
      ],
    );
    final ring = _WavyRing(
      fraction: clock.dayFraction,
      percent: percent,
      active: active,
    );
    return Panel(
      child: LayoutBuilder(
        builder: (context, bounds) {
          if (bounds.maxWidth < 250 ||
              MediaQuery.textScalerOf(context).scale(14) > 20) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                details,
                const SizedBox(height: 14),
                Center(child: ring),
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: details),
              const SizedBox(width: 12),
              ring,
            ],
          );
        },
      ),
    );
  }
}

class _WavyRing extends StatefulWidget {
  const _WavyRing({
    required this.fraction,
    required this.percent,
    required this.active,
  });

  final double fraction;
  final int percent;
  final bool active;

  @override
  State<_WavyRing> createState() => _WavyRingState();
}

class _WavyRingState extends State<_WavyRing>
    with SingleTickerProviderStateMixin {
  late final motion = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
  );
  final ringKey = GlobalKey();
  ScrollPosition? position;
  bool allowMotion = false;
  bool checkScheduled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = Scrollable.maybeOf(context)?.position;
    if (next != position) {
      position?.removeListener(checkAfterLayout);
      position = next;
      position?.addListener(checkAfterLayout);
    }
  }

  void checkAfterLayout() {
    if (checkScheduled) return;
    checkScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      checkScheduled = false;
      if (!mounted) return;
      final ring = ringKey.currentContext?.findRenderObject();
      final scroll = position;
      var visible = true;
      if (ring is RenderBox &&
          ring.attached &&
          scroll != null &&
          scroll.hasPixels &&
          scroll.hasViewportDimension) {
        final viewport = RenderAbstractViewport.maybeOf(ring);
        if (viewport != null) {
          final top = viewport.getOffsetToReveal(ring, 0).offset;
          visible =
              top < scroll.pixels + scroll.viewportDimension &&
              top + ring.size.height > scroll.pixels;
        }
      }
      if (visible && allowMotion) {
        if (!motion.isAnimating) motion.repeat();
      } else if (motion.isAnimating) {
        motion.stop();
      }
    });
  }

  @override
  void dispose() {
    position?.removeListener(checkAfterLayout);
    motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final routeVisible = ModalRoute.isCurrentOf(context) ?? true;
    allowMotion =
        widget.active &&
        !reducedMotion &&
        routeVisible &&
        TickerMode.valuesOf(context).enabled;
    checkAfterLayout();
    final accent = MascotAccent.of(context);
    return Semantics(
      label: '${widget.percent}% of today remaining',
      child: ExcludeSemantics(
        child: SizedBox.square(
          key: ringKey,
          dimension: 136,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Padding(
                padding: const EdgeInsets.all(17),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: accent.container,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              RepaintBoundary(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: widget.fraction),
                  duration: AppMotion.duration(context, AppMotion.standard),
                  curve: Curves.easeOutCubic,
                  builder: (context, value, _) => CustomPaint(
                    painter: _RingPainter(
                      fraction: value,
                      motion: motion,
                      animateShape: !reducedMotion,
                      ink: accent.progress,
                      track: accent.track,
                    ),
                  ),
                ),
              ),
              Center(
                child: DefaultTextStyle.merge(
                  style: TextStyle(color: accent.onContainer),
                  child: Figure('${widget.percent}%', size: 22),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.fraction,
    required this.motion,
    required this.animateShape,
    required this.ink,
    required this.track,
  }) : super(repaint: motion);

  final double fraction;
  final Animation<double> motion;
  final bool animateShape;
  final Color ink, track;

  @override
  void paint(Canvas canvas, Size size) {
    final origin = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - 8;
    final phase = animateShape ? motion.value * 2 * math.pi : 0.0;
    Path wave(double portion) {
      final path = Path();
      final steps = (portion * 180).ceil();
      for (var i = 0; i <= steps; i++) {
        final angle = 2 * math.pi * portion * i / steps;
        final r = radius + 2.8 * math.sin(21 * angle + phase);
        final x = origin.dx + r * math.sin(angle);
        final y = origin.dy - r * math.cos(angle);
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      if (portion == 1) path.close();
      return path;
    }

    final paint = Paint()
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke
      ..color = track;
    canvas.drawPath(wave(1), paint);
    if (fraction > 0) canvas.drawPath(wave(fraction), paint..color = ink);
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) =>
      oldDelegate.fraction != fraction ||
      oldDelegate.ink != ink ||
      oldDelegate.track != track ||
      oldDelegate.animateShape != animateShape;
}
