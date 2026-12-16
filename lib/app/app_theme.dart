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
