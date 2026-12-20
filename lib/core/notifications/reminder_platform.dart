import 'dart:async';

import 'package:flutter/services.dart';

/// 提醒相关平台能力的唯一接缝（SPEC M5 5.1）：通知调度、系统通知权限、
/// 时钟与时区事件都从这里注入，测试全部走替身，不实际发通知。

/// 系统通知权限状态（SPEC M5 2.4）。
enum NotificationPermission {
  /// 已允许，通知可以送达。
  granted,

  /// 尚未允许，可以再弹系统申请框（如 Android 13 尚未授权）。
  denied,

  /// 系统层面关闭了本应用的通知，无法程序化恢复，只能引导去设置。
  blocked,
}

/// 单条本地通知的调度器：每次排期都是「先取消下一条排期再排一条单次通知」，
/// 通知 ID 固定为一条（SPEC M5 2.5、4）。
abstract interface class ReminderScheduler {
  Future<void> schedule({
    required DateTime triggerAt,
    required String title,
    required String body,
  });

  /// 只取消「下一条」排期，绝不清除已经送达并展示在通知栏的通知。
  Future<void> cancelSchedule();

  /// 清除通知栏里已送达的通知：仅关闭开关或权限被拒时使用。
  Future<void> clearNotification();

  /// 用户点击通知后触发；应用侧据此回到首页（SPEC M5 2.3）。
  Stream<void> get onOpenRequested;
}

/// 通知权限查询与申请：每次打开开关都重新问系统，不缓存「已授权」结论。
abstract interface class NotificationPermissionGateway {
  Future<NotificationPermission> check();

  Future<NotificationPermission> request();

  Future<void> openSettings();
}

/// 应用时钟：按本地时间算下一次触发点，系统改时间或切时区后重排。
abstract interface class ReminderClock {
  DateTime now();

  Stream<void> get onTimeChanged;
}

/// 生产实现：走应用自己的平台通道（android/app MainActivity），
/// 不引入第三方通知插件。
class PlatformReminderPlatform
    implements ReminderScheduler, NotificationPermissionGateway, ReminderClock {
  PlatformReminderPlatform() {
    _methods.setMethodCallHandler(_handleMethod);
    _bindTimeEvents();
    unawaited(_consumePendingOpen());
  }

  static const MethodChannel _methods = MethodChannel('miaotu/reminder');
  static const EventChannel _timeEvents = EventChannel('miaotu/reminder_events');

  final StreamController<void> _openRequested =
      StreamController<void>.broadcast();
  final StreamController<void> _timeChanged =
      StreamController<void>.broadcast();

  @override
  Stream<void> get onOpenRequested => _openRequested.stream;

  @override
  Stream<void> get onTimeChanged => _timeChanged.stream;

  @override
  DateTime now() => DateTime.now();

  @override
  Future<void> schedule({
    required DateTime triggerAt,
    required String title,
    required String body,
  }) async {
    await _invoke<void>('schedule', <String, Object?>{
      'triggerAt': triggerAt.millisecondsSinceEpoch,
      'title': title,
      'body': body,
    });
  }

  @override
  Future<void> cancelSchedule() => _invoke<void>('cancelSchedule');

  @override
  Future<void> clearNotification() => _invoke<void>('clearNotification');

  @override
  Future<NotificationPermission> check() async {
    final String? value = await _invoke<String>('permissionStatus');
    return _parsePermission(value);
  }

  @override
  Future<NotificationPermission> request() async {
    final String? value = await _invoke<String>('requestPermission');
    return _parsePermission(value);
  }

  @override
  Future<void> openSettings() => _invoke<void>('openSettings');

  /// 原生侧把「点通知进来」标记成一次性事件，启动时主动取一次，
  /// 避免 Flutter 侧尚未注册回调时丢掉这次点击。
  Future<void> _consumePendingOpen() async {
    final bool? opened = await _invoke<bool>('consumeOpenRequest');
    if (opened ?? false) {
      _openRequested.add(null);
    }
  }

  void _bindTimeEvents() {
    _timeEvents.receiveBroadcastStream().listen(
      (dynamic event) {
        if (event == 'timeChanged') {
          _timeChanged.add(null);
        }
      },
      onError: (Object _) {},
    );
  }

  Future<void> _handleMethod(MethodCall call) async {
    if (call.method == 'opened') {
      _openRequested.add(null);
    }
  }

  /// 平台不可用时按「无提醒能力但不崩溃」处理：调度当作成功、权限当作已允许。
  Future<T?> _invoke<T>(String method, [Object? arguments]) async {
    try {
      return await _methods.invokeMethod<T>(method, arguments);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  NotificationPermission _parsePermission(String? value) {
    switch (value) {
      case 'denied':
        return NotificationPermission.denied;
      case 'blocked':
        return NotificationPermission.blocked;
      default:
        return NotificationPermission.granted;
    }
  }
}
