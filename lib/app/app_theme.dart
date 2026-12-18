import 'package:material_ui/material_ui.dart';

import '../core/ui/design_tokens.dart';

/// 全局主题：固定浅色，单一字族，Material 仅作实现基座。
ThemeData buildAppTheme() {
  // 显式传入 textTheme 会跳过 ThemeData(fontFamily) 的字体应用，
  // 因此先把字族应用到排版，再清零字距（P1-1 / P3-3）。
  final TextTheme textTheme = _zeroLetterSpacing(
    Typography.material2021().black.apply(fontFamily: AppTextStyles.fontFamily),
  );

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    fontFamily: AppTextStyles.fontFamily,
    scaffoldBackgroundColor: AppColors.bg,
    splashFactory: NoSplash.splashFactory,
    textTheme: textTheme,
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
