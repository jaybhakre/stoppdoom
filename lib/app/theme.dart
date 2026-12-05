import 'package:flutter/material.dart';

import 'mascot_accent.dart';

abstract final class AppTheme {
  static const unit = 4.0;
  static const menuRadius = BorderRadius.all(Radius.circular(2));
  static const _cardShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(unit * 7)),
  );

  static WidgetStateProperty<Color?> interactionOverlay(Color color) =>
      WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.pressed)) {
          return color.withValues(alpha: .12);
        }
        if (states.contains(WidgetState.focused)) {
          return color.withValues(alpha: .18);
        }
        if (states.contains(WidgetState.hovered)) {
          return color.withValues(alpha: .10);
        }
        return null;
      });

  static ThemeData build(Brightness brightness, {MascotAccent? accent}) {
    final dark = brightness == Brightness.dark;
    final ink = dark ? const Color(0xfff5f5f5) : const Color(0xff171717);
    final paper = dark ? const Color(0xff101010) : const Color(0xfffafafa);
    final base =
        ColorScheme.fromSeed(
          seedColor: ink,
          brightness: brightness,
          dynamicSchemeVariant: DynamicSchemeVariant.monochrome,
        ).copyWith(
          surface: paper,
          onSurface: ink,
          primary: ink,
          onPrimary: paper,
          surfaceContainer: dark
              ? const Color(0xff222222)
              : const Color(0xffeeeeee),
          onSurfaceVariant: dark
              ? const Color(0xff999999)
              : const Color(0xff555555),
        );
    final palette = accent ?? MascotAccent.neutral(base);
    final scheme = accent == null
        ? base
        : base.copyWith(
            surface: palette.background,
            surfaceDim: palette.cardSurface,
            surfaceBright: palette.background,
            surfaceContainerLowest: palette.background,
            surfaceContainerLow: Color.lerp(
              palette.background,
              palette.cardSurface,
              .55,
            ),
            surfaceContainer: palette.cardSurface,
            surfaceContainerHigh: Color.lerp(
              palette.cardSurface,
              palette.mascotSurface,
              .35,
            ),
            surfaceContainerHighest: Color.lerp(
              palette.cardSurface,
              palette.mascotSurface,
              .65,
            ),
            surfaceTint: Colors.transparent,
            onSurfaceVariant: palette.secondaryText,
            outline: palette.track,
            outlineVariant: palette.divider,
            primaryContainer: palette.container,
            onPrimaryContainer: palette.onContainer,
            secondary: palette.accent,
            onSecondary: palette.foreground,
            secondaryContainer: palette.container,
            onSecondaryContainer: palette.onContainer,
          );
    WidgetStateProperty<Color?> selectedColor(Color color) =>
        WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) &&
                  !states.contains(WidgetState.disabled)
              ? color
              : null,
        );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      extensions: [palette],
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: palette.progress,
        linearTrackColor: palette.track,
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: palette.progress,
        inactiveTrackColor: palette.track,
        thumbColor: palette.accent,
      ),
      switchTheme: SwitchThemeData(
        trackColor: selectedColor(palette.accent),
        thumbColor: selectedColor(palette.foreground),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: selectedColor(palette.accent),
        checkColor: selectedColor(palette.foreground),
      ),
      radioTheme: RadioThemeData(fillColor: selectedColor(palette.accent)),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: selectedColor(palette.accent),
          foregroundColor: selectedColor(palette.foreground),
        ),
      ),
      scaffoldBackgroundColor: scheme.surface,
      fontFamily: 'Inter',
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: ink,
        surfaceTintColor: Colors.transparent,
        titleSpacing: 20,
        toolbarHeight: 68,
        titleTextStyle: TextStyle(
          fontFamily: 'Inter',
          fontSize: 30,
          fontWeight: FontWeight.w800,
          color: ink,
        ),
      ),
      cardTheme: CardThemeData(
        color: scheme.surfaceContainer,
        elevation: 0,
        shape: _cardShape,
        clipBehavior: Clip.antiAlias,
      ),
      listTileTheme: const ListTileThemeData(shape: _cardShape),
      expansionTileTheme: const ExpansionTileThemeData(
        shape: _cardShape,
        collapsedShape: _cardShape,
        clipBehavior: Clip.antiAlias,
      ),
      dividerTheme: DividerThemeData(color: scheme.outlineVariant),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        clipBehavior: Clip.antiAlias,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surfaceContainer,
        modalBackgroundColor: scheme.surfaceContainer,
        surfaceTintColor: Colors.transparent,
      ),
    );
  }
}
