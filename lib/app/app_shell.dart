import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/ui/app_bottom_nav.dart';
import '../core/ui/app_toast.dart';
import '../core/ui/design_tokens.dart';

/// 底部导航外壳：页面切换淡入 + 4px 上移、200 ms easeOut；
/// Toast 固定显示在底部 Tab 上方 16。
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell>
    with SingleTickerProviderStateMixin {
  late final AnimationController _transition = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
    value: 1,
  );

  @override
  void didUpdateWidget(covariant AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    final bool branchChanged =
        oldWidget.navigationShell.currentIndex !=
        widget.navigationShell.currentIndex;
    if (!branchChanged) {
      return;
    }
    if (MediaQuery.disableAnimationsOf(context)) {
      _transition.value = 1;
    } else {
      _transition.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _transition.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final double safeBottom = MediaQuery.paddingOf(context).bottom;

    return Stack(
      children: <Widget>[
        Scaffold(
          backgroundColor: AppColors.bg,
          body: AnimatedBuilder(
            animation: _transition,
            builder: (BuildContext context, Widget? child) {
              final double progress = Curves.easeOut.transform(
                _transition.value,
              );
              return Opacity(
                opacity: progress,
                child: Transform.translate(
                  offset: Offset(0, 4 * (1 - progress)),
                  child: child,
                ),
              );
            },
            child: widget.navigationShell,
          ),
          bottomNavigationBar: AppBottomNav(
            currentIndex: widget.navigationShell.currentIndex,
            onTap: (int index) {
              widget.navigationShell.goBranch(
                index,
                initialLocation: index == widget.navigationShell.currentIndex,
              );
            },
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 56 + safeBottom + AppSpacing.page,
          child: const AppToastHost(),
        ),
      ],
    );
  }
}
