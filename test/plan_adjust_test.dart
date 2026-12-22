import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:miaotu/app/app_dependencies.dart';
import 'package:miaotu/core/network/ai_client.dart';
import 'package:miaotu/core/ui/design_tokens.dart';
import 'package:miaotu/core/utils/date_format.dart';
import 'package:miaotu/features/plan/application/plan_controller.dart';
import 'package:miaotu/features/plan/data/plan_repository.dart';
import 'package:miaotu/features/plan/domain/checkin_status.dart';
import 'package:miaotu/features/plan/domain/plan_adjust.dart';
import 'package:sqflite/sqflite.dart';

import 'support/fakes.dart';
import 'support/test_app.dart';
import 'support/ui_actions.dart';

/// M7 计划调整（1.3.0）自动化覆盖：全部从应用根 + 依赖注入进入（SPEC M7 5.1）。
final DateTime now = DateTime.now();
final String today = AppDate.iso(now);

String day(int offset) => AppDate.iso(now.add(Duration(days: offset)));

final String yesterday = day(-1);
final String tomorrow = day(1);

/// 计划里的一条任务：日期、标题、可选阶段名与打卡状态。
class SeedTask {
  const SeedTask(
    this.date,
    this.title, {
    this.phase = '打基础',
    this.status,
  });

  final String date;
  final String title;
  final String phase;
  final CheckinStatus? status;
}

/// 直接写库造计划：raw_plan_json 里的阶段声明供「空阶段保留」使用。
Future<int> seedPlan(
  AppDependencies dependencies, {
  required String ddl,
  required List<SeedTask> tasks,
  String exam = '考研英语一',
}) async {
  final Database database = await dependencies.database.open();
  final Map<String, List<String>> phases = <String, List<String>>{};
  for (final SeedTask task in tasks) {
    phases.putIfAbsent(task.phase, () => <String>[]).add(task.date);
  }
  final int planId = await database.insert('plans', <String, Object?>{
    'exam_content': exam,
    'ddl': ddl,
    'raw_plan_json': jsonEncode(<String, Object?>{
      'phases': <Object?>[
        for (final MapEntry<String, List<String>> entry in phases.entries)
          <String, Object?>{
            'name': entry.key,
            'tasks': <Object?>[
              for (final String date in entry.value)
                <String, Object?>{'date': date, 'title': '样例'},
            ],
          },
      ],
    }),
    'created_at': DateTime.now().millisecondsSinceEpoch,
  });

  final Map<String, int> orderByDate = <String, int>{};
  for (final SeedTask task in tasks) {
    final int sortOrder = orderByDate.update(
      task.date,
      (int value) => value + 1,
      ifAbsent: () => 0,
    );
    final int taskId = await database.insert('plan_tasks', <String, Object?>{
      'plan_id': planId,
      'date': task.date,
      'phase': task.phase,
      'title': task.title,
      'sort_order': sortOrder,
    });
    if (task.status != null) {
      await database.insert('checkin_records', <String, Object?>{
        'task_id': taskId,
        'date': task.date,
        'status': task.status!.dbValue,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      });
    }
  }
  return planId;
}

Future<List<Map<String, Object?>>> queryDb(
  WidgetTester tester,
  AppDependencies dependencies,
  String sql, [
  List<Object?>? args,
]) async {
  final List<Map<String, Object?>>? rows = await tester.runAsync(() async {
    final Database database = await dependencies.database.open();
    return database.rawQuery(sql, args);
  });
  return rows ?? <Map<String, Object?>>[];
}

Future<String?> dateOf(
  WidgetTester tester,
  AppDependencies dependencies,
  String title,
) async {
  final List<Map<String, Object?>> rows = await queryDb(
    tester,
    dependencies,
    'SELECT date FROM plan_tasks WHERE title = ?',
    <Object?>[title],
  );
  return rows.isEmpty ? null : rows.single['date']! as String;
}

Future<int> taskIdOf(
  WidgetTester tester,
  AppDependencies dependencies,
  String title,
) async {
  final List<Map<String, Object?>> rows = await queryDb(
    tester,
    dependencies,
    'SELECT id FROM plan_tasks WHERE title = ?',
    <Object?>[title],
  );
  return rows.single['id']! as int;
}

