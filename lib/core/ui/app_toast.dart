import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'design_tokens.dart';

/// DESIGN.md 6.12 短通知：一次只显示一条，2 秒自动消失。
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
    _timer = Timer(const Duration(seconds: 2), () => state = null);
  }
}

final NotifierProvider<ToastController, String?> toastControllerProvider =
    NotifierProvider<ToastController, String?>(ToastController.new);

/// 由外壳放在「底部 Tab 上方 16」的位置，自身只负责居中与进出场动效。
class AppToastHost extends ConsumerWidget {
  const AppToastHost({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String? message = ref.watch(toastControllerProvider);
    final bool reduceMotion = MediaQuery.disableAnimationsOf(context);

    return IgnorePointer(
      child: Center(
        child: AnimatedSwitcher(
          duration: reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 200),
          switchInCurve: Curves.easeOut,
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
    );
  }
}
