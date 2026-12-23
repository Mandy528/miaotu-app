import 'package:flutter/widgets.dart';

import 'design_tokens.dart';

/// DESIGN.md 6.4 卡片：白底、圆角 16、内边距 16、轻阴影、无边框。
/// DESIGN.md 6.20 长按选中：2 px primary-deep 描边 + 抬高阴影。
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.card),
    this.selected = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  /// 长按进入选中态：描边与阴影切换，布局尺寸不变。
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: AppColors.bg,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: selected
            ? Border.all(color: AppColors.primaryDeep, width: 2)
            : null,
        boxShadow: selected ? AppShadows.selected : AppShadows.card,
      ),
      child: child,
    );
  }
}
