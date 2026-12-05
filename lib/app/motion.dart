import 'package:flutter/material.dart';

/// Shared, restrained motion timings for Stoppdoom's UI.
abstract final class AppMotion {
  static const quick = Duration(milliseconds: 180);
  static const settle = Duration(milliseconds: 360);
  static const tab = Duration(milliseconds: 400);
  static const page = Duration(milliseconds: 360);
  static const standard = Duration(milliseconds: 320);
  static const expressive = Duration(milliseconds: 380);

  static Duration duration(BuildContext context, Duration value) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : value;

  static Widget pageTransition(
    Widget child,
    Animation<double> animation,
  ) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    final transition = FadeTransition(
      opacity: curved,
      child: ScaleTransition(
        scale: Tween<double>(begin: .985, end: 1).animate(curved),
        child: RepaintBoundary(child: child),
      ),
    );
    return AnimatedBuilder(
      animation: animation,
      child: transition,
      builder: (context, child) => TickerMode(
        enabled: animation.status != AnimationStatus.reverse,
        child: child!,
      ),
    );
  }

  static Widget valueTransition(
    Widget child,
    Animation<double> animation,
  ) => FadeTransition(
    opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
    child: SlideTransition(
      position: Tween<Offset>(
        begin: const Offset(0, .12),
        end: Offset.zero,
      ).animate(CurvedAnimation(parent: animation, curve: Curves.easeOutCubic)),
      child: child,
    ),
  );
}

class PressFeedback extends StatefulWidget {
  const PressFeedback({required this.child, super.key});

  final Widget child;

  @override
  State<PressFeedback> createState() => _PressFeedbackState();
}

class _PressFeedbackState extends State<PressFeedback> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => setState(() => _pressed = true),
    onPointerUp: (_) => setState(() => _pressed = false),
    onPointerCancel: (_) => setState(() => _pressed = false),
    child: AnimatedScale(
      scale: _pressed && !MediaQuery.disableAnimationsOf(context) ? .985 : 1,
      duration: AppMotion.duration(context, AppMotion.quick),
      curve: Curves.easeOutCubic,
      child: widget.child,
    ),
  );
}
