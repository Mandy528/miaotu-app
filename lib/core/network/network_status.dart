import 'dart:async';

import 'package:flutter/services.dart';

/// 网络状态接缝（SPEC M4 4）：只由系统连接事件驱动，不做轮询猜测。
abstract interface class NetworkStatusMonitor {
  bool get isOnline;

  Stream<bool> get onChanged;

  Future<void> start();

  Future<void> dispose();
}

/// 生产实现：启动时向系统读一次当前状态，之后只跟随系统连接事件。
/// 没有引入第三方插件，走应用自己的平台通道（android/app MainActivity）。
class PlatformChannelNetworkStatusMonitor implements NetworkStatusMonitor {
  static const MethodChannel _methods = MethodChannel('miaotu/network');
  static const EventChannel _events = EventChannel('miaotu/network_events');

  final StreamController<bool> _changes = StreamController<bool>.broadcast();
  StreamSubscription<dynamic>? _subscription;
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
    try {
      _online = await _methods.invokeMethod<bool>('current') ?? true;
    } on PlatformException {
      _online = true;
    } on MissingPluginException {
      _online = true;
    }
    _subscription = _events.receiveBroadcastStream().listen(
      (dynamic event) {
        if (event is bool && event != _online) {
          _online = event;
          _changes.add(event);
        }
      },
      onError: (Object _) {},
    );
  }

  @override
  Future<void> dispose() async {
    await _subscription?.cancel();
    _subscription = null;
    await _changes.close();
  }
}
