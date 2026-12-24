import 'package:material_ui/material_ui.dart';

import 'app_motion.dart';
import 'design_tokens.dart';

/// DESIGN.md 6.20 长按选中态：加宽 1.5 px、135° 渐变描边（`#A8C0DC` → `#E7EFF8`）、
/// 底色改铺 `surface-tint`、阴影 `0 6px 16px rgba(31,35,40,0.10)`，
/// 进入与回落在 150 ms 内完成；开启「减少动态」时降为 120 ms 淡入。
/// 笔记卡、错题行、计划任务行共用这一套，页面不再各自写描边与阴影。
class AppSelectionFrame extends StatelessWidget {
  const AppSelectionFrame({
    super.key,
    required this.selected,
    required this.radius,
    required this.child,
    this.baseColor = AppColors.bg,
    this.baseShadow = AppShadows.card,
    this.padding = EdgeInsets.zero,
  });

  final bool selected;
  final double radius;
  final Widget child;

  /// 未选中时的底色与阴影；列表内行用透明底与 [AppShadows.none]。
  final Color baseColor;
  final List<BoxShadow> baseShadow;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: selected ? 1 : 0),
      duration: AppMotion.oneShot(context, AppMotion.selection),
      curve: AppMotion.enterCurve,
      builder: (BuildContext context, double progress, Widget? child) {
        return CustomPaint(
          foregroundPainter: progress <= 0.01
              ? null
              : AppSelectionBorderPainter(opacity: progress, radius: radius),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Color.lerp(baseColor, AppColors.surfaceTint, progress),
              borderRadius: BorderRadius.circular(radius),
              boxShadow: BoxShadow.lerpList(
                baseShadow,
                AppShadows.selected,
                progress,
              ),
            ),
            child: child,
          ),
        );
      },
      child: Padding(padding: padding, child: child),
    );
  }
}

/// 1.5 px 渐变描边（135°）：随选中进度渐显，不改变布局尺寸。
class AppSelectionBorderPainter extends CustomPainter {
  const AppSelectionBorderPainter({
    required this.opacity,
    required this.radius,
  });

  final double opacity;
  final double radius;

  static const double strokeWidth = 1.5;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= strokeWidth || size.height <= strokeWidth) {
      return;
    }
    final double inset = strokeWidth / 2;
    final Rect rect = Rect.fromLTWH(
      inset,
      inset,
      size.width - strokeWidth,
      size.height - strokeWidth,
    );
    final Paint paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[
          AppColors.primary.withValues(alpha: opacity),
          AppColors.bgSelected.withValues(alpha: opacity),
        ],
      ).createShader(rect);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(radius - inset)),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant AppSelectionBorderPainter oldDelegate) {
    return oldDelegate.opacity != opacity || oldDelegate.radius != radius;
  }
}
