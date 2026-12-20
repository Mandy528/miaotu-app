import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/submission/submission_failure.dart';
import '../../../core/ui/app_toast.dart';

/// 「我的」页 AI 配置区的定位请求：未配置引导只触发一次（SPEC M4 2.1）。
class AiConfigFocus extends Notifier<int> {
  @override
  int build() => 0;

  void request() => state = state + 1;

  void consume() {
    if (state != 0) {
      state = 0;
    }
  }
}

final NotifierProvider<AiConfigFocus, int> aiConfigFocusProvider =
    NotifierProvider<AiConfigFocus, int>(AiConfigFocus.new);

/// 未配置引导：底部提示一次 → 切到「我的」并定位 AI 配置区。
/// 只做提示与跳转，不代替使用者填配置。
void guideToAiConfig(BuildContext context, WidgetRef ref) {
  ref.read(toastControllerProvider.notifier).show(SubmissionCopy.notConfigured);
  ref.read(aiConfigFocusProvider.notifier).request();
  context.go('/profile');
}
