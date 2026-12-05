import 'package:flutter/material.dart';

import '../../app/mascot_accent.dart';
import '../../app/motion.dart';
import '../../core/usage.dart';
import '../usage_widgets.dart' show Figure;

enum TrackingStatus { checking, active, inactive, unavailable }

class HomeCard extends StatelessWidget {
  const HomeCard({
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.color,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    color: color,
    child: Padding(padding: padding, child: child),
  );
}

class HomeCardTitle extends StatelessWidget {
  const HomeCardTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      text,
      style: Theme.of(
        context,
      ).textTheme.titleMedium!.copyWith(fontWeight: FontWeight.w600),
    ),
  );
}

class HomeCaption extends StatelessWidget {
  const HomeCaption(this.text, {this.color, super.key});
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: Theme.of(context).textTheme.bodyMedium!.copyWith(
      color: color ?? Theme.of(context).colorScheme.onSurfaceVariant,
    ),
  );
}

enum MascotFeedback {
  healthy('healthy', "You're doing well!", 'Keep it intentional.'),
  tired('tired', 'Slow down a little.', "You've used half your budget."),
  exhausted('exhausted', 'Time for a break.', "You're approaching your limit."),
  wilted('wilted', "That's enough for today.", 'Give your mind some rest.');

  const MascotFeedback(this.asset, this.title, this.message);
  final String asset, title, message;

  static MascotFeedback? forUsage({
    required bool active,
    required int? count,
    required int? limit,
  }) {
    if (!active || count == null || limit == null || limit <= 0) return null;
    if (count >= limit) return wilted;
    if (count * 10 >= limit * 7) return exhausted;
    if (count * 2 >= limit) return tired;
    return healthy;
  }

  static MascotFeedback? forDay(Usage? day, {required bool active}) {
    if (!active || day == null) return null;
    var used = 0;
    var limit = 0;
    for (final feed in Feed.values) {
      final budget = day.budgets[feed];
      if (budget == null || !budget.enabled) continue;
      if (budget.limit <= 0) return null;
      limit += budget.limit;
      used += day.count(feed: feed);
    }
    return forUsage(active: active, count: used, limit: limit);
  }
}

class MascotCard extends StatelessWidget {
  const MascotCard({
    required this.feedback,
    required this.status,
    this.onEnableTracking,
    super.key,
  });

  final MascotFeedback? feedback;
  final TrackingStatus status;
  final VoidCallback? onEnableTracking;

