import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_colors.dart';

abstract final class AppTheme {
  static const bodyFont = 'DMSans';
  static const displayFont = 'Fraunces';

  static ThemeData light() => _build(
        const ColorScheme(
          brightness: Brightness.light,
          primary: AppColors.forest,
          onPrimary: Colors.white,
          primaryContainer: AppColors.sage,
          onPrimaryContainer: AppColors.ink,
          secondary: AppColors.rose,
          onSecondary: Colors.white,
          secondaryContainer: AppColors.blush,
          onSecondaryContainer: AppColors.ink,
          tertiary: AppColors.sageDeep,
          onTertiary: AppColors.ink,
          error: Color(0xFFB3261E),
          onError: Colors.white,
          surface: AppColors.cream,
          onSurface: AppColors.ink,
          onSurfaceVariant: AppColors.inkMuted,
          surfaceContainerLowest: AppColors.paper,
          surfaceContainerLow: Color(0xFFFCF6EE),
          surfaceContainer: Color(0xFFF8F1E8),
          surfaceContainerHigh: Color(0xFFF4ECE3),
          surfaceContainerHighest: Color(0xFFEFE7DD),
          outline: Color(0xFFCFCBC2),
          outlineVariant: AppColors.line,
        ),
      );

  static ThemeData dark() => _build(
        const ColorScheme(
          brightness: Brightness.dark,
          primary: AppColors.sage,
          onPrimary: AppColors.ink,
          primaryContainer: AppColors.forest,
          onPrimaryContainer: AppColors.mist,
          secondary: AppColors.blush,
          onSecondary: AppColors.ink,
          secondaryContainer: Color(0xFF5A3342),
          onSecondaryContainer: AppColors.blush,
          tertiary: AppColors.sageDeep,
          onTertiary: AppColors.ink,
          error: Color(0xFFF2B8B5),
          onError: Color(0xFF601410),
          surface: AppColors.night,
          onSurface: AppColors.mist,
          onSurfaceVariant: Color(0xFFB9BFB5),
          surfaceContainerLowest: Color(0xFF111511),
          surfaceContainerLow: AppColors.nightSurface,
          surfaceContainer: Color(0xFF222A22),
          surfaceContainerHigh: AppColors.nightCard,
          surfaceContainerHighest: Color(0xFF2E392E),
          outline: Color(0xFF59635A),
          outlineVariant: Color(0xFF353F35),
        ),
      );

  static ThemeData _build(ColorScheme scheme) {
    final dark = scheme.brightness == Brightness.dark;
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: bodyFont,
      scaffoldBackgroundColor: scheme.surface,
    );
    final t = base.textTheme;
    TextStyle? display(TextStyle? s, double size, {FontWeight w = FontWeight.w600, double spacing = -0.4, double h = 1.12}) =>
        s?.copyWith(fontFamily: displayFont, fontWeight: w, fontSize: size, letterSpacing: spacing, height: h);

    final text = t.copyWith(
      displayLarge: display(t.displayLarge, 52, w: FontWeight.w700, spacing: -1.2, h: 1.02),
      displayMedium: display(t.displayMedium, 42, w: FontWeight.w700, spacing: -1, h: 1.05),
      displaySmall: display(t.displaySmall, 34, w: FontWeight.w700, spacing: -0.8, h: 1.08),
      headlineLarge: display(t.headlineLarge, 32, spacing: -0.7),
      headlineMedium: display(t.headlineMedium, 28, spacing: -0.6),
      headlineSmall: display(t.headlineSmall, 23, spacing: -0.4, h: 1.18),
      titleLarge: display(t.titleLarge, 20, spacing: -0.2, h: 1.2),
      titleMedium: t.titleMedium?.copyWith(fontWeight: FontWeight.w600, fontSize: 16, letterSpacing: 0),
      titleSmall: t.titleSmall?.copyWith(fontWeight: FontWeight.w600, letterSpacing: 0.1),
      bodyLarge: t.bodyLarge?.copyWith(fontSize: 16, height: 1.5, letterSpacing: 0.1),
      bodyMedium: t.bodyMedium?.copyWith(fontSize: 14.5, height: 1.45, letterSpacing: 0.1),
      bodySmall: t.bodySmall?.copyWith(fontSize: 12.5, height: 1.4, letterSpacing: 0.15),
      labelLarge: t.labelLarge?.copyWith(fontWeight: FontWeight.w600, fontSize: 15, letterSpacing: 0.1),
      labelMedium: t.labelMedium?.copyWith(fontWeight: FontWeight.w500, letterSpacing: 0.2),
      labelSmall: t.labelSmall?.copyWith(fontWeight: FontWeight.w600, letterSpacing: 0.6),
    ).apply(bodyColor: scheme.onSurface, displayColor: scheme.onSurface);

