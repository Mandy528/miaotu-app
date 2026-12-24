import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'design_tokens.dart';
import 'app_bottom_nav.dart';
import 'app_motion.dart';

/// DESIGN.md 6.12 短通知：一次只显示一条；时长按 6.21 基线（入 200 ms、停留 1.6 s、出 200 ms）。
class ToastController extends Notifier<String?> {
  Timer? _timer;

  @override
  String? build() {
    ref.onDispose(() => _timer?.cancel());
    return null;
  }

  void show(String message) {
    _timer?.cancel();
    state = message;
    _timer = Timer(AppMotion.toastStay, () => state = null);
  }
}

final NotifierProvider<ToastController, String?> toastControllerProvider =
    NotifierProvider<ToastController, String?>(ToastController.new);

/// DESIGN.md 6.12：带底部输入栏的页面（P-02），Toast 位于输入栏上方 16，
/// 即底部 Tab 上方 80；其余页面位于 Tab 上方 16。
class ToastBottomInset extends Notifier<double> {
  @override
  double build() => 0;

  void update(double value) {
    if (state != value) {
      state = value;
    }
  }
}

final NotifierProvider<ToastBottomInset, double> toastBottomInsetProvider =
    NotifierProvider<ToastBottomInset, double>(ToastBottomInset.new);

/// 由外壳放在「底部 Tab 上方 16」的位置，自身只负责居中与进出场动效。
class AppToastHost extends ConsumerWidget {
  const AppToastHost({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String? message = ref.watch(toastControllerProvider);
    final double inset = ref.watch(toastBottomInsetProvider);
    final bool reduceMotion = AppMotion.reduce(context);

    return Positioned(
      left: 0,
      right: 0,
      bottom:
          AppBottomNav.height +
          MediaQuery.paddingOf(context).bottom +
          AppSpacing.page +
          inset,
      child: IgnorePointer(
        child: Center(
          child: AnimatedSwitcher(
            duration: reduceMotion
                ? AppMotion.reducedFade
                : AppMotion.toastEnter,
            switchInCurve: AppMotion.enterCurve,
            transitionBuilder: (Widget child, Animation<double> animation) {
              return FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, 0.3),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              );
            },
            child: message == null
                ? const SizedBox.shrink()
                : Container(
                    key: ValueKey<String>(message),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.toastBackground,
                      borderRadius: BorderRadius.circular(AppRadius.control),
                    ),
                    child: Text(
                      message,
                      style: AppTextStyles.auxiliary.copyWith(
                        color: AppColors.bg,
                        fontFamily: AppTextStyles.fontFamily,
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