  @override
  Widget build(BuildContext context) {
    final mood = feedback;
    final missing = switch (status) {
      TrackingStatus.inactive => (
        'Tracking is off',
        'Enable tracking to see daily feedback.',
      ),
      TrackingStatus.checking => (
        'Checking tracking',
        'Daily feedback will appear when tracking is ready.',
      ),
      TrackingStatus.unavailable => (
        'Tracking unavailable',
        'Daily feedback needs tracking data.',
      ),
      TrackingStatus.active => (
        'Set a daily budget',
        'A valid limit is needed for daily feedback.',
      ),
    };
    final copy = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        HomeCardTitle(mood?.title ?? missing.$1),
        const SizedBox(height: 5),
        HomeCaption(mood?.message ?? missing.$2),
      ],
    );
    if (mood == null) {
      if (onEnableTracking == null) return HomeCard(child: copy);
      final action = FilledButton(
        onPressed: onEnableTracking,
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 40),
          padding: const EdgeInsets.symmetric(horizontal: 16),
        ),
        child: const Text('Enable'),
      );
      return HomeCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth < 225 ||
                MediaQuery.textScalerOf(context).scale(14) > 19) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  copy,
                  const SizedBox(height: 8),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: action,
                  ),
                ],
              );
            }
            return Row(
              children: [
                Expanded(child: copy),
                const SizedBox(width: 12),
                action,
              ],
            );
          },
        ),
      );
    }

    return HomeCard(
      color: MascotAccent.of(context).mascotSurface,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final image = SizedBox(
            width: (constraints.maxWidth * .41).clamp(78, 160).toDouble(),
            child: AspectRatio(
              aspectRatio: 336 / 240,
              child: ExcludeSemantics(
                child: AnimatedSwitcher(
                  duration: AppMotion.duration(context, AppMotion.standard),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: AppMotion.valueTransition,
                  child: Image.asset(
                    'assets/mascot/${mood.asset}.png',
                    key: ValueKey(mood),
                    fit: BoxFit.contain,
                    gaplessPlayback: true,
                  ),
                ),
              ),
            ),
          );
          // Keep a legible text column at high font scales without changing the art.
          if (constraints.maxWidth < 200) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [image, const Divider(height: 20), copy],
            );
          }
          return IntrinsicHeight(
            child: Row(
              children: [
                image,
                const VerticalDivider(width: 28, indent: 4, endIndent: 4),
                Expanded(
                  child: Center(
                    child: SizedBox(width: double.infinity, child: copy),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class ConsumptionCard extends StatelessWidget {
  const ConsumptionCard({
    required this.views,
    required this.limit,
    this.retry,
    super.key,
  });

  final int? views, limit;
  final VoidCallback? retry;

  @override
  Widget build(BuildContext context) {
    final count = views;
    final budget = limit;
    final loc = MaterialLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final accent = MascotAccent.of(context);
    final ratio = (count != null && budget != null && budget > 0
            ? count / budget
            : 0.0)
        .clamp(0.0, 1.0);
    final message = switch ((count, budget)) {
      (null, _) => 'Usage data unavailable',
      (_, null) => 'No active daily budget',
      (final used?, final total?) when used > total =>
        '${loc.formatDecimal(used - total)} ${used - total == 1 ? 'view' : 'views'} over budget',
      (final used?, final total?) when used == total => 'Daily budget reached',
      (final used?, final total?) =>
        '${loc.formatDecimal(total - used)} views remaining today',
    };
    return HomeCard(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(child: HomeCardTitle("Today's scrolling")),
              const SizedBox(width: 8),
              Icon(
                Icons.track_changes_outlined,
                size: 24,
                color: colors.onSurfaceVariant,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (count != null)
                Figure(loc.formatDecimal(count), size: 44)
              else
                Semantics(
                  label: 'View count unavailable',
                  child: const ExcludeSemantics(child: Figure('—', size: 44)),
                ),
              HomeCaption(
                budget == null
                    ? 'views'
                    : '/ ${loc.formatDecimal(budget)} views',
              ),
            ],
          ),
          const SizedBox(height: 10),
          Semantics(
            label: 'Combined daily budget',
            value: count != null && budget != null
                ? '$count of $budget views'
                : 'Usage unavailable',
            excludeSemantics: true,
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: ratio),
              duration: AppMotion.duration(context, AppMotion.standard),
              curve: Curves.easeOutCubic,
              builder: (context, value, _) => SizedBox(
                width: double.infinity,
                height: 12,
                child: CustomPaint(
                  painter: _DailyProgressWave(
                    value,
                    accent.progress,
                    accent.track,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          if (count != null && budget != null)
            DecoratedBox(
              decoration: ShapeDecoration(
                shape: const StadiumBorder(),
                color: accent.container,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: HomeCaption(message, color: accent.onContainer),
              ),
            )
          else
            HomeCaption(message),
          if (retry != null)
            TextButton(onPressed: retry, child: const Text('Retry')),
        ],
      ),
    );
  }
}

class _DailyProgressWave extends CustomPainter {
  const _DailyProgressWave(this.value, this.activeColor, this.trackColor);

  final double value;
  final Color activeColor, trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0) return;

    final thickness = size.width < 6 ? size.width / 2 : 6.0;
    const amplitude = 3.2;
    final inset = thickness / 2;
    final length = size.width - thickness;
    final waveCount = (length / 11).ceil();
    final halfWave = length / waveCount;
    final center = size.height / 2;
    final wave = Path()..moveTo(inset, center);
    var direction = -1.0;
    for (var i = 0; i < waveCount; i++) {
      final x = inset + i * halfWave;
      wave.cubicTo(
        x + halfWave / 3,
        center + direction * amplitude,
        x + halfWave * 2 / 3,
        center + direction * amplitude,
        x + halfWave,
        center,
      );
      direction = -direction;
    }
    // Round the outer ends and clip the fill at the exact horizontal ratio.
    final stroke = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = thickness
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(wave, stroke);
    if (value == 0) return;
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, size.width * value, size.height));
    canvas.drawPath(wave, stroke..color = activeColor);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_DailyProgressWave oldDelegate) =>
      value != oldDelegate.value ||
      activeColor != oldDelegate.activeColor ||
      trackColor != oldDelegate.trackColor;
}

class StreakCard extends StatelessWidget {
  const StreakCard({required this.today, required this.streak, super.key});

  final DateTime today;
  final StreakSummary? streak;

  @override
  Widget build(BuildContext context) {
    final count = streak?.count;
    final loc = MaterialLocalizations.of(context);
    final monday = civil(today, 1 - today.weekday);
    return HomeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.local_fire_department_outlined,
                size: 29,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 12),
              const Expanded(child: HomeCardTitle('Streak')),
              const SizedBox(width: 8),
              if (count != null)
                Flexible(
                  child: Figure(
                    '${loc.formatDecimal(count)} ${count == 1 ? 'day' : 'days'}',
                    size: 24,
                  ),
                )
              else
                const Flexible(child: HomeCaption('Unavailable')),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(child: _indicator(civil(monday, i), loc, context)),
            ],
          ),
          if (count == 0) ...[
            const SizedBox(height: 10),
            const HomeCaption('Only verified completed days count.'),
          ],
        ],
      ),
    );
  }

  Widget _indicator(
    DateTime date,
    MaterialLocalizations loc,
    BuildContext context,
  ) {
    final colors = Theme.of(context).colorScheme;
    final current = date == today;
    final past = date.isBefore(today);
    final completed = past ? streak?.completed[dateKey(date)] : null;
    final status = switch (completed) {
      true => 'Within limits',
      false => 'Limit exceeded',
      null when current => 'In progress',
      null when past => 'Unverified',
      null => 'Upcoming',
    };
    final icon = switch (completed) {
      true => Icons.check_rounded,
      false => Icons.close_rounded,
      null when current => Icons.more_horiz_rounded,
      null when past => Icons.remove_rounded,
      null => null,
    };
    return Semantics(
      label: '${loc.formatFullDate(date)} · $status',
      excludeSemantics: true,
      child: Column(
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: completed == true
                  ? colors.secondary
                  : colors.surfaceContainerHighest,
              border: current ? Border.all(color: colors.outline) : null,
              borderRadius: BorderRadius.circular(7),
            ),
            child: SizedBox.square(
              dimension: 24,
              child: icon == null
                  ? null
                  : Icon(
                      icon,
                      size: 15,
                      color: completed == true
                          ? colors.onSecondary
                          : colors.onSurfaceVariant,
                    ),
            ),
          ),
          const SizedBox(height: 5),
          Text(
            loc.narrowWeekdays[date.weekday % 7],
            style: Theme.of(context).textTheme.labelMedium,
          ),
        ],
      ),
    );
  }
}
