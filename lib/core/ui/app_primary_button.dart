import 'package:material_ui/material_ui.dart';

import 'design_tokens.dart';

/// DESIGN.md 6.1 主按钮：高 48、圆角 12、primary 底、深色文字 15/500。
/// 按下缩放 0.98（100 ms）；系统开启「减少动态效果」时不做缩放。
class AppPrimaryButton extends StatefulWidget {
  const AppPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.expand = false,
    this.background,
    this.foreground,
  });

  final String label;
  final VoidCallback onPressed;
  final bool expand;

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
    final bool reduceMotion = MediaQuery.disableAnimationsOf(context);
    final Widget button = Material(
      color: widget.background ?? AppColors.primary,
      borderRadius: BorderRadius.circular(AppRadius.control),
      child: InkWell(
        onTap: widget.onPressed,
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
              color: widget.foreground ?? AppColors.textPrimary,
            ),
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );

    return AnimatedScale(
      scale: _pressed && !reduceMotion ? 0.98 : 1,
      duration: const Duration(milliseconds: 100),
      child: widget.expand
          ? SizedBox(width: double.infinity, child: button)
          : button,
    );
  }
}