    const pill = StadiumBorder();
    final cardColor = dark ? AppColors.nightCard : AppColors.paper;
    const buttonPadding = EdgeInsets.symmetric(horizontal: 22, vertical: 14);
    final buttonText = text.labelLarge;

    return base.copyWith(
      textTheme: text,
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        centerTitle: false,
        foregroundColor: scheme.onSurface,
        titleTextStyle: text.titleLarge,
        systemOverlayStyle: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      ),
      cardTheme: CardThemeData(
        color: cardColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.tile),
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: pill,
          padding: buttonPadding,
          minimumSize: const Size(64, 50),
          textStyle: buttonText,
          elevation: 0,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: pill,
          padding: buttonPadding,
          minimumSize: const Size(64, 50),
          textStyle: buttonText,
          foregroundColor: scheme.onSurface,
          side: BorderSide(color: scheme.outline),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(shape: pill, textStyle: buttonText, foregroundColor: scheme.primary),
      ),
      iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(foregroundColor: scheme.onSurface)),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          shape: pill,
          backgroundColor: cardColor,
          selectedBackgroundColor: dark ? AppColors.forest : AppColors.sage,
          selectedForegroundColor: dark ? AppColors.mist : AppColors.ink,
          side: BorderSide(color: scheme.outlineVariant),
          textStyle: text.labelLarge?.copyWith(fontSize: 14),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: const StadiumBorder(),
        side: BorderSide(color: scheme.outlineVariant),
        backgroundColor: cardColor,
        selectedColor: dark ? AppColors.forest : AppColors.sage,
        checkmarkColor: dark ? AppColors.mist : AppColors.ink,
        labelStyle: text.labelLarge?.copyWith(fontSize: 14, color: scheme.onSurface),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        showCheckmark: false,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: cardColor,
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Radii.field),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Radii.field),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Radii.field),
          borderSide: BorderSide(color: scheme.primary, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Radii.field),
          borderSide: BorderSide(color: scheme.error),
        ),
        labelStyle: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        hintStyle: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant.withValues(alpha: 0.8)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 70,
        elevation: 0,
        backgroundColor: dark ? AppColors.nightSurface : AppColors.paper,
        surfaceTintColor: Colors.transparent,
        indicatorColor: dark ? AppColors.forest : AppColors.blush,
        indicatorShape: const StadiumBorder(),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
              size: 24,
              color: s.contains(WidgetState.selected) ? (dark ? AppColors.blush : AppColors.rose) : scheme.onSurfaceVariant,
            )),
        labelTextStyle: WidgetStateProperty.resolveWith((s) => text.labelSmall?.copyWith(
              fontSize: 11.5,
              letterSpacing: 0.2,
              color: s.contains(WidgetState.selected) ? scheme.onSurface : scheme.onSurfaceVariant,
              fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
            )),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: dark ? AppColors.nightSurface : AppColors.cream,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: scheme.outline,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.card))),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: dark ? AppColors.nightSurface : AppColors.cream,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.card)),
        titleTextStyle: text.headlineSmall,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: dark ? AppColors.mist : AppColors.ink,
        contentTextStyle: text.bodyMedium?.copyWith(color: dark ? AppColors.ink : AppColors.cream),
        actionTextColor: dark ? AppColors.rose : AppColors.blush,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      ),
      listTileTheme: ListTileThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.tile)),
        iconColor: scheme.onSurfaceVariant,
        titleTextStyle: text.titleMedium,
        subtitleTextStyle: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
      ),
      dividerTheme: DividerThemeData(color: scheme.outlineVariant, thickness: 1, space: 1),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: dark ? AppColors.nightCard : AppColors.sageMist,
        circularTrackColor: Colors.transparent,
      ),
      switchTheme: SwitchThemeData(
        trackColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? scheme.primary : scheme.surfaceContainerHighest),
        thumbColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? Colors.white : scheme.outline),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        side: BorderSide(color: scheme.outline, width: 1.5),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(10)),
        textStyle: text.bodySmall?.copyWith(color: AppColors.cream),
      ),
      badgeTheme: const BadgeThemeData(backgroundColor: AppColors.rose, textColor: Colors.white),
    );
  }
}
