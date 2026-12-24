import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:miaotu/app/app_dependencies.dart';
import 'package:miaotu/core/utils/date_format.dart';
import 'package:sqflite/sqflite.dart';

import 'support/fakes.dart';
import 'support/test_app.dart';
import 'support/ui_actions.dart';

/// US-012 / AC-11：重启后分类与错题、计划与任务、打卡状态、AI 配置逐项恢复。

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

Future<int> insertCategory(
  WidgetTester tester,
  AppDependencies dependencies,
  String name,
) async {
  final int? id = await tester.runAsync(() async {
    final Database database = await dependencies.database.open();
    return database.insert('categories', <String, Object?>{
      'name': name,
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
  });
  return id ?? -1;
}

Future<void> insertQuestion(
  WidgetTester tester,
  AppDependencies dependencies, {
  required int categoryId,
  required String questionText,
}) async {
  await tester.runAsync(() async {
    final Database database = await dependencies.database.open();
    await database.insert('wrong_questions', <String, Object?>{
      'category_id': categoryId,
      'question_text': questionText,
      'answer': '持久化答案',
      'knowledge_points': '持久化知识点',
      'similar_examples': '持久化例题',
      'pitfalls': '持久化坑',
      'should_save': 1,
      'source_type': 'text',
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
  });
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

/// 真正的重启：同一数据库、同一份本地存储，重新读取配置并重建应用根。
Future<AppDependencies> restartDependencies(AppDependencies previous) {
  return AppDependencies.initialize(
    database: previous.database,
    configStore: previous.configStore,
    secureKeyStore: previous.secureKeyStore,
    aiClient: previous.aiClient,
    connectionTester: previous.connectionTester,
    imagePicker: previous.imagePicker,
    networkStatus: previous.networkStatus,
    tempImageStore: previous.tempImageStore,
    reminderStore: previous.reminderStore,
    reminderScheduler: previous.reminderScheduler,
    notificationPermission: previous.notificationPermission,
    clock: previous.clock,
    planAdjustStore: previous.planAdjustStore,
  );
}

void main() {
  final DateTime now = DateTime.now();
  final String today = AppDate.iso(now);

  testWidgets('AC-11 重启后四类数据逐项恢复，Key 仍为掩码', (WidgetTester tester) async {
    const String baseUrl = 'https://api.example.com/v1';
    const String model = 'miaotu-persist-model';
    const String apiKey = 'sk-persist-secret';
    final FakeConfigStore configStore = FakeConfigStore();
    final FakeSecureKeyStore secureKeyStore = FakeSecureKeyStore();
    final AppDependencies dependencies = await pumpApp(
      tester,
      configStore: configStore,
      secureKeyStore: secureKeyStore,
    );

    // 1) AI 配置：四行保存到本地（Key 非空即走真实调用）。
    await tapTab(tester, '我的');
    await tester.enterText(profileField(0), baseUrl);
    await tester.enterText(profileField(1), model);
    await tester.enterText(profileField(2), 'glm-4.5-flash');
    await tester.enterText(profileField(3), apiKey);
    await tester.tap(find.text('保存配置'));
    await tester.pump();
    await tester.pump();
    expect(find.text('配置已保存'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();

    // 2) 造计划并采纳（默认 Mock 计划含今天两条任务）。
    await tapTab(tester, '计划');
    await tester.tap(find.text('生成计划'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(planExamField(), '考研英语一');
    await pickPlanPeriod(
      tester,
      start: now,
      end: now.add(const Duration(days: 10)),
    );
    await tester.tap(find.text('生成计划'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();
    await tester.tap(find.text('采纳计划'));
    await tester.pumpAndSettle();
    expect(
      await queryDb(tester, dependencies, 'SELECT * FROM plans'),
      isNotEmpty,
    );

    // 3) 打卡：今天第一条任务标记完成。
    await tapTab(tester, '首页');
    final List<Map<String, Object?>> todayTasks = await queryDb(
      tester,
      dependencies,
      'SELECT id, title FROM plan_tasks WHERE date = ? ORDER BY sort_order ASC',
      <Object?>[today],
    );
    expect(todayTasks.length, 2);
    final int firstTask = todayTasks.first['id']! as int;
    await tester.tap(find.byKey(ValueKey<String>('checkin-$firstTask-done')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('1 / 2'), findsOneWidget);

    // 4) 错题：分类 + 一条错题。
    final int categoryId = await insertCategory(tester, dependencies, '考研英语');
    await insertQuestion(
      tester,
      dependencies,
      categoryId: categoryId,
      questionText: '持久化题干：The author implies that ______.',
    );

    // 杀进程重启：同一份数据库与本地存储。
    late AppDependencies restarted;
    await tester.runAsync(() async {
      restarted = await restartDependencies(dependencies);
    });
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await showApp(tester, restarted);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // 首页：今日任务与进度恢复。
    expect(find.text('1 / 2'), findsOneWidget);
    expect(find.text('背单词 Unit 1–2'), findsOneWidget);

    // 计划页：考试内容与完成数恢复。
    await tapTab(tester, '计划');
    expect(find.text('考研英语一'), findsOneWidget);
    expect(find.textContaining('项已完成'), findsOneWidget);

    // 计划详情：阶段与任务恢复。
    await tester.tap(find.text('查看计划详情'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('第 1 阶段 · 基础巩固'), findsOneWidget);
    expect(find.text('背单词 Unit 1–2'), findsOneWidget);
    await tester.tap(find.byIcon(LucideIcons.arrowLeft));
    await tester.pumpAndSettle();

    // 打卡记录：分组与状态胶囊恢复。
    await tester.tap(find.text('打卡记录'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('今天'), findsWidgets);
    expect(find.text('完成'), findsWidgets);
    await tester.tap(find.byIcon(LucideIcons.arrowLeft));
    await tester.pumpAndSettle();

    // 错题库：分类与错题恢复。
    await tapTab(tester, '错题库');
    await tester.pump();
    expect(find.text('考研英语'), findsOneWidget);
    expect(find.text('1 题'), findsOneWidget);
    await tester.tap(
      find.byKey(ValueKey<String>('wrong-category-$categoryId')),
    );
    await tester.pumpAndSettle();
    expect(find.text('持久化题干：The author implies that ______.'), findsOneWidget);
    await tester.tap(find.text('持久化题干：The author implies that ______.'));
    await tester.pumpAndSettle();
    expect(find.text('持久化答案'), findsOneWidget);
    await tester.tap(find.byIcon(LucideIcons.arrowLeft));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(LucideIcons.arrowLeft));
    await tester.pumpAndSettle();

    // AI 配置：四行恢复，Key 仍为掩码。
    await tapTab(tester, '我的');
    expect(tester.widget<TextField>(profileField(0)).controller!.text, baseUrl);
    expect(tester.widget<TextField>(profileField(1)).controller!.text, model);
    expect(
      tester.widget<TextField>(profileField(2)).controller!.text,
      'glm-4.5-flash',
    );
    expect(
      tester.widget<TextField>(profileField(3)).controller!.text,
      apiKey,
    );
    expect(renderedFieldText(tester, profileField(3)), isNot(apiKey));

    // 数据库里 Key 不在偏好存储，只出现在安全存储。
    expect(configStore.values.values, isNot(contains(apiKey)));
    expect(secureKeyStore.apiKey, apiKey);
  });
}
