import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// 「我的」页 AI 配置区的定位请求：从别处跳过来时只触发一次（SPEC M4 2.1）。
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

/// 跳「我的 · AI 配置」并定位配置区：演示标注条、错误卡的「去配置」都走这里。
/// 只做跳转，不代替使用者填配置。
void openAiConfig(BuildContext context, WidgetRef ref) {
  ref.read(aiConfigFocusProvider.notifier).request();
  context.go('/profile');
}
