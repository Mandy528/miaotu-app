import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/ai_client.dart';
import 'app_dependencies.dart';

/// 只能由 [MiaotuApp] 在根部注入；不做第二套服务构造路径。
final Provider<AppDependencies> appDependenciesProvider =
    Provider<AppDependencies>((Ref ref) {
      throw UnimplementedError('AppDependencies 必须由应用根组件注入');
    });

final Provider<AiClient> aiClientProvider = Provider<AiClient>((Ref ref) {
  return ref.watch(appDependenciesProvider).aiClient;
});
