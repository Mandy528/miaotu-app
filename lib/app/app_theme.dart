import 'package:material_ui/material_ui.dart';

import '../core/ui/design_tokens.dart';

/// 全局主题：固定浅色，单一字族，Material 仅作实现基座。
ThemeData buildAppTheme() {
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    fontFamily: AppTextStyles.fontFamily,
    scaffoldBackgroundColor: AppColors.bg,
    splashFactory: NoSplash.splashFactory,
    // 全站字距 0：Material 默认排版带字距，这里统一清零（P3-3）。
    textTheme: _zeroLetterSpacing(Typography.material2021().black),
    colorScheme: const ColorScheme.light(
      primary: AppColors.primary,
      onPrimary: AppColors.textPrimary,
      secondary: AppColors.primaryDeep,
      surface: AppColors.bg,
      onSurface: AppColors.textPrimary,
      error: AppColors.error,
    ),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: AppColors.primaryDeep,
      selectionColor: AppColors.primarySoft,
      selectionHandleColor: AppColors.primaryDeep,
    ),
  );
}

TextTheme _zeroLetterSpacing(TextTheme base) {
  TextStyle? zero(TextStyle? style) => style?.copyWith(letterSpacing: 0);
  return base.copyWith(
    displayLarge: zero(base.displayLarge),
    displayMedium: zero(base.displayMedium),
    displaySmall: zero(base.displaySmall),
    headlineLarge: zero(base.headlineLarge),
    headlineMedium: zero(base.headlineMedium),
    headlineSmall: zero(base.headlineSmall),
    titleLarge: zero(base.titleLarge),
    titleMedium: zero(base.titleMedium),
    titleSmall: zero(base.titleSmall),
    bodyLarge: zero(base.bodyLarge),
    bodyMedium: zero(base.bodyMedium),
    bodySmall: zero(base.bodySmall),
    labelLarge: zero(base.labelLarge),
    labelMedium: zero(base.labelMedium),
    labelSmall: zero(base.labelSmall),
  );
}
