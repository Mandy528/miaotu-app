import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/ui/app_bottom_nav.dart';
import '../core/ui/app_motion.dart';
import '../core/ui/app_toast.dart';
import '../core/ui/design_tokens.dart';
import '../features/plan/application/plan_controller.dart';
import '../features/qa/application/qa_controller.dart';
import '../features/reminder/application/reminder_controller.dart';
import '../features/submission/application/submission_queue_controller.dart';

/// 底部导航外壳：页面切换淡入 + 4px 上移、200 ms easeOut。
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  /// 底部 Tab 顺序固定：首页、答疑、错题库、计划、我的。
  static const int _qaBranchIndex = 1;

  late final AnimationController _transition = AnimationController(
    vsync: this,
    duration: AppMotion.pageExit,
    value: 1,
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // 启动即恢复重启前的待提交队列，已联网时继续重试（SPEC M4 2.2）。
    ref.read(submissionQueueControllerProvider);
    // 启动即按最新今日任务排下一条提醒（SPEC M5 2.5）。
    ref.read(reminderControllerProvider);
    _syncToastInset();
  }

  /// Toast 位置跟随当前页面：答疑页有底部输入栏，需上移一个输入栏高度。
  /// 只在帧结束后改状态，避免在构建生命周期里修改 Provider。
  void _syncToastInset() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final double inset = widget.navigationShell.currentIndex == _qaBranchIndex
          ? AppInputBar.height
          : 0;
      ref.read(toastBottomInsetProvider.notifier).update(inset);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // 跨零点回到前台时重算「今天」，首页与计划进度随之更新。
      ref.read(planControllerProvider.notifier).syncToday();
      // 回到前台：重查系统通知开关并按最新状态重排提醒（SPEC M5 2.5）。
      ref.read(reminderControllerProvider.notifier).onAppResumed();
    }
  }

  @override
  void didUpdateWidget(covariant AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    final bool branchChanged =
        oldWidget.navigationShell.currentIndex !=
        widget.navigationShell.currentIndex;
    if (!branchChanged) {
      return;
    }
    if (oldWidget.navigationShell.currentIndex == _qaBranchIndex) {
      _resetDirectionOnLeave();
    }
    if (AppMotion.reduce(context)) {
      _transition.value = 1;
    } else {
      _transition.forward(from: 0);
    }
    _syncToastInset();
  }

  /// 离开答疑页即结束方向对话：方向会话不保留，回来是普通答疑空态（SPEC M9 2.1）。
  /// 放到帧结束后执行，避免在构建期改 Provider 状态。
  void _resetDirectionOnLeave() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      ref.read(qaControllerProvider.notifier).exitDirection();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _transition.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // DESIGN.md 6.17：键盘弹起时隐藏底部 Tab，会话区随之上移。
    final bool keyboardVisible = MediaQuery.viewInsetsOf(context).bottom > 0;

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: AnimatedBuilder(
        animation: _transition,
        builder: (BuildContext context, Widget? child) {
          final double progress = AppMotion.enterCurve.transform(_transition.value);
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
      bottomNavigationBar: keyboardVisible
          ? null
          : AppBottomNav(
              currentIndex: widget.navigationShell.currentIndex,
              onTap: (int index) {
                ref.read(planControllerProvider.notifier).syncToday();
                widget.navigationShell.goBranch(
                  index,
                  initialLocation: index == widget.navigationShell.currentIndex,
                );
              },
            ),
    );
  }
}
