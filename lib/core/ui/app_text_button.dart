import 'package:material_ui/material_ui.dart';

import 'design_tokens.dart';

/// DESIGN.md 6.1 文字按钮：无底无框、文字 15/500 primary-deep。
class AppTextButton extends StatelessWidget {
  const AppTextButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.fontSize = 15,
  });

  final String label;
  final VoidCallback onPressed;

  /// 顶部导航右侧的小号文字按钮用 13（P-11「重新生成」）。
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(
            label,
            style: AppTextStyles.bodyMedium.copyWith(
              fontSize: fontSize,
              color: AppColors.primaryDeep,
            ),
          ),
        ),
      ),
    );
  }
}
