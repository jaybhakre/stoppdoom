import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app/mascot_accent.dart';
import '../app/theme.dart';

const _barWidthFactor = .62;
const _barRadius = BorderRadius.all(Radius.circular(5));

class ActivitySample {
  const ActivitySample({
    required this.label,
    required this.tick,
    required this.views,
    required this.complete,
    this.shortDate,
    this.upcoming = false,
  });

  final String label, tick;
  final String? shortDate;
  final int? views;
  final bool complete, upcoming;

  String get detail {
    if (upcoming) return '$label · Upcoming';
    final count = views;
    if (count == null) return '$label · Tracking data unavailable';
    final usage = count == 1 ? '1 view' : '$count views';
    return complete
        ? '$label · $usage'
        : '$label · $usage recorded (partial coverage)';
  }
}

/// A discrete activity series with one focusable control per sample.
class ActivityBars extends StatefulWidget {
  const ActivityBars(
    this.samples, {
    this.highlight,
    this.highlightLabel = 'Today',
    this.sparseTicks,
    this.showCoverageHelp = true,
    this.tintRecordedBars = false,
    super.key,
  });

  final List<ActivitySample> samples;
  final int? highlight;
  final String highlightLabel;
  final Map<int, String>? sparseTicks;
  final bool showCoverageHelp, tintRecordedBars;

  @override
  State<ActivityBars> createState() => _ActivityBarsState();
}

class _ActivityBarsState extends State<ActivityBars> {
  int? selected;

