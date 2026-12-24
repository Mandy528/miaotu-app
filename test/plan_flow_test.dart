import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miaotu/app/app_dependencies.dart';
import 'package:miaotu/app/app_theme.dart';
import 'package:miaotu/core/network/ai_client.dart';
import 'package:miaotu/core/ui/app_bottom_nav.dart';
import 'package:miaotu/core/ui/app_progress_bar.dart';
import 'package:miaotu/core/ui/design_tokens.dart';
import 'package:miaotu/core/utils/date_format.dart';
import 'package:miaotu/features/plan/domain/checkin_status.dart';
import 'package:miaotu/features/plan/presentation/widgets/checkin_status_selector.dart';
import 'package:sqflite/sqflite.dart';

import 'support/fakes.dart';
import 'support/test_app.dart';
import 'support/ui_actions.dart';

/// 生成 Mock 计划 JSON：阶段 → 任务（日期 + 标题）。
String buildPlanJson(List<Map<String, Object?>> phases) {
  return jsonEncode(<String, Object?>{'phases': phases});
}

Map<String, Object?> planPhase(String name, List<Map<String, String>> tasks) {
  return <String, Object?>{
    'name': name,
    'tasks': <Map<String, String>>[
      for (final Map<String, String> task in tasks) task,
    ],
  };
}