Future<List<String>> datesByTitle(
  WidgetTester tester,
  AppDependencies dependencies,
) async {
  final List<Map<String, Object?>> rows = await queryDb(
    tester,
    dependencies,
    'SELECT title, date FROM plan_tasks ORDER BY id ASC',
  );
  return <String>[
    for (final Map<String, Object?> row in rows)
      '${row['title']}@${row['date']}',
  ];
}

/// 等启动后的自动重排与首次读取落定。
Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  await tester.pump(const Duration(milliseconds: 50));
}

Future<void> openDetail(WidgetTester tester) async {
  await tapTab(tester, '计划');
  await tester.tap(find.text('查看计划详情'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> restartApp(WidgetTester tester, AppDependencies dependencies) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
  await showApp(tester, dependencies);
  await settle(tester);
}

void main() {
  testWidgets('AC-02/AC-03 重排均摊：5 条未完成铺到剩余 3 天，靠前日期多一条', (
    WidgetTester tester,
  ) async {
    final AppDependencies dependencies = await pumpApp(
      tester,
      seed: (AppDependencies dependencies) => seedPlan(
        dependencies,
        ddl: day(2),
        tasks: <SeedTask>[
          SeedTask(yesterday, 'T1'),
          SeedTask(yesterday, 'T2'),
          SeedTask(today, 'T3'),
          SeedTask(today, 'T4'),
          SeedTask(today, 'T5'),
        ],
      ),
    );
    await settle(tester);

    expect(await datesByTitle(tester, dependencies), <String>[
      'T1@$today',
      'T2@$today',
      'T3@${day(1)}',
      'T4@${day(1)}',
      'T5@${day(2)}',
    ]);
    // 首页今天的任务随重排同步。
    expect(find.text('T1'), findsOneWidget);
    expect(find.text('T2'), findsOneWidget);
    expect(find.text('T3'), findsNothing);
    expect(find.text('0 / 2'), findsOneWidget);
  });

  testWidgets('AC-02 逾期并入：昨天未完成不留过去日期', (WidgetTester tester) async {
    final AppDependencies dependencies = await pumpApp(
      tester,
      seed: (AppDependencies dependencies) => seedPlan(
        dependencies,
        ddl: day(10),
        tasks: <SeedTask>[
          SeedTask(yesterday, '逾期 A'),
          SeedTask(yesterday, '逾期 B'),
        ],
      ),
    );
    await settle(tester);

    final List<Map<String, Object?>> rows = await queryDb(
      tester,
      dependencies,
      'SELECT date FROM plan_tasks ORDER BY id ASC',
    );
    final List<String> dates = <String>[
      for (final Map<String, Object?> row in rows) row['date']! as String,
    ];
    expect(dates.every((String date) => date.compareTo(today) >= 0), isTrue);
    // 天数充足时一天一条：分别落到今天与明天。
    expect(dates, <String>[today, tomorrow]);
    expect(find.text('逾期 A'), findsOneWidget);
  });

  testWidgets('AC-04 已打卡不参与：done 任务日期不变', (WidgetTester tester) async {
    final AppDependencies dependencies = await pumpApp(
      tester,
      seed: (AppDependencies dependencies) => seedPlan(
        dependencies,
        ddl: day(5),
        tasks: <SeedTask>[
          SeedTask(yesterday, '已完成任务', status: CheckinStatus.done),
          SeedTask(yesterday, '未完成任务'),
        ],
      ),
    );
    await settle(tester);

    expect(await dateOf(tester, dependencies, '已完成任务'), yesterday);
    expect(await dateOf(tester, dependencies, '未完成任务'), today);
  });

  testWidgets('AC-05 partial 参与重排，打卡记录留在原日期', (
    WidgetTester tester,
  ) async {
    final AppDependencies dependencies = await pumpApp(
      tester,
      seed: (AppDependencies dependencies) => seedPlan(
        dependencies,
        ddl: day(5),
        tasks: <SeedTask>[
          SeedTask(yesterday, '部分完成任务', status: CheckinStatus.partial),
        ],
      ),
    );
    await settle(tester);

    expect(await dateOf(tester, dependencies, '部分完成任务'), today);
    final int taskId = await taskIdOf(tester, dependencies, '部分完成任务');
    final List<Map<String, Object?>> records = await queryDb(
      tester,
      dependencies,
      'SELECT date, status FROM checkin_records WHERE task_id = ?',
      <Object?>[taskId],
    );
    expect(records.single['date'], yesterday);
    expect(records.single['status'], 'partial');
  });

  testWidgets('AC-03 天数不足时同一天放多条（5 条 → 3 / 2）', (
    WidgetTester tester,
  ) async {
    final AppDependencies dependencies = await pumpApp(
      tester,
      seed: (AppDependencies dependencies) => seedPlan(
        dependencies,
        ddl: day(1),
        tasks: <SeedTask>[
          SeedTask(today, 'A'),
          SeedTask(today, 'B'),
          SeedTask(today, 'C'),
          SeedTask(today, 'D'),
          SeedTask(today, 'E'),
        ],
      ),
    );
    await settle(tester);

    expect(await datesByTitle(tester, dependencies), <String>[
      'A@$today',
      'B@$today',
      'C@$today',
      'D@$tomorrow',
      'E@$tomorrow',
    ]);
  });

  testWidgets('AC-06 幂等：同一天重启不再调整日期', (WidgetTester tester) async {
    final FakePlanAdjustStore adjustStore = FakePlanAdjustStore();
    final AppDependencies dependencies = await pumpApp(
      tester,
      planAdjustStore: adjustStore,
      seed: (AppDependencies dependencies) => seedPlan(
        dependencies,
        ddl: day(3),
        tasks: <SeedTask>[
          SeedTask(yesterday, '逾期 A'),
          SeedTask(yesterday, '逾期 B'),
        ],
      ),
    );
    await settle(tester);

    final List<String> afterFirst = await datesByTitle(tester, dependencies);
    expect(afterFirst, isNot(<String>['逾期 A@$yesterday', '逾期 B@$yesterday']));
    expect(adjustStore.dates.values.single, today);
    final int writes = adjustStore.writes.length;

    await restartApp(tester, dependencies);

    expect(await datesByTitle(tester, dependencies), afterFirst);
    expect(adjustStore.writes.length, writes);
  });

  testWidgets('AC-07 有日期变化才显示「今天已按完成情况重排」', (
    WidgetTester tester,
  ) async {
    await pumpApp(
      tester,
      seed: (AppDependencies dependencies) => seedPlan(
        dependencies,
        ddl: day(5),
        tasks: <SeedTask>[
          SeedTask(yesterday, '逾期任务'),
          SeedTask(today, '今天任务'),
        ],
      ),
    );
    await settle(tester);
    await openDetail(tester);

    expect(find.text(PlanAdjustCopy.reorderedNotice), findsOneWidget);
  });

  testWidgets('AC-07 无日期变化时不显示重排提示', (WidgetTester tester) async {
    await pumpApp(
      tester,
      seed: (AppDependencies dependencies) => seedPlan(
        dependencies,
        ddl: day(5),
        tasks: <SeedTask>[
          SeedTask(today, '今天任务 A'),
          SeedTask(day(2), '后续任务'),
        ],
      ),
    );
    await settle(tester);
    await openDetail(tester);

    expect(find.text(PlanAdjustCopy.reorderedNotice), findsNothing);
    expect(find.text(PlanAdjustCopy.expiredNotice), findsNothing);
  });

  testWidgets('AC-08 截止日已过：不重排并显示过期提示', (WidgetTester tester) async {
    final FakePlanAdjustStore adjustStore = FakePlanAdjustStore();
    final AppDependencies dependencies = await pumpApp(
      tester,
      planAdjustStore: adjustStore,
      seed: (AppDependencies dependencies) => seedPlan(
        dependencies,
        ddl: yesterday,
        tasks: <SeedTask>[
          SeedTask(day(-2), '过期任务 A'),
          SeedTask(day(-2), '过期任务 B'),
        ],
      ),
    );
    await settle(tester);
    await openDetail(tester);

    expect(find.text(PlanAdjustCopy.expiredNotice), findsOneWidget);
    expect(await dateOf(tester, dependencies, '过期任务 A'), day(-2));
    expect(await dateOf(tester, dependencies, '过期任务 B'), day(-2));
    // 过期连幂等标记都不写：保持「下次进入仍会检查」。
    expect(adjustStore.dates.isEmpty, isTrue);
  });

  testWidgets('AC-09 「更多」含按进度重排与重新生成', (WidgetTester tester) async {
    await pumpApp(
      tester,
      seed: (AppDependencies dependencies) => seedPlan(
        dependencies,
        ddl: day(5),
        tasks: <SeedTask>[SeedTask(today, '今天任务 A')],
      ),
    );
    await settle(tester);
    await openDetail(tester);

    await tester.tap(find.byKey(const ValueKey<String>('plan-more-button')));
    await tester.pumpAndSettle();
    expect(find.text('按进度重排'), findsOneWidget);
    expect(find.text('重新生成'), findsOneWidget);

    // 按进度重排：今天任务已就位，提示「没有需要调整的任务」。
    await tester.tap(find.byKey(const ValueKey<String>('plan-action-reorder')));
    await settle(tester);
    expect(find.text(PlanAdjustCopy.noChange), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('plan-more-button')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey<String>('plan-action-regenerate')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('已有一份计划，采纳新计划后会覆盖它'), findsOneWidget);
  });

  testWidgets('AC-10/AC-11 手动改期：阶段随日期更新，首页同步', (
    WidgetTester tester,
  ) async {
    final AppDependencies dependencies = await pumpApp(
      tester,
      seed: (AppDependencies dependencies) => seedPlan(
        dependencies,
        ddl: day(10),
        tasks: <SeedTask>[
          SeedTask(today, '基础任务', phase: '打基础'),
          SeedTask(day(1), '基础复习', phase: '打基础'),
          SeedTask(day(2), '强化任务', phase: '强化'),
          SeedTask(day(3), '强化冲刺', phase: '强化'),
        ],
      ),
    );
    await settle(tester);
    await openDetail(tester);

    final int taskId = await taskIdOf(tester, dependencies, '基础任务');
    // 未打卡任务行可点、带箭头。
    expect(find.byKey(ValueKey<String>('plan-task-$taskId')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(ValueKey<String>('plan-task-$taskId')),
        matching: find.byIcon(LucideIcons.chevronRight),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(ValueKey<String>('plan-task-$taskId')));
    await tester.pumpAndSettle();
    expect(find.text('改到其他日期'), findsOneWidget);
    await tester.tap(
      find.byKey(const ValueKey<String>('task-action-reschedule')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(ValueKey<String>('date-picker-day-${day(2)}')),
    );
    await tester.pumpAndSettle();

    expect(await dateOf(tester, dependencies, '基础任务'), day(2));
    final List<Map<String, Object?>> rows = await queryDb(
      tester,
      dependencies,
      'SELECT phase FROM plan_tasks WHERE id = ?',
      <Object?>[taskId],
    );
    expect(rows.single['phase'], '强化');
    // 详情里落到第 2 阶段。
    expect(find.text('第 2 阶段 · 强化'), findsOneWidget);

    // 首页今天不再有这条任务。
    await tester.tap(find.byIcon(LucideIcons.arrowLeft));
    await tester.pumpAndSettle();
    await tapTab(tester, '首页');
    expect(find.text('基础任务'), findsNothing);
  });

  testWidgets('AC-11 改期不提供今天之前的日期', (WidgetTester tester) async {
    final AppDependencies dependencies = await pumpApp(
      tester,
      seed: (AppDependencies dependencies) => seedPlan(
        dependencies,
        ddl: day(5),
        tasks: <SeedTask>[SeedTask(today, '今天任务 A')],
      ),
    );
    await settle(tester);
    await openDetail(tester);

    final int taskId = await taskIdOf(tester, dependencies, '今天任务 A');
    await tester.tap(find.byKey(ValueKey<String>('plan-task-$taskId')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey<String>('task-action-reschedule')),
    );
    await tester.pumpAndSettle();

    if (now.day > 1) {
      // 同月内：昨天与更早的日期格子不可点，点了也不会关闭弹层。
      await tester.tap(
        find.byKey(ValueKey<String>('date-picker-day-$yesterday')),
      );
      await tester.pumpAndSettle();
      expect(find.text('改到其他日期'), findsOneWidget);
    } else {
      // 月初：上个月整月都不可选，月份不会回退，弹层仍开着。
      await tester.tap(
        find.byKey(const ValueKey<String>('date-picker-prev')),
      );
      await tester.pumpAndSettle();
      expect(find.text('改到其他日期'), findsOneWidget);
    }
    expect(await dateOf(tester, dependencies, '今天任务 A'), today);
  });

  testWidgets('AC-12 编辑标题：空标题不可保存，超 60 字被截断', (
    WidgetTester tester,
  ) async {
    final AppDependencies dependencies = await pumpApp(
      tester,
      seed: (AppDependencies dependencies) => seedPlan(
        dependencies,
        ddl: day(5),
        tasks: <SeedTask>[SeedTask(today, '原任务标题')],
      ),
    );
    await settle(tester);
    await openDetail(tester);

    final int taskId = await taskIdOf(tester, dependencies, '原任务标题');
    await tester.tap(find.byKey(ValueKey<String>('plan-task-$taskId')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('task-action-rename')));
    await tester.pumpAndSettle();
    expect(find.text('编辑任务'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '   ');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(find.text(PlanAdjustCopy.invalidTitle), findsOneWidget);
    expect(await dateOf(tester, dependencies, '原任务标题'), today);

    final String longTitle = '长' * 70;
    await tester.enterText(find.byType(TextField), longTitle);
    final TextField field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text.length, PlanController.titleMaxLength);

    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    final List<Map<String, Object?>> rows = await queryDb(
      tester,
      dependencies,
      'SELECT title FROM plan_tasks WHERE id = ?',
      <Object?>[taskId],
    );
    final String saved = rows.single['title']! as String;
    expect(saved.length, PlanController.titleMaxLength);
    expect(find.text(saved), findsOneWidget);
  });

  testWidgets('AC-13 新增任务：标题 + 日期，阶段按日期归属，首页同步', (
    WidgetTester tester,
  ) async {
    final AppDependencies dependencies = await pumpApp(
      tester,
      seed: (AppDependencies dependencies) => seedPlan(
        dependencies,
        ddl: day(5),
        tasks: <SeedTask>[
          SeedTask(today, '已有任务', phase: '打基础'),
          SeedTask(day(3), '后续任务', phase: '强化'),
        ],
      ),
    );
    await settle(tester);
    await openDetail(tester);

    await tester.tap(find.byKey(const ValueKey<String>('plan-add-task')));
    await tester.pumpAndSettle();
    expect(find.text('添加任务'), findsWidgets);
    await tester.enterText(find.byType(TextField), '新增任务 X');
    await tester.tap(find.text('添加'));
    await tester.pumpAndSettle();

    expect(await dateOf(tester, dependencies, '新增任务 X'), today);
    final List<Map<String, Object?>> rows = await queryDb(
      tester,
      dependencies,
      'SELECT phase FROM plan_tasks WHERE title = ?',
      <Object?>['新增任务 X'],
    );
    expect(rows.single['phase'], '打基础');
    expect(find.text('新增任务 X'), findsOneWidget);

    await tester.tap(find.byIcon(LucideIcons.arrowLeft));
    await tester.pumpAndSettle();
    await tapTab(tester, '首页');
    expect(find.text('新增任务 X'), findsOneWidget);
  });

  testWidgets('AC-14 删除任务：二次确认写明不可恢复，空阶段保留', (
    WidgetTester tester,
  ) async {
    final AppDependencies dependencies = await pumpApp(
      tester,
      seed: (AppDependencies dependencies) => seedPlan(
        dependencies,
        ddl: day(5),
        tasks: <SeedTask>[
          SeedTask(today, '唯一基础任务', phase: '打基础'),
          SeedTask(day(2), '唯一强化任务', phase: '强化'),
        ],
      ),
    );
    await settle(tester);
    await openDetail(tester);

    final int taskId = await taskIdOf(tester, dependencies, '唯一基础任务');
    await tester.tap(find.byKey(ValueKey<String>('plan-task-$taskId')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('task-action-delete')));
    await tester.pumpAndSettle();
    expect(find.text('删除后不可恢复'), findsOneWidget);

    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();

    expect(await dateOf(tester, dependencies, '唯一基础任务'), isNull);
    expect(find.text('唯一基础任务'), findsNothing);
    // 空阶段保留标题与原始区间。
    expect(find.text('第 1 阶段 · 打基础'), findsOneWidget);

    await tester.tap(find.byIcon(LucideIcons.arrowLeft));
    await tester.pumpAndSettle();
    await tapTab(tester, '首页');
    expect(find.text('唯一基础任务'), findsNothing);
    expect(find.text('今天还没有任务'), findsOneWidget);
  });

  testWidgets('AC-15 已打卡锁定：界面不可点，服务层直接拒绝', (
    WidgetTester tester,
  ) async {
    final AppDependencies dependencies = await pumpApp(
      tester,
      seed: (AppDependencies dependencies) => seedPlan(
        dependencies,
        ddl: day(5),
        tasks: <SeedTask>[
          SeedTask(today, '已打卡任务', status: CheckinStatus.done),
          SeedTask(today, '未打卡任务'),
        ],
      ),
    );
    await settle(tester);
    await openDetail(tester);

    final int doneId = await taskIdOf(tester, dependencies, '已打卡任务');
    // 已打卡行不可点、无箭头。
    expect(find.byKey(ValueKey<String>('plan-task-$doneId')), findsNothing);
    final Finder doneRow = find
        .ancestor(of: find.text('已打卡任务'), matching: find.byType(Row))
        .first;
    expect(
      find.descendant(of: doneRow, matching: find.byIcon(LucideIcons.chevronRight)),
      findsNothing,
    );

    // 绕过界面直接调控制器：仍被数据层拒绝并给出提示。
    final ProviderContainer container = ProviderScope.containerOf(
      tester.element(find.text('计划详情')),
      listen: false,
    );
    final PlanController controller = container.read(
      planControllerProvider.notifier,
    );
    PlanAdjustOutcome? moved;
    PlanAdjustOutcome? removed;
    await tester.runAsync(() async {
      moved = await controller.moveTask(taskId: doneId, date: tomorrow);
      removed = await controller.deleteTask(taskId: doneId);
    });
    await settle(tester);

    expect(moved, PlanAdjustOutcome.locked);
    expect(removed, PlanAdjustOutcome.locked);
    expect(find.text(PlanAdjustCopy.locked), findsOneWidget);
    expect(await dateOf(tester, dependencies, '已打卡任务'), today);
  });

  testWidgets('AC-16 不改表：无新增表、无字段变更', (WidgetTester tester) async {
    final AppDependencies dependencies = await pumpApp(
      tester,
      seed: (AppDependencies dependencies) => seedPlan(
        dependencies,
        ddl: day(5),
        tasks: <SeedTask>[SeedTask(today, '今天任务 A')],
      ),
    );
    await settle(tester);

    final List<Map<String, Object?>> tables = await queryDb(
      tester,
      dependencies,
      "SELECT name FROM sqlite_master WHERE type = 'table'"
      " AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'android_%'",
    );
    expect(
      tables.map((Map<String, Object?> row) => row['name']).toSet(),
      <String>{
        'categories',
        'wrong_questions',
        'plans',
        'plan_tasks',
        'checkin_records',
        'pending_submissions',
        // 1.4.0 的 notes 表（M8 新增），M7 自身的改动仍不新增表。
        'notes',
      },
    );

    final List<Map<String, Object?>> columns = await queryDb(
      tester,
      dependencies,
      'PRAGMA table_info(plan_tasks)',
    );
    expect(
      columns.map((Map<String, Object?> row) => row['name']).toList(),
      <String>['id', 'plan_id', 'date', 'phase', 'title', 'sort_order'],
    );
    final List<Map<String, Object?>> recordColumns = await queryDb(
      tester,
      dependencies,
      'PRAGMA table_info(checkin_records)',
    );
    expect(
      recordColumns.map((Map<String, Object?> row) => row['name']).toList(),
      <String>['id', 'task_id', 'date', 'status', 'updated_at'],
    );
    final List<Map<String, Object?>> version = await queryDb(
      tester,
      dependencies,
      'PRAGMA user_version',
    );
    // 1.4.0 起库版本为 3（新增 notes 表），M7 自身的结构未变。
    expect(version.single['user_version'], 3);
  });

  testWidgets('P1-1 采纳时越界任务压到截止日', (WidgetTester tester) async {
    final String plan = jsonEncode(<String, Object?>{
      'phases': <Object?>[
        <String, Object?>{
          'name': '打基础',
          'tasks': <Object?>[
            <String, Object?>{'date': today, 'title': '当天任务'},
            <String, Object?>{'date': tomorrow, 'title': '越界任务'},
          ],
        },
      ],
    });
    final AppDependencies dependencies = await pumpApp(
      tester,
      responses: MockAiResponses(plan: plan),
    );

    await tapTab(tester, '计划');
    await tester.tap(find.text('生成计划'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(find.byType(TextField), '考研英语一');
    await tester.tap(find.byKey(const ValueKey<String>('plan-ddl-row')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(ValueKey<String>('date-picker-day-$today')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('生成计划'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();
    await tester.tap(find.text('采纳计划'));
    await tester.pumpAndSettle();

    expect(await dateOf(tester, dependencies, '当天任务'), today);
    expect(await dateOf(tester, dependencies, '越界任务'), today);
  });

  testWidgets('P1-1 既有越界任务在重排时夹到截止日并提示', (
    WidgetTester tester,
  ) async {
    final AppDependencies dependencies = await pumpApp(
      tester,
      seed: (AppDependencies dependencies) => seedPlan(
        dependencies,
        ddl: day(1),
        tasks: <SeedTask>[
          SeedTask(today, '今天任务'),
          SeedTask(day(2), '越界任务'),
        ],
      ),
    );
    await settle(tester);

    expect(await dateOf(tester, dependencies, '越界任务'), day(1));
    await openDetail(tester);
    expect(find.text(PlanAdjustCopy.clampedNotice(1)), findsOneWidget);
  });

  testWidgets('P1-1 数据层拒绝越界日期（改期与新增）', (WidgetTester tester) async {
    final AppDependencies dependencies = await pumpApp(
      tester,
      seed: (AppDependencies dependencies) => seedPlan(
        dependencies,
        ddl: day(5),
        tasks: <SeedTask>[SeedTask(today, '今天任务')],
      ),
    );
    await settle(tester);
    await openDetail(tester);

    final int taskId = await taskIdOf(tester, dependencies, '今天任务');
    final ProviderContainer container = ProviderScope.containerOf(
      tester.element(find.text('计划详情')),
      listen: false,
    );
    final PlanController controller = container.read(
      planControllerProvider.notifier,
    );
    PlanAdjustOutcome? moved;
    PlanAdjustOutcome? added;
    await tester.runAsync(() async {
      // 绕过界面直接调控制器：控制器与数据层都要拒绝越界。
      moved = await controller.moveTask(taskId: taskId, date: day(6));
      added = await controller.addTask(title: '越界新增', date: day(6));
    });
    await settle(tester);

    expect(moved, PlanAdjustOutcome.invalid);
    expect(added, PlanAdjustOutcome.invalid);
    expect(await dateOf(tester, dependencies, '今天任务'), today);
    expect(await dateOf(tester, dependencies, '越界新增'), isNull);

    // 直接走数据层：越界日期同样被拒绝，不靠界面兜底。
    final PlanRepository repository = PlanRepository(dependencies.database);
    Object? moveError;
    Object? insertError;
    await tester.runAsync(() async {
      try {
        await repository.moveTask(
          taskId: taskId,
          date: day(6),
          phase: null,
          today: today,
        );
      } catch (error) {
        moveError = error;
      }
      try {
        await repository.insertTask(
          planId: 1,
          date: day(6),
          phase: null,
          title: '越界新增',
          today: today,
        );
      } catch (error) {
        insertError = error;
      }
    });
    expect(moveError, isA<PlanTaskOutOfRangeException>());
    expect(insertError, isA<PlanTaskOutOfRangeException>());
  });

  testWidgets('P1-1 越界日期归入日期最接近的阶段', (WidgetTester tester) async {
    final AppDependencies dependencies = await pumpApp(
      tester,
      seed: (AppDependencies dependencies) => seedPlan(
        dependencies,
        ddl: day(10),
        tasks: <SeedTask>[
          SeedTask(today, '基础任务', phase: '打基础'),
          SeedTask(day(1), '基础复习', phase: '打基础'),
          SeedTask(day(6), '强化任务', phase: '强化'),
          SeedTask(day(7), '强化冲刺', phase: '强化'),
        ],
      ),
    );
    await settle(tester);
    await openDetail(tester);

    final int taskId = await taskIdOf(tester, dependencies, '基础任务');
    await tester.tap(find.byKey(ValueKey<String>('plan-task-$taskId')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey<String>('task-action-reschedule')),
    );
    await tester.pumpAndSettle();
    // 距「打基础」结束 4 天、距「强化」开始 1 天：归入更近的强化。
    await tester.tap(find.byKey(ValueKey<String>('date-picker-day-${day(5)}')));
    await tester.pumpAndSettle();

    final List<Map<String, Object?>> rows = await queryDb(
      tester,
      dependencies,
      'SELECT phase FROM plan_tasks WHERE id = ?',
      <Object?>[taskId],
    );
    expect(rows.single['phase'], '强化');
  });

  testWidgets('P1-2 改期日历：范围提示与不可选日期弱化', (
    WidgetTester tester,
  ) async {
    final AppDependencies dependencies = await pumpApp(
      tester,
      seed: (AppDependencies dependencies) => seedPlan(
        dependencies,
        ddl: day(3),
        tasks: <SeedTask>[SeedTask(today, '今天任务')],
      ),
    );
    await settle(tester);
    await openDetail(tester);

    final int taskId = await taskIdOf(tester, dependencies, '今天任务');
    await tester.tap(find.byKey(ValueKey<String>('plan-task-$taskId')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey<String>('task-action-reschedule')),
    );
    await tester.pumpAndSettle();

    final String range = AppDate.rangeLabel(today, day(3));
    expect(find.text('可选 $range'), findsOneWidget);

    TextStyle styleOf(String date) {
      final Text text = tester.widget<Text>(
        find.descendant(
          of: find.byKey(ValueKey<String>('date-picker-day-$date')),
          matching: find.byType(Text),
        ),
      );
      return text.style!;
    }

    // 不可选日期弱化为 13 号三级色，可选日期保持 15 号。
    expect(styleOf(yesterday).fontSize, 13);
    expect(styleOf(yesterday).color, AppColors.textTertiary);
    expect(styleOf(day(1)).fontSize, 15);
    // 今天仍有可用标记（描边），文案不变。
    expect(find.text('${now.day}'), findsWidgets);
  });

  testWidgets('P1-2 截止日已过：改期行置灰且不打开日历', (
    WidgetTester tester,
  ) async {
    final AppDependencies dependencies = await pumpApp(
      tester,
      seed: (AppDependencies dependencies) => seedPlan(
        dependencies,
        ddl: yesterday,
        tasks: <SeedTask>[SeedTask(day(-2), '过期任务')],
      ),
    );
    await settle(tester);
    await openDetail(tester);

    // 底部「添加任务」：范围为空，提示过期且不新增。
    await tester.tap(find.byKey(const ValueKey<String>('plan-add-task')));
    await settle(tester);
    expect(find.text(PlanAdjustCopy.expired), findsWidgets);
    expect(await dateOf(tester, dependencies, '过期任务'), day(-2));

    final int taskId = await taskIdOf(tester, dependencies, '过期任务');
    await tester.tap(find.byKey(ValueKey<String>('plan-task-$taskId')));
    await tester.pumpAndSettle();
    expect(find.text('计划已过期'), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey<String>('task-action-reschedule')),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey<String>('date-picker-range-hint')),
      findsNothing,
    );
    expect(find.text('改到其他日期'), findsOneWidget);
  });
}
