import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Tonal surfaces and interaction colours shared by all Stoppdoom screens.
@immutable
class MascotAccent extends ThemeExtension<MascotAccent> {
  const MascotAccent({
    required this.accent,
    required this.foreground,
    required this.container,
    required this.background,
    required this.cardSurface,
    required this.mascotSurface,
    required this.secondaryText,
    required this.divider,
    required this.onContainer,
    required this.track,
    required this.progress,
  });

  final Color accent, foreground, container, onContainer, track, progress;
  final Color background, cardSurface, mascotSurface, secondaryText, divider;

  static MascotAccent of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<MascotAccent>() ??
        MascotAccent.neutral(theme.colorScheme);
  }

  factory MascotAccent.neutral(ColorScheme colors) => MascotAccent(
    accent: colors.primary,
    foreground: colors.onPrimary,
    container: colors.surfaceContainerHighest,
    background: colors.surface,
    cardSurface: colors.surfaceContainer,
    mascotSurface: colors.surfaceContainer,
    secondaryText: colors.onSurfaceVariant,
    divider: colors.outlineVariant,
    onContainer: colors.onSurface,
    track: colors.brightness == Brightness.dark
        ? const Color(0xff6e6e6e)
        : const Color(0xff858585),
    progress: colors.primary,
  );

  factory MascotAccent.fromJson(Map<String, dynamic> json) {
    Color color(String name) => Color(
      0xff000000 | int.parse((json[name] as String).substring(1), radix: 16),
    );
    return MascotAccent(
      accent: color('accent'),
      foreground: color('foreground'),
      container: color('container'),
      background: color('background'),
      cardSurface: color('cardSurface'),
      mascotSurface: color('mascotSurface'),
      secondaryText: color('secondaryText'),
      divider: color('divider'),
      onContainer: color('onContainer'),
      track: color('track'),
      progress: color('progress'),
    );
  }

  @override
  MascotAccent copyWith({
    Color? accent,
    Color? foreground,
    Color? container,
    Color? background,
    Color? cardSurface,
    Color? mascotSurface,
    Color? secondaryText,
    Color? divider,
    Color? onContainer,
    Color? track,
    Color? progress,
  }) => MascotAccent(
    accent: accent ?? this.accent,
    foreground: foreground ?? this.foreground,
    container: container ?? this.container,
    background: background ?? this.background,
    cardSurface: cardSurface ?? this.cardSurface,
    mascotSurface: mascotSurface ?? this.mascotSurface,
    secondaryText: secondaryText ?? this.secondaryText,
    divider: divider ?? this.divider,
    onContainer: onContainer ?? this.onContainer,
    track: track ?? this.track,
    progress: progress ?? this.progress,
  );

  @override
  MascotAccent lerp(MascotAccent? other, double t) {
    if (other == null) return this;
    return MascotAccent(
      accent: Color.lerp(accent, other.accent, t)!,
      foreground: Color.lerp(foreground, other.foreground, t)!,
      container: Color.lerp(container, other.container, t)!,
      background: Color.lerp(background, other.background, t)!,
      cardSurface: Color.lerp(cardSurface, other.cardSurface, t)!,
      mascotSurface: Color.lerp(mascotSurface, other.mascotSurface, t)!,
      secondaryText: Color.lerp(secondaryText, other.secondaryText, t)!,
      divider: Color.lerp(divider, other.divider, t)!,
      onContainer: Color.lerp(onContainer, other.onContainer, t)!,
      track: Color.lerp(track, other.track, t)!,
      progress: Color.lerp(progress, other.progress, t)!,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is MascotAccent &&
      accent == other.accent &&
      foreground == other.foreground &&
      container == other.container &&
      background == other.background &&
      cardSurface == other.cardSurface &&
      mascotSurface == other.mascotSurface &&
      secondaryText == other.secondaryText &&
      divider == other.divider &&
      onContainer == other.onContainer &&
      track == other.track &&
      progress == other.progress;

  @override
  int get hashCode => Object.hash(
    accent,
    foreground,
    container,
    background,
    cardSurface,
    mascotSurface,
    secondaryText,
    divider,
    onContainer,
    track,
    progress,
  );
}

class MascotPalettes {
  const MascotPalettes._(this._colors);

  final Map<String, Map<String, MascotAccent>> _colors;

  static Future<MascotPalettes?> load() async {
    try {
      final palette = jsonDecode(
        await rootBundle.loadString('assets/mascot_accents.json'),
      ) as Map<String, dynamic>;
      return MascotPalettes._({
        for (final MapEntry(key: state, value: colors) in palette.entries)
          state: {
            for (final variant in ['light', 'dark'])
              variant: MascotAccent.fromJson(colors[variant] as Map<String, dynamic>),
          },
      });
    } on Exception {
      return null;
    }
  }

  MascotAccent? forState(String? state, Brightness brightness) =>
      (_colors[state] ?? _colors['healthy'])?[brightness.name];
}
