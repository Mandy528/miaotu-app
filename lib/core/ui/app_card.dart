import 'package:flutter/widgets.dart';

import 'app_selection_frame.dart';
import 'design_tokens.dart';

/// DESIGN.md 6.4 卡片：白底、圆角 16、内边距 16、轻阴影、无边框。
/// DESIGN.md 6.20 长按选中：1.5 px 渐变描边 + `surface-tint` 底 + 抬高阴影，150 ms 过渡。
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.card),
    this.selected = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  /// 长按进入选中态：描边、底色与阴影切换，布局尺寸不变。
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return AppSelectionFrame(
      selected: selected,
      radius: AppRadius.card,
      padding: padding,
      child: child,
    );
  }
}
