import 'package:material_ui/material_ui.dart';

import 'design_tokens.dart';

/// DESIGN.md 6.1 文字按钮：无底无框、文字 15/500 primary-deep。
class AppTextButton extends StatelessWidget {
  const AppTextButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.fontSize = 15,
    this.enabled = true,
  });

  final String label;
  final VoidCallback onPressed;

  /// 顶部导航右侧的小号文字按钮用 13（P-11「重新生成」）。
  final double fontSize;

  /// 置灰不可点（P-05「开始复习」在无未掌握题时）。
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: enabled,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? onPressed : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(
            label,
            style: AppTextStyles.bodyMedium.copyWith(
              fontSize: fontSize,
              color: enabled ? AppColors.primaryDeep : AppColors.textTertiary,
            ),
          ),
        ),
      ),
    );
  }
}