Map<String, String> planTask(String date, String title) {
  return <String, String>{'date': date, 'title': title};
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

Future<int> countDb(
  WidgetTester tester,
  AppDependencies dependencies,
  String table,
) async {
  final List<Map<String, Object?>> rows = await queryDb(
    tester,
    dependencies,
    'SELECT COUNT(*) AS count FROM $table',
  );
  return Sqflite.firstIntValue(rows) ?? -1;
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

Future<void> openPlanInput(WidgetTester tester) async {
  await tapTab(tester, '计划');
  await tester.tap(find.text('生成计划'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> selectDay(WidgetTester tester, DateTime target) async {
  final DateTime now = DateTime.now();
  int delta = (target.year - now.year) * 12 + target.month - now.month;
  while (delta > 0) {
    await tester.tap(find.byKey(const ValueKey<String>('date-picker-next')));
    await tester.pump();
    delta -= 1;
  }
  while (delta < 0) {
    await tester.tap(find.byKey(const ValueKey<String>('date-picker-prev')));
    await tester.pump();
    delta += 1;
  }
  await tester.tap(
    find.byKey(ValueKey<String>('date-picker-day-${AppDate.iso(target)}')),
  );
  await tester.pumpAndSettle();
}

Future<void> fillRequest(
  WidgetTester tester, {
  required String exam,
  required DateTime ddl,
}) async {
  await tester.enterText(planExamField(), exam);
  await pickPlanPeriod(tester, start: DateTime.now(), end: ddl);
}

Future<void> submitRequest(WidgetTester tester) async {
  await tester.tap(find.text('生成计划'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  await tester.pumpAndSettle();
}

Future<void> createPlan(
  WidgetTester tester, {
  required String exam,
  required DateTime ddl,
}) async {
  await openPlanInput(tester);
  await fillRequest(tester, exam: exam, ddl: ddl);
  await submitRequest(tester);
  await tester.tap(find.text('采纳计划'));
  await tester.pumpAndSettle();
}

Future<void> tapCheckin(
  WidgetTester tester, {
  required int taskId,
  required CheckinStatus status,
}) async {
  await tester.tap(
    find.byKey(ValueKey<String>('checkin-$taskId-${status.dbValue}')),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

CheckinStatus selectorStatus(WidgetTester tester, int taskId) {
  final Iterable<CheckinStatusSelector> selectors = tester
      .widgetList<CheckinStatusSelector>(find.byType(CheckinStatusSelector));
  return selectors
      .firstWhere((CheckinStatusSelector selector) => selector.taskId == taskId)
      .status;
}

Future<void> openRecords(WidgetTester tester) async {
  await tapTab(tester, '计划');
  await tester.tap(find.text('打卡记录'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  final DateTime now = DateTime.now();
  final String today = AppDate.iso(now);
  final String yesterday = AppDate.iso(now.subtract(const Duration(days: 1)));
  final String tomorrow = AppDate.iso(now.add(const Duration(days: 1)));
  final DateTime ddl = now.add(const Duration(days: 10));

  testWidgets('AC-01 无计划态到生成入口', (WidgetTester tester) async {
    await pumpApp(tester);
    await tapTab(tester, '计划');

    expect(find.text('还没有学习计划'), findsOneWidget);
    expect(find.text('告诉我考什么、什么时候考，我来排计划'), findsOneWidget);
    expect(find.text('生成计划'), findsOneWidget);

    await tester.tap(find.text('生成计划'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('生成学习计划'), findsOneWidget);
    expect(find.text('考试内容'), findsOneWidget);
    expect(find.text('计划周期'), findsOneWidget);
    // 默认今天至 30 天后，直接可生成（SPEC M10 2.1）。
    final String today = AppDate.today();
    final String monthLater = AppDate.addDays(today, 30);
    expect(
      find.text(
        '${today.replaceAll('-', '/')} – ${monthLater.replaceAll('-', '/')}',
      ),
      findsOneWidget,
    );
    // 产品确认：P-08 保留底部 Tab。
    expect(find.byType(AppBottomNav), findsOneWidget);
  });

  testWidgets('AC-03 需求输入校验：考试内容为空不可提交', (
    WidgetTester tester,
  ) async {
    await pumpApp(tester);
    await openPlanInput(tester);

    await tester.tap(find.text('生成计划'));
    await tester.pump();
    expect(find.text('请输入考试内容'), findsOneWidget);
    expect(find.text('正在生成你的计划'), findsNothing);

    await tester.enterText(planExamField(), '考研英语一');
    await tester.pump();
    expect(find.text('请输入考试内容'), findsNothing);
    // 默认区间合法：主按钮可点（SPEC M10 AC-04）。
    await tester.tap(find.text('生成计划'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('正在生成你的计划'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
  });

  testWidgets('AC-05/AC-06/AC-07 预览就地编辑 → 采纳 → 落库正确', (
    WidgetTester tester,
  ) async {
    final String plan = buildPlanJson(<Map<String, Object?>>[
      planPhase('打基础', <Map<String, String>>[
        planTask(today, '背单词 Unit 1–2'),
        planTask(today, '阅读真题 2018 Text 1'),
        planTask(tomorrow, '翻译真题 2 篇'),
      ]),
    ]);
    final AppDependencies dependencies = await pumpApp(
      tester,
      responses: MockAiResponses(plan: plan),
    );

    await openPlanInput(tester);
    await fillRequest(tester, exam: '考研英语一', ddl: ddl);
    await submitRequest(tester);

    expect(find.text('预览计划'), findsOneWidget);
    expect(find.text('第 1 阶段 · 打基础'), findsOneWidget);
    expect(find.text('背单词 Unit 1–2'), findsOneWidget);

    // 改标题：点击铅笔 → 输入框 → 点其他位置失焦保存。
    await tester.tap(find.byKey(const ValueKey<String>('edit-task-0-0')));
    await tester.pump();
    await tester.enterText(find.byType(TextField), '背单词 Unit 1–2（改）');
    await tester.tap(find.text('第 1 阶段 · 打基础'));
    await tester.pump();

    // 改日期：再次进入编辑，点日期按钮选明天。
    await tester.tap(find.byKey(const ValueKey<String>('edit-task-0-0')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey<String>('edit-task-date-0-0')));
    await tester.pumpAndSettle();
    await selectDay(tester, now.add(const Duration(days: 1)));

    await tester.tap(find.text('采纳计划'));
    await tester.pumpAndSettle();

    // 回到计划页并显示概览。
    expect(find.text('考研英语一'), findsOneWidget);
    expect(find.textContaining('项已完成'), findsOneWidget);

    final List<Map<String, Object?>> plans = await queryDb(
      tester,
      dependencies,
      'SELECT * FROM plans',
    );
    expect(plans.length, 1);
    expect(plans.single['exam_content'], '考研英语一');
    expect(plans.single['ddl'], AppDate.iso(ddl));
    expect(plans.single['raw_plan_json'], isNotEmpty);

    final List<Map<String, Object?>> tasks = await queryDb(
      tester,
      dependencies,
      'SELECT * FROM plan_tasks ORDER BY date ASC, sort_order ASC',
    );
    expect(tasks.length, 3);
    expect(
      tasks.map((Map<String, Object?> row) => row['title']),
      contains('背单词 Unit 1–2（改）'),
    );
    expect(
      tasks.map((Map<String, Object?> row) => row['date']),
      contains(AppDate.iso(now.add(const Duration(days: 1)))),
    );
    final List<Map<String, Object?>> sameDay = tasks
        .where((Map<String, Object?> row) => row['date'] == tomorrow)
        .toList();
    expect(
      sameDay.map((Map<String, Object?> row) => row['sort_order']).toList(),
      <int>[0, 1],
    );
  });

  testWidgets('AC-04 生成失败可重试恢复', (WidgetTester tester) async {
    final String plan = buildPlanJson(<Map<String, Object?>>[
      planPhase('打基础', <Map<String, String>>[planTask(today, '背单词 Unit 1–2')]),
    ]);
    final ScriptedAiClient aiClient = ScriptedAiClient(
      planResponses: <String>['{"phases": [', plan],
    );
    final AppDependencies dependencies = await pumpApp(
      tester,
      aiClient: aiClient,
    );

    await openPlanInput(tester);
    await fillRequest(tester, exam: '考研英语一', ddl: ddl);
    await submitRequest(tester);

    expect(find.text('计划生成失败，请重试'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);
    expect(await countDb(tester, dependencies, 'plans'), 0);

    await tester.tap(find.text('重试'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();

    expect(find.text('预览计划'), findsOneWidget);
    expect(find.text('背单词 Unit 1–2'), findsOneWidget);
  });

  testWidgets('AC-07/AC-08 覆盖替换：二次确认后旧计划与打卡全部清除', (WidgetTester tester) async {
    final String firstPlan = buildPlanJson(<Map<String, Object?>>[
      planPhase('打基础', <Map<String, String>>[
        planTask(today, '旧任务 A'),
        planTask(tomorrow, '旧任务 B'),
      ]),
    ]);
    final String secondPlan = buildPlanJson(<Map<String, Object?>>[
      planPhase('强化', <Map<String, String>>[planTask(today, '新任务 C')]),
    ]);
    final ScriptedAiClient aiClient = ScriptedAiClient(
      planResponses: <String>[firstPlan, secondPlan],
    );
    final AppDependencies dependencies = await pumpApp(
      tester,
      aiClient: aiClient,
    );

    await createPlan(tester, exam: '考研英语一', ddl: ddl);
    expect(await countDb(tester, dependencies, 'plans'), 1);

    // 先制造一条打卡记录。
    await tapTab(tester, '首页');
    final int oldTaskId = await taskIdOf(tester, dependencies, '旧任务 A');
    await tapCheckin(tester, taskId: oldTaskId, status: CheckinStatus.done);
    expect(await countDb(tester, dependencies, 'checkin_records'), 1);

    // 重新生成并采纳，先取消再确认。
    await tapTab(tester, '计划');
    await tester.tap(find.text('查看计划详情'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    // 重新生成从详情右上「更多」进入（SPEC M7 2.2）。
    await tester.tap(find.byKey(const ValueKey<String>('plan-more-button')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey<String>('plan-action-regenerate')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('已有一份计划，采纳新计划后会覆盖它'), findsOneWidget);

    await fillRequest(tester, exam: '考研政治', ddl: ddl);
    await submitRequest(tester);
    await tester.tap(find.text('采纳计划'));
    await tester.pumpAndSettle();
    expect(find.textContaining('现有计划与打卡记录将被删除'), findsOneWidget);

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('预览计划'), findsOneWidget);
    expect(await countDb(tester, dependencies, 'plans'), 1);

    await tester.tap(find.text('采纳计划'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认替换'));
    await tester.pumpAndSettle();

    final List<Map<String, Object?>> plans = await queryDb(
      tester,
      dependencies,
      'SELECT * FROM plans',
    );
    expect(plans.length, 1);
    expect(plans.single['exam_content'], '考研政治');
    expect(await countDb(tester, dependencies, 'checkin_records'), 0);
    final List<Map<String, Object?>> tasks = await queryDb(
      tester,
      dependencies,
      'SELECT * FROM plan_tasks',
    );
    expect(tasks.map((Map<String, Object?> row) => row['title']), <String>[
      '新任务 C',
    ]);
  });

  testWidgets('AC-09 过去日期不可选，无法生成已过期计划', (WidgetTester tester) async {
    final String plan = buildPlanJson(<Map<String, Object?>>[
      planPhase('打基础', <Map<String, String>>[planTask(today, '背单词 Unit 1–2')]),
    ]);
    final AppDependencies dependencies = await pumpApp(
      tester,
      responses: MockAiResponses(plan: plan),
    );

    await openPlanInput(tester);
    await tester.enterText(planExamField(), '考研英语一');
    await tester.tap(find.byKey(const ValueKey<String>('plan-period-row')));
    await tester.pumpAndSettle();

    // 昨天在区间日历里不可选，区间保持默认（SPEC M10 2.1）。
    final String yesterday = AppDate.iso(
      now.subtract(const Duration(days: 1)),
    );
    await tester.tap(
      find.byKey(ValueKey<String>('range-picker-day-$yesterday')),
    );
    await tester.pump();
    expect(find.text('已选 30 天'), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey<String>('range-picker-confirm')),
    );
    await tester.pumpAndSettle();
    await submitRequest(tester);
    expect(find.text('预览计划'), findsOneWidget);

    await tester.tap(find.text('采纳计划'));
    await tester.pumpAndSettle();

    final List<Map<String, Object?>> plans = await queryDb(
      tester,
      dependencies,
      'SELECT ddl FROM plans',
    );
    expect(plans.single['ddl'], AppDate.addDays(today, 30));
  });

  testWidgets('AC-10/AC-11/AC-12/AC-17 首页今日任务、三态打卡与进度', (
    WidgetTester tester,
  ) async {
    final String plan = buildPlanJson(<Map<String, Object?>>[
      planPhase('打基础', <Map<String, String>>[
        planTask(yesterday, '昨天任务'),
        planTask(today, '今天任务 A'),
        planTask(today, '今天任务 B'),
        planTask(tomorrow, '明天任务'),
      ]),
    ]);
    final AppDependencies dependencies = await pumpApp(
      tester,
      responses: MockAiResponses(plan: plan),
    );

    await createPlan(tester, exam: '考研英语一', ddl: ddl);
    // 未打卡不预写记录。
    expect(await countDb(tester, dependencies, 'checkin_records'), 0);

    await tapTab(tester, '首页');
    expect(find.text('今天任务 A'), findsOneWidget);
    expect(find.text('今天任务 B'), findsOneWidget);
    expect(find.text('昨天任务'), findsNothing);
    expect(find.text('明天任务'), findsNothing);
    expect(find.text('0 / 2'), findsOneWidget);

    final int taskA = await taskIdOf(tester, dependencies, '今天任务 A');
    final int taskB = await taskIdOf(tester, dependencies, '今天任务 B');

    await tapCheckin(tester, taskId: taskA, status: CheckinStatus.done);
    expect(find.text('1 / 2'), findsOneWidget);
    expect(selectorStatus(tester, taskA), CheckinStatus.done);
    expect(
      tester.widget<AppProgressBar>(find.byType(AppProgressBar)).value,
      0.5,
    );
    expect(
      (await queryDb(
        tester,
        dependencies,
        'SELECT status FROM checkin_records WHERE task_id = ?',
        <Object?>[taskA],
      )).single['status'],
      'done',
    );

    await tapCheckin(tester, taskId: taskB, status: CheckinStatus.partial);
    expect(find.text('1 / 2'), findsOneWidget);
    expect(selectorStatus(tester, taskB), CheckinStatus.partial);
    expect(
      (await queryDb(
        tester,
        dependencies,
        'SELECT status FROM checkin_records WHERE task_id = ?',
        <Object?>[taskB],
      )).single['status'],
      'partial',
    );

    // 回改为未完成：统计随状态回退。
    await tapCheckin(tester, taskId: taskB, status: CheckinStatus.pending);
    expect(
      (await queryDb(
        tester,
        dependencies,
        'SELECT status FROM checkin_records WHERE task_id = ?',
        <Object?>[taskB],
      )).single['status'],
      'pending',
    );
    expect(find.text('1 / 2'), findsOneWidget);
  });

  testWidgets('AC-13/AC-14/AC-15 重启保持、记录页累计与状态回改', (WidgetTester tester) async {
    // M7 起「昨天未完成」会在启动时被自动重排到今天（见 plan_adjust_test），
    // 这里用两条今天的任务验证重启保持与记录页改状态本身。
    final String plan = buildPlanJson(<Map<String, Object?>>[
      planPhase('打基础', <Map<String, String>>[
        planTask(today, '今天任务 A'),
        planTask(today, '今天任务 B'),
      ]),
    ]);
    final AppDependencies dependencies = await pumpApp(
      tester,
      responses: MockAiResponses(plan: plan),
    );

    await createPlan(tester, exam: '考研英语一', ddl: ddl);
    await tapTab(tester, '首页');
    final int taskA = await taskIdOf(tester, dependencies, '今天任务 A');
    await tapCheckin(tester, taskId: taskA, status: CheckinStatus.done);
    expect(find.text('1 / 2'), findsOneWidget);

    // 重建应用根：计划与打卡都从数据库恢复。
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await showApp(tester, dependencies);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('1 / 2'), findsOneWidget);
    expect(find.text('今天任务 A'), findsOneWidget);
    expect(find.text('今天任务 B'), findsOneWidget);

    await openRecords(tester);
    expect(find.text('累计完成'), findsOneWidget);
    expect(find.text('/ 2 项'), findsOneWidget);
    final String todayLabel = AppDate.recordGroupLabel(today, today);
    expect(find.text(todayLabel), findsOneWidget);

    // 改状态：点整行 → 选择完成。
    final int taskB = await taskIdOf(tester, dependencies, '今天任务 B');
    await tester.tap(find.byKey(ValueKey<String>('record-row-$taskB')));
    await tester.pumpAndSettle();
    expect(find.text('打卡状态'), findsOneWidget);
    await tester.tap(
      find.byKey(ValueKey<String>('status-option-$taskB-done')),
    );
    await tester.pumpAndSettle();

    expect(find.text('/ 2 项'), findsOneWidget);
    expect(find.text('完成'), findsNWidgets(2));
    expect(
      (await queryDb(
        tester,
        dependencies,
        'SELECT status FROM checkin_records WHERE task_id = ?',
        <Object?>[taskB],
      )).single['status'],
      'done',
    );

    // 回改：把刚改的卡改回未完成。
    await tester.tap(find.byKey(ValueKey<String>('record-row-$taskB')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(ValueKey<String>('status-option-$taskB-pending')),
    );
    await tester.pumpAndSettle();
    expect(
      (await queryDb(
        tester,
        dependencies,
        'SELECT status FROM checkin_records WHERE task_id = ?',
        <Object?>[taskB],
      )).single['status'],
      'pending',
    );
    expect(find.text('/ 2 项'), findsOneWidget);
  });

  testWidgets('AC-16 计划详情只读展示并可重新生成', (WidgetTester tester) async {
    final String plan = buildPlanJson(<Map<String, Object?>>[
      planPhase('打基础', <Map<String, String>>[planTask(today, '今天任务 A')]),
    ]);
    await pumpApp(tester, responses: MockAiResponses(plan: plan));

    await createPlan(tester, exam: '考研英语一', ddl: ddl);
    await tester.tap(find.text('查看计划详情'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('计划详情'), findsOneWidget);
    // 顶部导航需占满整行：标题居中且不与右侧「更多」重叠。
    final Rect titleRect = tester.getRect(find.text('计划详情'));
    final Rect actionRect = tester.getRect(
      find.byKey(const ValueKey<String>('plan-more-button')),
    );
    expect(titleRect.overlaps(actionRect), isFalse);
    expect(titleRect.center.dx, closeTo(195, 1));
    expect(find.text('考研英语一'), findsOneWidget);
    expect(find.text('第 1 阶段 · 打基础'), findsOneWidget);
    expect(find.text('今天任务 A'), findsOneWidget);
    // 无打卡记录时按 pending 展示「未完成」，不预写记录。
    expect(find.text('未完成'), findsOneWidget);
    expect(find.text('完成'), findsNothing);
    expect(find.text('部分完成'), findsNothing);

    // 右上「更多」含按进度重排与重新生成，重新生成仍进原有覆盖流程。
    await tester.tap(find.byKey(const ValueKey<String>('plan-more-button')));
    await tester.pumpAndSettle();
    expect(find.text('按进度重排'), findsOneWidget);
    expect(find.text('重新生成'), findsOneWidget);
    await tester.tap(
      find.byKey(const ValueKey<String>('plan-action-regenerate')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('已有一份计划，采纳新计划后会覆盖它'), findsOneWidget);
  });

  test('P2-2 默认 Mock 计划样本按今天生成', () {
    final Map<String, Object?> json =
        jsonDecode(MockAiResponses().plan) as Map<String, Object?>;
    final List<Object?> phases = json['phases']! as List<Object?>;
    final Map<String, Object?> phase = phases.first! as Map<String, Object?>;
    final List<Object?> tasks = phase['tasks']! as List<Object?>;
    final List<String> dates = <String>[
      for (final Object? task in tasks)
        (task! as Map<String, Object?>)['date']! as String,
    ];
    final String today = AppDate.today();
    expect(dates.where((String date) => date == today).length, 2);
    expect(dates.every((String date) => date.compareTo(today) >= 0), isTrue);
    // 样本内容跟随当前年份，避免出现多年前的真题。
    expect(MockAiResponses().plan, contains('阅读真题 ${DateTime.now().year - 1}'));
  });

  test('AC-19 全站字距为 0', () {
    const List<TextStyle> styles = <TextStyle>[
      AppTextStyles.pageTitle,
      AppTextStyles.sectionTitle,
      AppTextStyles.navEmphasis,
      AppTextStyles.body,
      AppTextStyles.bodyMedium,
      AppTextStyles.auxiliary,
      AppTextStyles.auxiliaryTertiary,
      AppTextStyles.caption,
      AppTextStyles.cardTitle,
      AppTextStyles.metric,
    ];
    for (final TextStyle style in styles) {
      expect(style.letterSpacing, 0);
    }
    final ThemeData theme = buildAppTheme();
    expect(theme.textTheme.bodyMedium?.letterSpacing, 0);
    expect(theme.textTheme.titleLarge?.letterSpacing, 0);
    expect(theme.textTheme.labelSmall?.letterSpacing, 0);
  });
}
