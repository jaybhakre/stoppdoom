import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import 'mascot_accent.dart';
import 'motion.dart';
import 'theme.dart';

class NavigationDock extends StatefulWidget {
  const NavigationDock({
    required this.selected,
    required this.onSelect,
    super.key,
  });

  final int selected;
  final ValueChanged<int> onSelect;

  @override
  State<NavigationDock> createState() => _NavigationDockState();
}

class _NavigationDockState extends State<NavigationDock>
    with TickerProviderStateMixin {
  static const _tabs = [
    (label: 'Home', icon: Icons.home_outlined),
    (label: 'Insights', icon: Icons.bar_chart_outlined),
    (label: 'Limits', icon: Icons.tune_outlined),
    (label: 'Time', icon: Icons.schedule_outlined),
  ];

  late final AnimationController _position;
  late final AnimationController _stretch;
  bool _dragging = false;
  bool _stretchRight = true;
  double _dragStartX = 0;
  double _pointerDownX = 0;
  double _dragStartIndex = 0;
  int _settleTarget = 0;

  double get _lastIndex => (_tabs.length - 1).toDouble();

  AlignmentDirectional get _indicatorAlignment => AlignmentDirectional(
    -1 + 2 * _position.value / _lastIndex,
    0,
  );

  Widget _dragTarget(BuildContext context, double width, double height) =>
      SizedBox(
        width: width,
        height: height,
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onHorizontalDragDown: (details) {
            _pointerDownX = details.globalPosition.dx;
          },
          onHorizontalDragStart: (details) => _startDrag(
            details,
            width,
            Directionality.of(context),
          ),
          onHorizontalDragUpdate: (details) => _updateDrag(
            details,
            width,
            Directionality.of(context),
          ),
          onHorizontalDragEnd: (details) => _endDrag(details, width),
          onHorizontalDragCancel: _cancelDrag,
          child: const SizedBox.expand(),
        ),
      );

  @override
  void initState() {
    super.initState();
    _settleTarget = widget.selected;
    _position = AnimationController(
      vsync: this,
      lowerBound: 0,
      upperBound: _lastIndex,
      value: widget.selected.toDouble(),
    );
    _stretch = AnimationController(
      vsync: this,
      lowerBound: 1,
      upperBound: 1.2,
      value: 1,
    );
  }

  @override
  void didUpdateWidget(covariant NavigationDock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected != widget.selected &&
        widget.selected != _settleTarget) {
      _dragging = false;
      _settle(widget.selected, velocity: _position.velocity);
      _recoverShape();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _position.value = widget.selected.toDouble();
      _stretch.value = 1;
      _dragging = false;
    }
  }

  void _startDrag(
    DragStartDetails details,
    double tabWidth,
    TextDirection direction,
  ) {
    final logicalDirection = direction == TextDirection.ltr ? 1.0 : -1.0;
    final positionAtRecognition = _position.value;
    _position.stop(canceled: true);
    _dragging = true;
    _dragStartX = _pointerDownX;
    _dragStartIndex = positionAtRecognition -
        (details.globalPosition.dx - _pointerDownX) *
            logicalDirection /
            tabWidth;
    _stretch.value = 1;
  }

  void _updateDrag(
    DragUpdateDetails details,
    double tabWidth,
    TextDirection direction,
  ) {
    final logicalDirection = direction == TextDirection.ltr ? 1.0 : -1.0;
    final distance = details.globalPosition.dx - _dragStartX;
    _position.value = (_dragStartIndex + distance * logicalDirection / tabWidth)
        .clamp(0.0, _lastIndex)
        .toDouble();
    final offsetFromTab = _position.value - _position.value.roundToDouble();
    _stretchRight = offsetFromTab * logicalDirection >= 0;
    _stretch.value = (1 + offsetFromTab.abs() * .24)
        .clamp(1.0, 1.12)
        .toDouble();
  }

  void _endDrag(DragEndDetails details, double tabWidth) {
    final target = _position.value.round().clamp(0, _tabs.length - 1).toInt();
    final logicalDirection = Directionality.of(context) == TextDirection.ltr
        ? 1.0
        : -1.0;
    final velocity = ((details.velocity.pixelsPerSecond.dx * logicalDirection) /
            tabWidth)
        .clamp(-10.0, 10.0)
        .toDouble();
    _dragging = false;
    _settle(target, velocity: velocity);
    _recoverShape();
    if (target != widget.selected) widget.onSelect(target);
  }

  void _cancelDrag() {
    if (!_dragging) return;
    _dragging = false;
    _settle(widget.selected, velocity: 0);
    _recoverShape();
  }

  void _settle(int target, {required double velocity}) {
    _settleTarget = target;
    if (MediaQuery.disableAnimationsOf(context)) {
      _position.value = target.toDouble();
      return;
    }
    _position.animateWith(
      SpringSimulation(
        const SpringDescription(mass: 1, stiffness: 240, damping: 31),
        _position.value,
        target.toDouble(),
        velocity,
      ),
    );
  }

  void _recoverShape() {
    if (MediaQuery.disableAnimationsOf(context)) {
      _stretch.value = 1;
      return;
    }
    _stretch.animateTo(
      1,
      duration: AppMotion.duration(context, AppMotion.settle),
      curve: Curves.easeOutQuart,
    );
  }

  void _tapTab(int index) {
    if (index == widget.selected) return;
    _settleTarget = index;
    if (MediaQuery.disableAnimationsOf(context)) {
      _position.value = index.toDouble();
    } else {
      _position.animateTo(
        index.toDouble(),
        duration: AppMotion.duration(context, AppMotion.tab),
        curve: Curves.easeOutQuart,
      );
    }
    widget.onSelect(index);
  }

  @override
  void dispose() {
    _position.dispose();
    _stretch.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final accent = MascotAccent.of(context);
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Material(
            color: colors.surfaceContainer,
            shape: const StadiumBorder(),
            clipBehavior: Clip.antiAlias,
            elevation: 3,
            shadowColor: Colors.black.withValues(alpha: .20),
            child: Padding(
              padding: const EdgeInsets.all(5),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: LayoutBuilder(
                      builder: (context, bounds) {
                        final tabWidth = bounds.maxWidth / _tabs.length;
                        final indicator = SizedBox(
                          width: tabWidth,
                          height: bounds.maxHeight,
                          child: AnimatedBuilder(
                            animation: _stretch,
                            builder: (context, _) => Transform.scale(
                              scaleX: _stretch.value,
                              alignment: _stretchRight
                                  ? Alignment.centerLeft
                                  : Alignment.centerRight,
                              child: DecoratedBox(
                                decoration: ShapeDecoration(
                                  shape: const StadiumBorder(),
                                  color: accent.accent,
                                ),
                              ),
                            ),
                          ),
                        );
                        return AnimatedBuilder(
                          animation: _position,
                          child: indicator,
                          builder: (context, child) => Align(
                            alignment: _indicatorAlignment,
                            child: child,
                          ),
                        );
                      },
                    ),
                  ),
                  Material(
                    type: MaterialType.transparency,
                    child: Row(
                      children: [
                        for (var index = 0; index < _tabs.length; index++)
                          Expanded(
                            child: Semantics(
                              button: true,
                              selected: index == widget.selected,
                              child: InkWell(
                                customBorder: const StadiumBorder(),
                                overlayColor: AppTheme.interactionOverlay(
                                  index == widget.selected
                                      ? accent.foreground
                                      : colors.onSurface,
                                ),
                                onTap: () => _tapTab(index),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 2,
                                    vertical: 8,
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      TweenAnimationBuilder<Color?>(
                                        tween: ColorTween(
                                          end: index == widget.selected
                                              ? accent.foreground
                                              : colors.onSurface,
                                        ),
                                        duration: AppMotion.duration(
                                          context,
                                          AppMotion.quick,
                                        ),
                                        builder: (context, color, _) => Icon(
                                          _tabs[index].icon,
                                          size: 21,
                                          color: color,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      AnimatedDefaultTextStyle(
                                        duration: AppMotion.duration(
                                          context,
                                          AppMotion.quick,
                                        ),
                                        curve: Curves.easeOutCubic,
                                        style: theme.textTheme.labelMedium!
                                            .copyWith(
                                              color: index == widget.selected
                                                  ? accent.foreground
                                                  : colors.onSurface,
                                              fontWeight: FontWeight.w700,
                                            ),
                                        child: Text(
                                          _tabs[index].label,
                                          textScaler: MediaQuery.textScalerOf(
                                            context,
                                          ).clamp(maxScaleFactor: 1.6),
                                          textAlign: TextAlign.center,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Positioned.fill(
                    child: LayoutBuilder(
                      builder: (context, bounds) {
                        final tabWidth = bounds.maxWidth / _tabs.length;
                        return AnimatedBuilder(
                          animation: _position,
                          child: _dragTarget(
                            context,
                            tabWidth,
                            bounds.maxHeight,
                          ),
                          builder: (context, child) => Align(
                            alignment: _indicatorAlignment,
                            child: child,
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
