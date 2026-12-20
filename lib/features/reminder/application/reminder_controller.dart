import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_dependencies.dart';
import '../../../app/providers.dart';
import '../../../core/notifications/reminder_platform.dart';
import '../../../core/storage/reminder_store.dart';
import '../../plan/application/plan_controller.dart';
import '../../plan/domain/plan_models.dart';
import '../domain/reminder_rules.dart';

/// 打开开关的结果：页面据此决定是否弹权限引导（SPEC M5 2.4）。
enum ReminderToggleOutcome {
  /// 已打开并排期。
  enabled,

  /// 用户主动关闭。
  disabled,

  /// 权限被拒（可再次申请）：开关回关 + 引导弹层。
  denied,

  /// 系统通知被全局关闭：开关回关，只用次要说明提示，不弹层。
  systemDisabled,
}

@immutable
class ReminderState {
  const ReminderState({
    required this.enabled,
    required this.minutes,
    this.systemNotificationsOff = false,
    this.scheduledAt,
    this.scheduledBody,
  });

  final bool enabled;

  /// 一天内的分钟数，0–1439。
  final int minutes;

  /// 系统层面关闭了通知（只显示 13 号次要说明）。
  final bool systemNotificationsOff;

  /// 最近一次成功排期的触发时刻与正文；null 表示当前没有排期。
  final DateTime? scheduledAt;
  final String? scheduledBody;

  ReminderState copyWith({
    bool? enabled,
    int? minutes,
    bool? systemNotificationsOff,
    DateTime? scheduledAt,
    String? scheduledBody,
    bool clearScheduled = false,
  }) {
    return ReminderState(
      enabled: enabled ?? this.enabled,
      minutes: minutes ?? this.minutes,
      systemNotificationsOff:
          systemNotificationsOff ?? this.systemNotificationsOff,
      scheduledAt: clearScheduled ? null : (scheduledAt ?? this.scheduledAt),
      scheduledBody: clearScheduled
          ? null
          : (scheduledBody ?? this.scheduledBody),
    );
  }
}

/// 提醒的唯一状态与调度者：开关、时间、权限、六类重排时机都在这里收口。
/// 排期只排「下一条」单次通知，先取消再排，始终只有一条（SPEC M5 2.5）。
class ReminderController extends Notifier<ReminderState> {
  late ReminderScheduler _scheduler;
  late NotificationPermissionGateway _permission;
  late ReminderClock _clock;
  late ReminderSettingsStore _store;
  bool _disposed = false;

  /// 系统权限框每个应用会话只发起一次：被拒后不再反复索权，
  /// 只由用户主动打开开关带出引导层说明（产品口径 2026-12-20）。
  bool _permissionRequested = false;

  /// 串行队列：多次触发重排时按顺序「取消 → 排一条」，不交叉执行。
  Future<void> _tail = Future<void>.value();

  @override
  ReminderState build() {
    final AppDependencies dependencies = ref.watch(appDependenciesProvider);
    _scheduler = dependencies.reminderScheduler;
    _permission = dependencies.notificationPermission;
    _clock = dependencies.clock;
    _store = dependencies.reminderStore;
    _disposed = false;
    ref.onDispose(() => _disposed = true);

    // 打卡、计划生成 / 覆盖 / 删除都会改变今日任务，重排跟着数据走。
    ref.listen<String>(planControllerProvider.select(_planSignature), (
      String? previous,
      String next,
    ) {
      unawaited(_enqueue(_reschedule));
    });
    final StreamSubscription<void> clockSubscription = _clock.onTimeChanged
        .listen((_) => unawaited(_enqueue(_reschedule)));
    ref.onDispose(clockSubscription.cancel);

    final ReminderSettings initial = dependencies.initialReminder;
    unawaited(_enqueue(_refreshPermission));
    // 启动即排：计划还在加载时先跳过，加载完成后的签名变化会再触发一次。
    unawaited(_enqueue(_reschedule));

    return ReminderState(
      enabled: initial.enabled,
      minutes: initial.minutes,
    );
  }

  /// 今日任务签名：只关心会影响文案的东西（日期、任务集合与打卡状态）。
  String _planSignature(PlanState plan) {
    final StringBuffer buffer = StringBuffer()
      ..write(plan.loading)
      ..write('|')
      ..write(plan.today);
    for (final PlanTaskEntry task in plan.todayTasks) {
      buffer
        ..write('|')
        ..write(task.id)
        ..write(':')
        ..write(task.status.dbValue);
    }
    return buffer.toString();
  }