  @override
  void didUpdateWidget(ActivityBars oldWidget) {
    super.didUpdateWidget(oldWidget);
    final index = selected;
    if (index != null &&
        (index >= widget.samples.length ||
            widget.samples[index].label != oldWidget.samples[index].label)) {
      selected = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final samples = widget.samples;
    if (samples.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final labelStyle = theme.textTheme.labelMedium!.copyWith(
      color: colors.onSurfaceVariant,
    );
    final scale = MediaQuery.textScalerOf(context);
    final loc = MaterialLocalizations.of(context);
    final maxViews = samples.fold(
      0,
      (max, sample) => math.max(max, sample.views ?? 0),
    );
    final step = _axisStep(maxViews);
    final labels = [for (var i = 4; i >= 0; i--) loc.formatDecimal(i * step)];
    final measurement = TextPainter(
      textDirection: Directionality.of(context),
      textScaler: scale,
      text: TextSpan(text: labels.first, style: labelStyle),
    )..layout();
    final axisWidth = measurement.width.ceilToDouble();
    final labelHeight = measurement.height.ceilToDouble();
    measurement.dispose();
    final plotHeight = math.max(104.0, 4 * labelHeight);
    final highlighted = widget.highlight;
    final defaultIndex =
        highlighted != null && highlighted >= 0 && highlighted < samples.length
        ? highlighted
        : samples.length - 1;
    final selectedIndex = selected ?? defaultIndex;
    final detail = samples[selectedIndex];
    final sparseTicks = widget.sparseTicks;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            SizedBox(
              width: axisWidth,
              height: plotHeight + labelHeight,
              child: ExcludeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (final label in labels) Text(label, style: labelStyle),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: labelHeight / 2),
                child: SizedBox(
                  height: plotHeight,
                  child: LayoutBuilder(
                    builder: (context, bounds) {
                      final plot = CustomPaint(
                        painter: _ChartGrid(colors.outlineVariant),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (var index = 0; index < samples.length; index++)
                              Expanded(
                                child: _bar(
                                  samples[index],
                                  plotHeight,
                                  step * 4,
                                  index,
                                  context,
                                  isSelected: index == selectedIndex,
                                ),
                              ),
                          ],
                        ),
                      );
                      if (samples.length <= 8 || bounds.maxWidth == 0) {
                        return plot;
                      }
                      void selectAt(Offset point) {
                        final x =
                            Directionality.of(context) == TextDirection.rtl
                            ? bounds.maxWidth - point.dx
                            : point.dx;
                        final index = (x * samples.length / bounds.maxWidth)
                            .floor()
                            .clamp(0, samples.length - 1);
                        if (index != selected) setState(() => selected = index);
                      }

                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onHorizontalDragStart: (event) =>
                            selectAt(event.localPosition),
                        onHorizontalDragUpdate: (event) =>
                            selectAt(event.localPosition),
                        child: plot,
                      );
                    },
                  ),
                ),
              ),
            ),
          ],
        ),
        if (sparseTicks?.isNotEmpty ??
            samples.any((sample) => sample.tick.isNotEmpty))
          Padding(
            padding: EdgeInsetsDirectional.only(start: axisWidth + 8),
            child: sparseTicks != null
                ? _SparseTicks(
                    ticks: sparseTicks,
                    count: samples.length,
                    style: labelStyle,
                    height: labelHeight,
                  )
                : Row(
                    children: [
                      for (var i = 0; i < samples.length; i++)
                        Expanded(
                          child: ExcludeSemantics(
                            child: Text(
                              samples[i].tick,
                              textAlign: TextAlign.center,
                              style: labelStyle.copyWith(
                                color: widget.highlight == i
                                    ? colors.onSurface
                                    : null,
                                fontWeight: selectedIndex == i
                                    ? FontWeight.w800
                                    : FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
        const SizedBox(height: 10),
        _ActivityDetail(
          sample: detail,
          showCoverageHelp: widget.showCoverageHelp,
        ),
      ],
    );
  }

  Widget _bar(
    ActivitySample sample,
    double height,
    int maximum,
    int index,
    BuildContext context, {
    required bool isSelected,
  }) {
    final colors = Theme.of(context).colorScheme;
    final accent = MascotAccent.of(context);
    final count = sample.views;
    final current = widget.highlight == index;
    final color = isSelected
        ? accent.accent
        : widget.tintRecordedBars && (count ?? 0) > 0
        ? accent.accent.withValues(alpha: .86)
        : colors.onSurfaceVariant.withValues(alpha: .72);
    final barHeight = count == null
        ? 3.0
        : math.max(3.0, height * count / maximum);
    final inkColor = count == null ? colors.onSurface : colors.surface;
    void select() => setState(() => selected = index);
    return Semantics(
      button: true,
      selected: isSelected,
      label: current
          ? '${widget.highlightLabel} · ${sample.detail}'
          : sample.detail,
      onTap: select,
      excludeSemantics: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: select,
          customBorder: _BarInkShape(barHeight),
          overlayColor: AppTheme.interactionOverlay(inkColor),
          child: Align(
            alignment: Alignment.bottomCenter,
            child: FractionallySizedBox(
              widthFactor: _barWidthFactor,
              child: Ink(
                height: barHeight,
                decoration: BoxDecoration(
                  color: count == null ? null : color,
                  border: count == null && !sample.upcoming
                      ? Border.all(
                          color: isSelected ? accent.accent : colors.outline,
                        )
                      : null,
                  borderRadius: _barRadius,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SparseTicks extends StatelessWidget {
  const _SparseTicks({
    required this.ticks,
    required this.count,
    required this.style,
    required this.height,
  });

  final Map<int, String> ticks;
  final int count;
  final TextStyle style;
  final double height;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      height: height,
      child: LayoutBuilder(
        builder: (context, bounds) {
          final width = bounds.maxWidth;
          final labelWidth = width / ticks.length;
          return Stack(
            children: [
              for (final tick in ticks.entries)
                PositionedDirectional(
                  start: (width * (tick.key + .5) / count - labelWidth / 2)
                      .clamp(0.0, width - labelWidth),
                  width: labelWidth,
                  child: FittedBox(
                    alignment: tick.key == 0
                        ? AlignmentDirectional.centerStart
                        : tick.key == count - 1
                        ? AlignmentDirectional.centerEnd
                        : Alignment.center,
                    fit: BoxFit.scaleDown,
                    child: Text(tick.value, maxLines: 1, style: style),
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );
}

class _ActivityDetail extends StatelessWidget {
  const _ActivityDetail({required this.sample, required this.showCoverageHelp});

  final ActivitySample sample;
  final bool showCoverageHelp;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final count = sample.views;
    final label = count == null
        ? (sample.upcoming ? 'Upcoming' : 'Unavailable')
        : '${MaterialLocalizations.of(context).formatDecimal(count)} ${count == 1 ? 'view' : 'views'}';
    final style = theme.textTheme.labelMedium;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: MascotAccent.of(context).container,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Padding(
        padding: EdgeInsetsDirectional.fromSTEB(
          showCoverageHelp ? 2 : 12,
          0,
          12,
          0,
        ),
        child: Row(
          children: [
            if (showCoverageHelp)
              IconButton(
                tooltip: 'About scrolling activity',
                iconSize: 18,
                style: IconButton.styleFrom(
                  minimumSize: const Size.square(48),
                  padding: EdgeInsets.zero,
                ),
                icon: const Icon(Icons.info_outline_rounded),
                onPressed: () => _showActivityHelp(context),
              ),
            Expanded(
              child: Semantics(
                container: true,
                liveRegion: true,
                label:
                    '${showCoverageHelp ? 'Day details' : 'Selected interval'} · ${sample.detail}',
                excludeSemantics: true,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            FittedBox(
                              alignment: AlignmentDirectional.centerStart,
                              fit: BoxFit.scaleDown,
                              child: Text(
                                sample.shortDate ?? sample.label,
                                maxLines: 1,
                                softWrap: false,
                                style: style,
                              ),
                            ),
                            if (count != null && !sample.complete)
                              Text(
                                'Partial coverage',
                                style: style?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: SizedBox(
                          height: 16,
                          width: 1,
                          child: ColoredBox(color: colors.outlineVariant),
                        ),
                      ),
                      Flexible(
                        child: Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: Text(
                            label,
                            textAlign: TextAlign.end,
                            style: style?.copyWith(fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showActivityHelp(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (context) {
        final heading = Theme.of(context).textTheme.titleSmall;
        return AlertDialog(
          title: const Text('About scrolling activity'),
          scrollable: true,
          content: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Recorded views', style: heading),
              const SizedBox(height: 4),
              const Text(
                'The seven-day total adds the Reels and Shorts views Stoppdoom recorded. '
                'Tap a bar to see that day’s count.',
              ),
              const SizedBox(height: 16),
              Text('Partial coverage', style: heading),
              const SizedBox(height: 4),
              const Text(
                'Some views were recorded, but Stoppdoom could not verify tracking for '
                'the whole day so far. This can happen if tracking started later or '
                'was interrupted. The count may miss views from those gaps.',
              ),
              const SizedBox(height: 16),
              Text('Unavailable days', style: heading),
              const SizedBox(height: 4),
              const Text(
                'An outlined mark means there are no recorded views and tracking coverage '
                'could not be verified. A filled mark at zero means zero views were recorded '
                'with verified coverage.',
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Done'),
            ),
          ],
        );
      },
    );
  }
}

/// Keeps the whole column tappable while confining ink to the visible bar.
class _BarInkShape extends ShapeBorder {
  const _BarInkShape(this.height);

  final double height;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    final bar = Rect.fromCenter(
      center: Offset(rect.center.dx, rect.bottom - height / 2),
      width: rect.width * _barWidthFactor,
      height: height,
    );
    return Path()..addRRect(_barRadius.toRRect(bar).scaleRadii());
  }

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      getOuterPath(rect, textDirection: textDirection);

  @override
  ShapeBorder scale(double t) => _BarInkShape(height * t);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {}
}

int _axisStep(int maximum) {
  if (maximum <= 4) return 1;
  final rough = maximum / 4;
  final magnitude = math.pow(10, (math.log(rough) / math.ln10).floor());
  for (final multiple in [1, 2, 2.5, 5, 10]) {
    final step = (magnitude * multiple).ceil();
    if (step >= rough) return step;
  }
  return rough.ceil();
}

class _ChartGrid extends CustomPainter {
  const _ChartGrid(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()..color = color;
    for (var row = 0; row <= 4; row++) {
      final y = size.height * row / 4;
      if (row == 4) {
        canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
        continue;
      }
      for (var x = 0.0; x < size.width; x += 6) {
        canvas.drawLine(
          Offset(x, y),
          Offset(math.min(x + 3, size.width), y),
          line,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_ChartGrid oldDelegate) => oldDelegate.color != color;
}
