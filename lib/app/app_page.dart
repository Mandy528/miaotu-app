import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../core/ui/app_motion.dart';

/// 二级页统一转场：240 ms 右移 28 px + 淡入，返回 200 ms 反向（DESIGN.md 6.21）。
/// 开启「减少动态」时由 [AppPageTransition] 降为 120 ms 淡入。
CustomTransitionPage<void> appPage(Widget child) {
  return CustomTransitionPage<void>(
    child: child,
    transitionDuration: AppMotion.pageEnter,
    reverseTransitionDuration: AppMotion.pageExit,
    transitionsBuilder:
        (
          BuildContext context,
          Animation<double> animation,
          Animation<double> secondaryAnimation,
          Widget child,
        ) => AppPageTransition(animation: animation, child: child),
  );
}

