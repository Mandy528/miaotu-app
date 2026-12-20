import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miaotu/app/app_dependencies.dart';
import 'package:miaotu/core/notifications/reminder_platform.dart';
import 'package:miaotu/core/ui/app_switch.dart';
import 'package:miaotu/core/utils/date_format.dart';
import 'package:miaotu/features/reminder/application/reminder_controller.dart';
import 'package:miaotu/features/reminder/domain/reminder_rules.dart';
import 'package:sqflite/sqflite.dart';

import 'support/fakes.dart';
import 'support/test_app.dart';
import 'support/ui_actions.dart';

/// M5 每日提醒（SPEC M5 5.2）：只从应用根进入，注入调度器 / 权限 / 存储 / 时钟，
/// 断言调度指令，不实际发通知。

Finder get reminderSwitch =>
    find.byKey(const ValueKey<String>('reminder-switch'));
Finder get reminderTimeRow =>
    find.byKey(const ValueKey<String>('reminder-time-row'));

DateTime get todayStart {
  final DateTime now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
}

FakeReminderClock buildClock({int hour = 9, int minute = 0}) {
  return FakeReminderClock(
    current: todayStart.add(Duration(hours: hour, minutes: minute)),
  );
}

/// 直接写入一份计划与今日任务：状态取 `done` / `partial` / `pending`，null 表示未打卡。
Future<void> seedTodayTasks(
  AppDependencies dependencies,
  List<String?> statuses,
) async {
  final Database database = await dependencies.database.open();
  final String today = AppDate.today();
  final int planId = await database.insert('plans', <String, Object?>{
    'exam_content': '期末考试',
    'ddl': today,
    'raw_plan_json': '{}',
    'created_at': DateTime.now().millisecondsSinceEpoch,
  });
  for (int index = 0; index < statuses.length; index++) {
    final int taskId = await database.insert(
      'plan_tasks',
      <String, Object?>{
        'plan_id': planId,
        'date': today,
        'phase': '第一阶段',
        'title': '任务${index + 1}',
        'sort_order': index,
      },
    );
    final String? status = statuses[index];
    if (status == null) {
      continue;
    }
    await database.insert('checkin_records', <String, Object?>{
      'task_id': taskId,
      'date': today,
      'status': status,
      'updated_at': DateTime.now().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }
}

/// 让数据库读取、串行排期与弹层动效都跑完。
Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  for (int step = 0; step < 12; step++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
  await tester.pumpAndSettle();
}

Future<void> openProfile(WidgetTester tester) async {
  await tapTab(tester, '我的');
  await tester.pumpAndSettle();
  await tester.ensureVisible(reminderTimeRow);
  await tester.pumpAndSettle();
}

ReminderController controllerOf(WidgetTester tester) {
  return ProviderScope.containerOf(
    tester.element(find.byType(MaterialApp)),
  ).read(reminderControllerProvider.notifier);
}

/// 在时间弹层里把某一列滚到目标行并选中（行高 48）。
Future<void> pickWheelValue(
  WidgetTester tester, {
  required String prefix,
  required int from,
  required int to,
}) async {
  if (from == to) {
    return;
  }
  final Finder wheel = find.byKey(ValueKey<String>('time-picker-$prefix-wheel'));
  final Finder row = find.byKey(ValueKey<String>('time-picker-$prefix-$to'));
  await tester.scrollUntilVisible(
    row,
    to > from ? 48 : -48,
    scrollable: find.descendant(of: wheel, matching: find.byType(Scrollable)),
  );
  await tester.pumpAndSettle();
  await tester.tap(row);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('默认值：开关关、20:00，启动与进入「我的」都不申请权限', (
    WidgetTester tester,
  ) async {
    final FakeReminderScheduler scheduler = FakeReminderScheduler();
    final FakeReminderSettingsStore store = FakeReminderSettingsStore();
    final FakeNotificationPermissionGateway permission =
        FakeNotificationPermissionGateway();
    final FakeReminderClock clock = buildClock();
    await pumpApp(
      tester,
      reminderScheduler: scheduler,
      reminderStore: store,
      notificationPermission: permission,
      clock: clock,
    );
    await settle(tester);

    await openProfile(tester);
    expect(tester.widget<AppSwitch>(reminderSwitch).value, isFalse);
    expect(find.text('20:00'), findsOneWidget);
    expect(scheduler.scheduled, isEmpty);
    expect(permission.requestCount, 0);
  });

  testWidgets('关闭开关后发出取消指令且不再排期（AC-10）', (WidgetTester tester) async {
    final FakeReminderScheduler scheduler = FakeReminderScheduler();
    final FakeReminderSettingsStore store = FakeReminderSettingsStore(
      enabled: true,
    );
    await pumpApp(tester, reminderScheduler: scheduler, reminderStore: store);
    await settle(tester);
    await openProfile(tester);

    final int scheduledBefore = scheduler.scheduled.length;
    await tester.tap(reminderSwitch);
    await settle(tester);

    expect(tester.widget<AppSwitch>(reminderSwitch).value, isFalse);
    expect(store.enabled, isFalse);
    expect(scheduler.commands.last, 'cancelSchedule');
    expect(scheduler.scheduled.length, scheduledBefore);
    // 关闭提醒才允许清掉已送达的通知。
    expect(scheduler.clearCount, 1);
  });

  testWidgets('改时间到 07:30：旧排期取消、新排期按 07:30（AC-09）', (
    WidgetTester tester,
  ) async {
    final FakeReminderScheduler scheduler = FakeReminderScheduler();
    final FakeReminderSettingsStore store = FakeReminderSettingsStore(
      enabled: true,
    );
    await pumpApp(
      tester,
      reminderScheduler: scheduler,
      reminderStore: store,
      clock: buildClock(),
    );
    await settle(tester);
    await openProfile(tester);

    final int cancelBefore = scheduler.cancelCount;
    await tester.tap(reminderTimeRow);
    await settle(tester);
    await pickWheelValue(tester, prefix: 'hour', from: 20, to: 7);
    await pickWheelValue(tester, prefix: 'minute', from: 0, to: 30);
    await tester.tap(find.byKey(const ValueKey<String>('time-picker-confirm')));
    await settle(tester);

    expect(find.text('07:30'), findsOneWidget);
    expect(store.minutes, 450);
    expect(scheduler.cancelCount, greaterThan(cancelBefore));
    final ScheduledNotice? notice = scheduler.current;
    expect(notice, isNotNull);
    expect(notice!.triggerAt.hour, 7);
    expect(notice.triggerAt.minute, 30);
  });

  testWidgets('取消弹层后时间与排期都不变（AC-09）', (WidgetTester tester) async {
    final FakeReminderScheduler scheduler = FakeReminderScheduler();
    await pumpApp(
      tester,
      reminderScheduler: scheduler,
      reminderStore: FakeReminderSettingsStore(enabled: true),
      clock: buildClock(),
    );
    await settle(tester);
    await openProfile(tester);

    final int commandsBefore = scheduler.commands.length;
    await tester.tap(reminderTimeRow);
    await settle(tester);
    // 点遮罩关闭弹层，等同取消。
    await tester.tapAt(const Offset(195, 40));
    await settle(tester);

    expect(find.text('20:00'), findsOneWidget);
    expect(scheduler.commands.length, commandsBefore);
  });

  testWidgets('文案带数量：3 条任务 1 条完成 → 还有 2 个（AC-03）', (
    WidgetTester tester,
  ) async {
    final FakeReminderScheduler scheduler = FakeReminderScheduler();
    await pumpApp(
      tester,
      reminderScheduler: scheduler,
      reminderStore: FakeReminderSettingsStore(enabled: true),
      clock: buildClock(),
      seed: (AppDependencies dependencies) =>
          seedTodayTasks(dependencies, <String?>['done', 'partial', null]),
    );
    await settle(tester);

    final ScheduledNotice? notice = scheduler.current;
    expect(notice, isNotNull);
    expect(notice!.body, '今天还有 2 个任务没完成');
  });

  testWidgets('今日无任务时用通用文案（AC-04）', (WidgetTester tester) async {
    final FakeReminderScheduler scheduler = FakeReminderScheduler();
    await pumpApp(
      tester,
      reminderScheduler: scheduler,
      reminderStore: FakeReminderSettingsStore(enabled: true),
      clock: buildClock(),
    );
    await settle(tester);

    expect(scheduler.current!.body, '今天还没有任务，去看看计划吧');
  });

  testWidgets('当天全部完成：不排期且已有排期被取消（AC-05）', (
    WidgetTester tester,
  ) async {
    final FakeReminderScheduler scheduler = FakeReminderScheduler();
    await pumpApp(
      tester,
      reminderScheduler: scheduler,
      reminderStore: FakeReminderSettingsStore(enabled: true),
      clock: buildClock(),
      seed: (AppDependencies dependencies) =>
          seedTodayTasks(dependencies, <String?>['done', 'done']),
    );
    await settle(tester);

    expect(scheduler.scheduled, isEmpty);
    expect(scheduler.commands.last, 'cancelSchedule');
    // 全部完成只是不排下一条，不动已经展示的通知。
    expect(scheduler.clearCount, 0);
  });

  testWidgets('打卡后按最新未完成数重排（AC-11）', (WidgetTester tester) async {
    final FakeReminderScheduler scheduler = FakeReminderScheduler();
    await pumpApp(
      tester,
      reminderScheduler: scheduler,
      reminderStore: FakeReminderSettingsStore(enabled: true),
      clock: buildClock(),
      seed: (AppDependencies dependencies) =>
          seedTodayTasks(dependencies, <String?>[null, null]),
    );
    await settle(tester);
    expect(scheduler.current!.body, '今天还有 2 个任务没完成');

    await tester.tap(find.text('完成').first);
    await settle(tester);

    expect(scheduler.current!.body, '今天还有 1 个任务没完成');
    // 重排只改下一条排期，不清已送达的通知。
    expect(scheduler.clearCount, 0);
  });

  testWidgets('权限被拒：开关回关、出现引导层、无排期（AC-07）', (
    WidgetTester tester,
  ) async {
    final FakeReminderScheduler scheduler = FakeReminderScheduler();
    final FakeReminderSettingsStore store = FakeReminderSettingsStore(
      enabled: false,
    );
    final FakeNotificationPermissionGateway permission =
        FakeNotificationPermissionGateway(
          status: NotificationPermission.denied,
          afterRequest: NotificationPermission.denied,
        );
    await pumpApp(
      tester,
      reminderScheduler: scheduler,
      reminderStore: store,
      notificationPermission: permission,
      clock: buildClock(),
    );
    await settle(tester);
    await openProfile(tester);
    expect(tester.widget<AppSwitch>(reminderSwitch).value, isFalse);

    await tester.tap(reminderSwitch);
    await settle(tester);

    expect(permission.requestCount, 1);
    expect(tester.widget<AppSwitch>(reminderSwitch).value, isFalse);
    expect(store.enabled, isFalse);
    expect(find.text('需要通知权限'), findsOneWidget);
    // 后台活动限制只在引导层说明一次，没有第二个弹窗。
    expect(find.textContaining('后台活动'), findsOneWidget);
    expect(scheduler.scheduled, isEmpty);
    expect(scheduler.cancelCount, greaterThanOrEqualTo(1));
    expect(scheduler.clearCount, 1);

    // 「暂不开启」只关闭引导层，不打开开关。
    await tester.tap(
      find.byKey(const ValueKey<String>('reminder-permission-dismiss')),
    );
    await settle(tester);
    expect(find.text('需要通知权限'), findsNothing);
    expect(tester.widget<AppSwitch>(reminderSwitch).value, isFalse);

    // 再次主动打开：只弹引导层说明，不重复索权、不叠第二个弹窗。
    await tester.tap(reminderSwitch);
    await settle(tester);
    expect(permission.requestCount, 1);
    expect(find.text('需要通知权限'), findsOneWidget);
    expect(find.textContaining('后台活动'), findsOneWidget);
    expect(tester.widget<AppSwitch>(reminderSwitch).value, isFalse);
  });

  testWidgets('系统通知被全局关闭：只显示次要说明，不弹层（AC-08）', (
    WidgetTester tester,
  ) async {
    final FakeNotificationPermissionGateway permission =
        FakeNotificationPermissionGateway(
          status: NotificationPermission.blocked,
        );
    await pumpApp(
      tester,
      reminderScheduler: FakeReminderScheduler(),
      notificationPermission: permission,
      clock: buildClock(),
    );
    await settle(tester);
    await openProfile(tester);

    expect(find.text('系统通知已关闭'), findsOneWidget);
    expect(find.text('需要通知权限'), findsNothing);

    // 系统已关闭不是「被拒」：不发起申请、不弹层，只用次要说明。
    await tester.tap(reminderSwitch);
    await settle(tester);
    expect(permission.requestCount, 0);
    expect(find.text('需要通知权限'), findsNothing);
    expect(tester.widget<AppSwitch>(reminderSwitch).value, isFalse);
  });

  testWidgets('重启应用后开关与时间保持并重新排期（AC-12/AC-13）', (
    WidgetTester tester,
  ) async {
    final FakeReminderScheduler scheduler = FakeReminderScheduler();
    final FakeReminderSettingsStore store = FakeReminderSettingsStore();
    final FakeReminderClock clock = buildClock();
    await pumpApp(
      tester,
      reminderScheduler: scheduler,
      reminderStore: store,
      clock: clock,
    );
    await settle(tester);
    // 默认关：先主动打开（权限已授权），再改时间，然后重启。
    await openProfile(tester);
    await tester.tap(reminderSwitch);
    await settle(tester);
    expect(store.enabled, isTrue);
    await controllerOf(tester).setMinutes(450);
    await settle(tester);
    expect(store.minutes, 450);

    // 重建应用根：读同一份偏好存储，等价于杀进程后重启。
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await pumpApp(
      tester,
      reminderScheduler: scheduler,
      reminderStore: store,
      clock: clock,
    );
    await settle(tester);
    await openProfile(tester);

    expect(tester.widget<AppSwitch>(reminderSwitch).value, isTrue);
    expect(find.text('07:30'), findsOneWidget);
    expect(scheduler.current!.triggerAt.hour, 7);
    expect(scheduler.current!.triggerAt.minute, 30);
  });

  testWidgets('系统改时间 / 切时区后按本地时间重排（AC-12）', (
    WidgetTester tester,
  ) async {
    final FakeReminderScheduler scheduler = FakeReminderScheduler();
    final FakeReminderClock clock = buildClock();
    await pumpApp(
      tester,
      reminderScheduler: scheduler,
      reminderStore: FakeReminderSettingsStore(enabled: true),
      clock: clock,
    );
    await settle(tester);
    expect(
      scheduler.current!.triggerAt,
      ReminderRules.nextOccurrence(clock.now(), 1200),
    );

    final int cancelBefore = scheduler.cancelCount;
    clock.setNow(todayStart.add(const Duration(hours: 21)));
    clock.fireTimeChanged();
    await settle(tester);

    expect(scheduler.cancelCount, greaterThan(cancelBefore));
    expect(
      scheduler.current!.triggerAt,
      ReminderRules.nextOccurrence(clock.now(), 1200),
    );
    expect(scheduler.current!.triggerAt.hour, 20);
  });

  testWidgets('多次重排后只保留一条排期，先取消再排（AC-09）', (
    WidgetTester tester,
  ) async {
    final FakeReminderScheduler scheduler = FakeReminderScheduler();
    final FakeReminderClock clock = buildClock();
    await pumpApp(
      tester,
      reminderScheduler: scheduler,
      reminderStore: FakeReminderSettingsStore(enabled: true),
      clock: clock,
      seed: (AppDependencies dependencies) =>
          seedTodayTasks(dependencies, <String?>[null, null]),
    );
    await settle(tester);

    await tester.tap(find.text('完成').first);
    await settle(tester);
    await controllerOf(tester).setMinutes(420);
    await settle(tester);
    clock.setNow(todayStart.add(const Duration(hours: 21)));
    clock.fireTimeChanged();
    await settle(tester);

    // 每次排期前都有一次取消，最后一条指令是排期。
    expect(scheduler.commands.last, 'schedule');
    for (int index = 0; index < scheduler.commands.length; index++) {
      if (scheduler.commands[index] == 'schedule') {
        expect(index, greaterThan(0));
        expect(scheduler.commands[index - 1], 'cancelSchedule');
      }
    }
    expect(scheduler.scheduled.length, greaterThan(2));
    expect(scheduler.current!.triggerAt.hour, 7);
    expect(scheduler.current!.triggerAt.minute, 0);
  });

  testWidgets('点击通知回到首页（AC-06）', (WidgetTester tester) async {
    final FakeReminderScheduler scheduler = FakeReminderScheduler();
    await pumpApp(tester, reminderScheduler: scheduler, clock: buildClock());
    await settle(tester);
    await tapTab(tester, '我的');
    expect(currentTabIndex(tester), 4);

    scheduler.requestOpen();
    await tester.pump();
    await tester.pumpAndSettle();

    expect(currentTabIndex(tester), 0);
  });
}