  Future<void> _enqueue(Future<void> Function() action) {
    final Future<void> next = _tail.then((_) => action()).catchError((
      Object _,
    ) {
      // 单次重排失败不影响后续触发，下一次状态变化会重新排。
    });
    _tail = next;
    return next;
  }

  /// 开关：打开时重新问系统权限，被拒则回关并取消排期。
  Future<ReminderToggleOutcome> setEnabled(bool value) async {
    if (!value) {
      state = state.copyWith(enabled: false);
      await _store.writeEnabled(false);
      // 关闭提醒：取消排期并清掉已送达的通知，彻底安静。
      await _scheduler.cancelSchedule();
      await _scheduler.clearNotification();
      await _enqueue(_reschedule);
      return ReminderToggleOutcome.disabled;
    }

    NotificationPermission permission = await _permission.check();
    if (permission == NotificationPermission.denied && !_permissionRequested) {
      _permissionRequested = true;
      permission = await _permission.request();
    }
    if (_disposed) {
      return ReminderToggleOutcome.denied;
    }
    if (permission == NotificationPermission.granted) {
      state = state.copyWith(enabled: true, systemNotificationsOff: false);
      await _store.writeEnabled(true);
      await _enqueue(_reschedule);
      return ReminderToggleOutcome.enabled;
    }

    final bool systemDisabled = permission == NotificationPermission.blocked;
    state = state.copyWith(
      enabled: false,
      systemNotificationsOff: systemDisabled,
    );
    await _store.writeEnabled(false);
    // 权限被拒后不得残留排期，也不留已送达的通知（SPEC M5 2.5）。
    await _scheduler.cancelSchedule();
    await _scheduler.clearNotification();
    return systemDisabled
        ? ReminderToggleOutcome.systemDisabled
        : ReminderToggleOutcome.denied;
  }

  /// 时间：确认后立即生效，旧排期先取消再按新时间排。
  Future<void> setMinutes(int minutes) async {
    if (minutes == state.minutes) {
      return;
    }
    state = state.copyWith(minutes: minutes);
    await _store.writeMinutes(minutes);
    await _enqueue(_reschedule);
  }

  Future<void> openSystemSettings() => _permission.openSettings();

  /// 回到前台：重查系统通知开关（可能刚在系统设置里改过）并按最新状态重排。
  Future<void> onAppResumed() async {
    await _enqueue(_refreshPermission);
    await _enqueue(_reschedule);
  }

  Future<void> _refreshPermission() async {
    final NotificationPermission permission = await _permission.check();
    if (_disposed) {
      return;
    }
    final bool off = permission == NotificationPermission.blocked;
    if (state.systemNotificationsOff != off) {
      state = state.copyWith(systemNotificationsOff: off);
    }
  }

  /// 重算文案并重排下一条：关闭、全部完成都不留残余。
  Future<void> _reschedule() async {
    if (_disposed) {
      return;
    }
    final PlanState plan = ref.read(planControllerProvider);
    if (plan.loading) {
      return;
    }
    if (!state.enabled) {
      await _scheduler.cancelSchedule();
      if (!_disposed && state.scheduledAt != null) {
        state = state.copyWith(clearScheduled: true);
      }
      return;
    }

    final String? body = ReminderRules.bodyFor(plan.todayTasks);
    final DateTime triggerAt = ReminderRules.nextOccurrence(
      _clock.now(),
      state.minutes,
    );
    // 排期时算出的文案即最终文案，触发时不再回调业务逻辑（SPEC M5 4）。
    // 重排只换「下一条排期」，不动已经展示在通知栏的通知。
    await _scheduler.cancelSchedule();
    if (_disposed) {
      return;
    }
    if (body == null) {
      state = state.copyWith(clearScheduled: true);
      return;
    }
    await _scheduler.schedule(
      triggerAt: triggerAt,
      title: ReminderRules.title,
      body: body,
    );
    if (_disposed) {
      return;
    }
    state = state.copyWith(scheduledAt: triggerAt, scheduledBody: body);
  }
}

final NotifierProvider<ReminderController, ReminderState>
reminderControllerProvider =
    NotifierProvider<ReminderController, ReminderState>(ReminderController.new);

/// 点击通知回首页的事件源：应用根监听它并切到首页（SPEC M5 2.3）。
final Provider<Stream<void>> reminderOpenStreamProvider = Provider<Stream<void>>(
  (Ref ref) => ref.watch(appDependenciesProvider).reminderScheduler.onOpenRequested,
);
