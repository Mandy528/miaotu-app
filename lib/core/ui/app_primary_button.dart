import 'package:material_ui/material_ui.dart';

import 'app_motion.dart';
import 'design_tokens.dart';

/// DESIGN.md 6.1 主按钮：高 48、圆角 12、primary 底、深色文字 15/500。
/// 按下缩至 0.96（150 ms）；系统开启「减少动态效果」时不做缩放。
/// 禁用时底 primary-soft、文字 text-tertiary 且不可点（DESIGN.md 6.1）。
class AppPrimaryButton extends StatefulWidget {
  const AppPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.expand = false,
    this.enabled = true,
    this.background,
    this.foreground,
  });

  final String label;
  final VoidCallback onPressed;
  final bool expand;

  /// 条件不满足时置灰（例如未选计划周期不可生成）。
  final bool enabled;

  /// 不可逆操作（删除确认）用 error 底区分；默认主色。
  final Color? background;

  /// 默认深色文字；压深色底时由调用方指定浅色文字。
  final Color? foreground;

  @override
  State<AppPrimaryButton> createState() => _AppPrimaryButtonState();
}

class _AppPrimaryButtonState extends State<AppPrimaryButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final bool reduceMotion = AppMotion.reduce(context);
    final bool enabled = widget.enabled;
    final Widget button = Material(
      color: enabled
          ? widget.background ?? AppColors.primary
          : AppColors.primarySoft,
      borderRadius: BorderRadius.circular(AppRadius.control),
      child: InkWell(
        onTap: enabled ? widget.onPressed : null,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapCancel: () => setState(() => _pressed = false),
        onTapUp: (_) => setState(() => _pressed = false),
        borderRadius: BorderRadius.circular(AppRadius.control),
        splashFactory: NoSplash.splashFactory,
        highlightColor: Colors.transparent,
        child: Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          alignment: Alignment.center,
          child: Text(
            widget.label,
            style: AppTextStyles.bodyMedium.copyWith(
              color: enabled
                  ? widget.foreground ?? AppColors.textPrimary
                  : AppColors.textTertiary,
            ),
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );

    return AnimatedScale(
      scale: _pressed && !reduceMotion ? AppMotion.pressScale : 1,
      duration: AppMotion.oneShot(context, AppMotion.press),
      child: widget.expand
          ? SizedBox(width: double.infinity, child: button)
          : button,
    );
  }
}
