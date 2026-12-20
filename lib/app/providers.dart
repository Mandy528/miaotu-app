import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/ai_client.dart';
import '../core/network/network_status.dart';
import 'app_dependencies.dart';

/// 只能由 [MiaotuApp] 在根部注入；不做第二套服务构造路径。
final Provider<AppDependencies> appDependenciesProvider =
    Provider<AppDependencies>((Ref ref) {
      throw UnimplementedError('AppDependencies 必须由应用根组件注入');
    });

final Provider<AiClient> aiClientProvider = Provider<AiClient>((Ref ref) {
  return ref.watch(appDependenciesProvider).aiClient;
});

/// 当前是否联网：只跟随系统连接事件，不做轮询（SPEC M4 4）。
class NetworkOnlineController extends Notifier<bool> {
  @override
  bool build() {
    final NetworkStatusMonitor monitor = ref
        .watch(appDependenciesProvider)
        .networkStatus;
    final StreamSubscription<bool> subscription = monitor.onChanged.listen(
      (bool online) => state = online,
    );
    ref.onDispose(subscription.cancel);
    return monitor.isOnline;
  }
}

final NotifierProvider<NetworkOnlineController, bool> networkOnlineProvider =
    NotifierProvider<NetworkOnlineController, bool>(
      NetworkOnlineController.new,
    );
