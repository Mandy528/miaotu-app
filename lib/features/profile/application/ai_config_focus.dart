import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// 打开 P-16「AI 配置」：演示标注条、错误卡的「去配置」都走这里（DESIGN 6.22）。
/// 只做跳转，不代替使用者填配置。
void openAiConfig(BuildContext context, WidgetRef ref) {
  context.push('/profile/ai-config');
}
