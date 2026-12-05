import 'package:flutter/material.dart';

import '../app/mascot_accent.dart';
import '../app/motion.dart';

class ScreenList extends StatelessWidget {
  const ScreenList(this.children, {super.key});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            for (final child in children)
              Padding(padding: const EdgeInsets.only(bottom: 12), child: child),
          ],
        ),
      ),
    ),
  );
}

class SettingsLink extends StatelessWidget {
  const SettingsLink({
    required this.icon,
    required this.label,
    this.onTap,
    this.subtitle,
    this.trailingIcon = Icons.chevron_right_rounded,
    this.compact = false,
    super.key,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final String? subtitle;
  final IconData trailingIcon;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final accent = MascotAccent.of(context);
    final iconSide = compact ? 36.0 : 40.0;
    final tile = ListTile(
      contentPadding: EdgeInsets.symmetric(horizontal: compact ? 12 : 16),
      horizontalTitleGap: 12,
      minTileHeight: compact ? 52 : 60,
      leading: Container(
        width: iconSide,
        height: iconSide,
        decoration: BoxDecoration(
          color: accent.container,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, size: compact ? 20 : 22, color: accent.onContainer),
      ),
      title: Text(
        label,
        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      ),
      subtitle: subtitle == null ? null : Caption(subtitle!),
      trailing: onTap == null
          ? null
          : Icon(trailingIcon, size: 20, color: colors.onSurfaceVariant),
      onTap: onTap,
    );
    return onTap == null ? tile : PressFeedback(child: tile);
  }
}

class Panel extends StatelessWidget {
  const Panel({
    required this.child,
    this.padding = const EdgeInsets.all(18),
    super.key,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: Padding(padding: padding, child: child),
  );
}

class Caption extends StatelessWidget {
  const Caption(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
  );
}

class Figure extends StatelessWidget {
  const Figure(this.value, {this.size = 28, super.key});
  final String value;
  final double size;

  @override
  Widget build(BuildContext context) => Text(
    value,
    style: TextStyle(
      fontSize: size,
      fontWeight: FontWeight.w800,
      fontFeatures: const [FontFeature.tabularFigures()],
      height: 1.08,
    ),
  );
}

class Metrics extends StatelessWidget {
  const Metrics(this.items, {super.key});
  final List<({String value, String label})> items;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final single =
          bounds.maxWidth < 264 ||
          MediaQuery.textScalerOf(context).scale(14) > 21;
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final item in items)
            SizedBox(
              width: single ? bounds.maxWidth : (bounds.maxWidth - 12) / 2,
              child: Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Figure(item.value),
                    const SizedBox(height: 8),
                    Caption(item.label),
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );
}

class Meter extends StatelessWidget {
  const Meter(
    this.used,
    this.total, {
    required this.label,
    this.height = 10,
    super.key,
  });
  final int used, total;
  final String label;
  final double height;

  @override
  Widget build(BuildContext context) {
    final target = total == 0 ? 0.0 : (used / total).clamp(0.0, 1.0);
    return TweenAnimationBuilder<double>(
      tween: Tween(end: target),
      duration: AppMotion.duration(context, AppMotion.standard),
      curve: Curves.easeOutCubic,
      builder: (context, value, _) => LinearProgressIndicator(
        value: value,
        minHeight: height,
        borderRadius: BorderRadius.circular(12),
        semanticsLabel: '$label, $used of $total',
      ),
    );
  }
}
