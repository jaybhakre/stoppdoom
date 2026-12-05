import 'package:flutter/material.dart';

import '../core/usage.dart';
import 'app_time/app_time_widgets.dart';

class FeedIcon extends StatelessWidget {
  const FeedIcon(this.feed, {required this.size, super.key});

  final Feed feed;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (feed == Feed.shorts) {
      return SizedBox.square(
        dimension: size,
        child: const CustomPaint(painter: _ShortsMark()),
      );
    }
    return AppTimeIcon(
      feed.packageId,
      size: size,
      placeholder: feed == Feed.reels
          ? DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(size * .25),
                gradient: const LinearGradient(
                  begin: Alignment.bottomLeft,
                  end: Alignment.topRight,
                  colors: [Color(0xffffbb42), Color(0xffe52d77), Color(0xff6643ce)],
                ),
              ),
              child: Icon(Icons.camera_alt_outlined, size: size * .72, color: Colors.white),
            )
          : null,
    );
  }
}

class _ShortsMark extends CustomPainter {
  const _ShortsMark();

  @override
  void paint(Canvas canvas, Size size) {
    // The 24-unit YouTube Shorts mark from Simple Icons.
    final logo = Path()
      ..moveTo(18.931, 9.990)
      ..lineTo(17.490, 9.389)
      ..lineTo(19.207, 8.476)
      ..arcToPoint(const Offset(21.081, 2.398), radius: const Radius.circular(4.48), clockwise: false)
      ..arcToPoint(const Offset(14.991, .524), radius: const Radius.circular(4.506), clockwise: false)
      ..lineTo(4.792, 5.929)
      ..arcToPoint(const Offset(2.390, 10.122), radius: const Radius.circular(4.504), clockwise: false)
      ..arcToPoint(const Offset(5.056, 14.026), radius: const Radius.circular(4.521), clockwise: false)
      ..lineTo(6.498, 14.626)
      ..lineTo(4.792, 15.527)
      ..arcToPoint(const Offset(2.423, 19.494), radius: const Radius.circular(4.51), clockwise: false)
      ..arcToPoint(const Offset(6.930, 24), radius: const Radius.circular(4.528), clockwise: false)
      ..cubicTo(7.655, 24, 8.367, 23.826, 9.010, 23.492)
      ..lineTo(19.220, 18.086)
      ..arcToPoint(const Offset(21.610, 13.894), radius: const Radius.circular(4.494), clockwise: false)
      ..arcToPoint(const Offset(18.932, 9.990), radius: const Radius.circular(4.525), clockwise: false)
      ..close();
    final play = Path()
      ..moveTo(9.597, 8.824)
      ..lineTo(15.604, 12.008)
      ..lineTo(9.597, 15.190)
      ..close();
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    canvas.drawPath(logo, Paint()..color = const Color(0xffff0033));
    canvas.drawPath(play, Paint()..color = Colors.white);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ShortsMark oldDelegate) => false;
}
