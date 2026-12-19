import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';

/// 网络状态接缝（SPEC M4 4）：只由系统连接事件驱动，不做轮询猜测。
abstract interface class NetworkStatusMonitor {
  bool get isOnline;

  Stream<bool> get onChanged;

  Future<void> start();

  Future<void> dispose();
}

/// 生产实现：启动时读一次系统连接状态，之后只跟随系统连接事件。
class ConnectivityNetworkStatusMonitor implements NetworkStatusMonitor {
  ConnectivityNetworkStatusMonitor([Connectivity? connectivity])
    : _connectivity = connectivity ?? Connectivity();

  final Connectivity _connectivity;
  final StreamController<bool> _changes = StreamController<bool>.broadcast();
  StreamSubscription<List<ConnectivityResult>>? _subscription;
  bool _online = true;

  @override
  bool get isOnline => _online;

  @override
  Stream<bool> get onChanged => _changes.stream;

  @override
  Future<void> start() async {
    if (_subscription != null) {
      return;
    }
    _online = _resolve(await _connectivity.checkConnectivity());
    _subscription = _connectivity.onConnectivityChanged.listen(_apply);
  }

  void _apply(List<ConnectivityResult> results) {
    final bool online = _resolve(results);
    if (online == _online) {
      return;
    }
    _online = online;
    _changes.add(online);
  }

  /// 系统只报告连接方式：没有 none 即视为已连接。
  static bool _resolve(List<ConnectivityResult> results) {
    return results.any(
      (ConnectivityResult result) => result != ConnectivityResult.none,
    );
  }

  @override
  Future<void> dispose() async {
    await _subscription?.cancel();
    _subscription = null;
    await _changes.close();
  }
}
