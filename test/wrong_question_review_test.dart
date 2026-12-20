import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:miaotu/app/app_dependencies.dart';
import 'package:miaotu/core/ui/design_tokens.dart';
import 'package:sqflite/sqflite.dart';

import 'support/fakes.dart';
import 'support/test_app.dart';
import 'support/ui_actions.dart';

/// M6 5.2：胶囊、筛选、复习、整理、迁移之外的全部自动化覆盖。
/// 一律从应用根进入，只通过界面操作与数据库断言验证行为。

Future<int> seedCategory(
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
  return id!;
}

Future<int> seedQuestion(
  WidgetTester tester,
  AppDependencies dependencies, {
  required int categoryId,
  required String text,
  required int createdAt,
  bool mastered = false,
  String answer = '答案正文',
  String knowledge = '知识点正文',
}) async {
  final int? id = await tester.runAsync(() async {
    final Database database = await dependencies.database.open();
    return database.insert('wrong_questions', <String, Object?>{
      'category_id': categoryId,
      'question_text': text,
      'answer': answer,
      'knowledge_points': knowledge,
      'similar_examples': '相似例题正文',
      'pitfalls': '踩坑正文',
      'should_save': 1,
      'source_type': 'text',
      'created_at': createdAt,
      'mastered': mastered ? 1 : 0,
      'mastered_at': mastered ? createdAt + 1 : null,
    });
  });
  return id!;
}

Future<Map<String, Object?>> readQuestion(
  WidgetTester tester,
  AppDependencies dependencies,
  int id,
) async {
  final Map<String, Object?>? row = await tester.runAsync(() async {
    final Database database = await dependencies.database.open();
    final List<Map<String, Object?>> rows = await database.query(
      'wrong_questions',
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
    return rows.isEmpty ? <String, Object?>{} : rows.first;
  });
  return row ?? <String, Object?>{};
}

Future<int> countRows(
  WidgetTester tester,
  AppDependencies dependencies,
  String table,
) async {
  final int? count = await tester.runAsync(() async {
    final Database database = await dependencies.database.open();
    final List<Map<String, Object?>> rows = await database.rawQuery(
      'SELECT COUNT(*) AS count FROM $table',
    );
    return Sqflite.firstIntValue(rows) ?? -1;
  });
  return count ?? -1;
}

Future<void> openCategory(
  WidgetTester tester,
  int categoryId,
) async {
  await tapTab(tester, '错题库');
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(ValueKey<String>('wrong-category-$categoryId')));
  await tester.pumpAndSettle();
}

Future<void> openQuestion(WidgetTester tester, int questionId) async {
  await tester.tap(find.byKey(ValueKey<String>('question-row-$questionId')));
  await tester.pumpAndSettle();
}

Future<void> openMoreActions(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey<String>('question-more')));
  await tester.pumpAndSettle();
}

/// 二级页返回：顶栏是自绘导航，不用 tester.pageBack（它找 Material 返回按钮）。
Future<void> goBack(WidgetTester tester) async {
  await tester.tap(find.byIcon(LucideIcons.arrowLeft));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('AC-01/AC-02 胶囊数量、切换筛选与两侧空态', (WidgetTester tester) async {
    final AppDependencies dependencies = await pumpApp(tester);
    final int categoryA = await seedCategory(tester, dependencies, '考研英语');
    final int categoryB = await seedCategory(tester, dependencies, '高数');

    for (int index = 1; index <= 3; index++) {
      await seedQuestion(
        tester,
        dependencies,
        categoryId: categoryA,
        text: '英语未掌握 $index',
        createdAt: 1000 + index,
      );
    }
    await seedQuestion(
      tester,
      dependencies,
      categoryId: categoryA,
      text: '英语已掌握 1',
      createdAt: 2000,
      mastered: true,
    );
    await seedQuestion(
      tester,
      dependencies,
      categoryId: categoryB,
      text: '高数未掌握 1',
      createdAt: 3000,
    );

    await openCategory(tester, categoryA);
    expect(find.text('未掌握 3'), findsOneWidget);
    expect(find.text('已掌握 1'), findsOneWidget);
    expect(find.text('英语未掌握 1'), findsOneWidget);
    expect(find.text('英语已掌握 1'), findsNothing, reason: '默认只显示未掌握');

    await tester.tap(find.byKey(const ValueKey<String>('filter-mastered')));
    await tester.pumpAndSettle();
    expect(find.text('英语已掌握 1'), findsOneWidget);
    expect(find.text('英语未掌握 1'), findsNothing);

    await tester.tap(find.byKey(const ValueKey<String>('filter-unmastered')));
    await tester.pumpAndSettle();
    expect(find.text('英语未掌握 1'), findsOneWidget);

    await goBack(tester);
    await tester.tap(find.byKey(ValueKey<String>('wrong-category-$categoryB')));
    await tester.pumpAndSettle();
    expect(find.text('未掌握 1'), findsOneWidget);
    expect(find.text('已掌握 0'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('filter-mastered')));
    await tester.pumpAndSettle();
    expect(find.text('还没有标记为已掌握的题目'), findsOneWidget);
    expect(find.text('已掌握 0'), findsOneWidget, reason: '空态时胶囊不消失');
  });

  testWidgets('AC-03 无未掌握题时「开始复习」置灰不可点，有则可点并进入复习页', (
    WidgetTester tester,
  ) async {
    final AppDependencies dependencies = await pumpApp(tester);
    final int allMastered = await seedCategory(tester, dependencies, '全掌握');
    final int hasUnmastered = await seedCategory(tester, dependencies, '有未掌握');
    await seedQuestion(
      tester,
      dependencies,
      categoryId: allMastered,
      text: '都会了',
      createdAt: 1000,
      mastered: true,
    );
    await seedQuestion(
      tester,
      dependencies,
      categoryId: hasUnmastered,
      text: '还不会',
      createdAt: 2000,
    );

    await openCategory(tester, allMastered);
    final Text disabledLabel = tester.widget<Text>(
      find.descendant(
        of: find.byKey(const ValueKey<String>('review-entry')),
        matching: find.text('开始复习'),
      ),
    );
    expect(disabledLabel.style?.color, AppColors.textTertiary);
    await tester.tap(find.byKey(const ValueKey<String>('review-entry')));
    await tester.pumpAndSettle();
    expect(find.text('第 1 / 1'), findsNothing, reason: '置灰时点击不进入复习');

    await goBack(tester);
    await tester.tap(
      find.byKey(ValueKey<String>('wrong-category-$hasUnmastered')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('review-entry')));
    await tester.pumpAndSettle();
    expect(find.text('第 1 / 1'), findsOneWidget);
  });

  testWidgets('AC-04/AC-05 复习范围只含当前分类未掌握题，按收录时间升序且先不显示答案', (
    WidgetTester tester,
  ) async {
    final AppDependencies dependencies = await pumpApp(tester);
    final int categoryA = await seedCategory(tester, dependencies, '考研英语');
    final int categoryB = await seedCategory(tester, dependencies, '高数');
    await seedQuestion(
      tester,
      dependencies,
      categoryId: categoryA,
      text: '最早的题',
      createdAt: 1000,
    );
    await seedQuestion(
      tester,
      dependencies,
      categoryId: categoryA,
      text: '中间的题',
      createdAt: 2000,
    );
    await seedQuestion(
      tester,
      dependencies,
      categoryId: categoryA,
      text: '最晚的题',
      createdAt: 3000,
    );
    await seedQuestion(
      tester,
      dependencies,
      categoryId: categoryA,
      text: '已掌握的题',
      createdAt: 500,
      mastered: true,
    );
    await seedQuestion(
      tester,
      dependencies,
      categoryId: categoryB,
      text: '别的分类的题',
      createdAt: 400,
    );

    await openCategory(tester, categoryA);
    await tester.tap(find.byKey(const ValueKey<String>('review-entry')));
    await tester.pumpAndSettle();

    expect(find.text('第 1 / 3'), findsOneWidget);
    expect(find.text('最早的题'), findsOneWidget);
    expect(find.text('答案'), findsNothing);
    expect(find.text('知识点'), findsNothing);
    expect(find.text('已掌握的题'), findsNothing);

    await tester.tap(find.byKey(const ValueKey<String>('review-reveal')));
    await tester.pumpAndSettle();
    expect(find.text('答案正文'), findsOneWidget);
    expect(find.text('知识点正文'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('review-forgot')));
    await tester.pumpAndSettle();
    expect(find.text('第 2 / 3'), findsOneWidget);
    expect(find.text('中间的题'), findsOneWidget);
  });

  testWidgets('AC-06 记住了写 mastered 与 mastered_at 并进入下一题', (
    WidgetTester tester,
  ) async {
    final AppDependencies dependencies = await pumpApp(tester);
    final int category = await seedCategory(tester, dependencies, '考研英语');
    final int first = await seedQuestion(
      tester,
      dependencies,
      categoryId: category,
      text: '第一题',
      createdAt: 1000,
    );
    await seedQuestion(
      tester,
      dependencies,
      categoryId: category,
      text: '第二题',
      createdAt: 2000,
    );

    await openCategory(tester, category);
    await tester.tap(find.byKey(const ValueKey<String>('review-entry')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('review-reveal')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('review-remember')));
    await tester.pumpAndSettle();

    final Map<String, Object?> row = await readQuestion(
      tester,
      dependencies,
      first,
    );
    expect(row['mastered'], 1);
    expect(row['mastered_at'], isNotNull);
    expect(find.text('第 2 / 2'), findsOneWidget);
  });

  testWidgets('AC-07 还没记住时 mastered 与 mastered_at 都不变并进入下一题', (
    WidgetTester tester,
  ) async {
    final AppDependencies dependencies = await pumpApp(tester);
    final int category = await seedCategory(tester, dependencies, '考研英语');
    final int first = await seedQuestion(
      tester,
      dependencies,
      categoryId: category,
      text: '第一题',
      createdAt: 1000,
    );
    await seedQuestion(
      tester,
      dependencies,
      categoryId: category,
      text: '第二题',
      createdAt: 2000,
    );

    await openCategory(tester, category);
    await tester.tap(find.byKey(const ValueKey<String>('review-entry')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('review-reveal')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('review-forgot')));
    await tester.pumpAndSettle();

    final Map<String, Object?> row = await readQuestion(
      tester,
      dependencies,
      first,
    );
    expect(row['mastered'], 0);
    expect(row['mastered_at'], isNull);
    expect(find.text('第 2 / 2'), findsOneWidget);
  });

  testWidgets('AC-08 最后一题评价后显示完成页统计', (WidgetTester tester) async {
    final AppDependencies dependencies = await pumpApp(tester);
    final int category = await seedCategory(tester, dependencies, '考研英语');
    await seedQuestion(
      tester,
      dependencies,
      categoryId: category,
      text: '第一题',
      createdAt: 1000,
    );
    await seedQuestion(
      tester,
      dependencies,
      categoryId: category,
      text: '第二题',
      createdAt: 2000,
    );

    await openCategory(tester, category);
    await tester.tap(find.byKey(const ValueKey<String>('review-entry')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey<String>('review-reveal')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('review-remember')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('review-reveal')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('review-forgot')));
    await tester.pumpAndSettle();

    expect(find.text('复习完成'), findsOneWidget);
    expect(find.text('本次共 2 题'), findsOneWidget);
    expect(find.text('记住 1 · 没记住 1'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('review-done')));
    await tester.pumpAndSettle();
    expect(find.text('未掌握 1'), findsOneWidget);
    expect(find.text('已掌握 1'), findsOneWidget);
  });

  testWidgets('AC-09 中途退出：已评价保留、未评价不变', (WidgetTester tester) async {
    final AppDependencies dependencies = await pumpApp(tester);
    final int category = await seedCategory(tester, dependencies, '考研英语');
    final int first = await seedQuestion(
      tester,
      dependencies,
      categoryId: category,
      text: '第一题',
      createdAt: 1000,
    );
    final int second = await seedQuestion(
      tester,
      dependencies,
      categoryId: category,
      text: '第二题',
      createdAt: 2000,
    );
    await seedQuestion(
      tester,
      dependencies,
      categoryId: category,
      text: '第三题',
      createdAt: 3000,
    );

    await openCategory(tester, category);
    await tester.tap(find.byKey(const ValueKey<String>('review-entry')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('review-reveal')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('review-remember')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('review-exit')));
    await tester.pumpAndSettle();

    expect(find.text('未掌握 2'), findsOneWidget);
    expect(find.text('已掌握 1'), findsOneWidget);
    expect((await readQuestion(tester, dependencies, first))['mastered'], 1);
    expect((await readQuestion(tester, dependencies, second))['mastered'], 0);
    expect(
      (await readQuestion(tester, dependencies, second))['mastered_at'],
      isNull,
    );
  });

  testWidgets('全部掌握后列表未掌握为空且入口置灰', (WidgetTester tester) async {
    final AppDependencies dependencies = await pumpApp(tester);
    final int category = await seedCategory(tester, dependencies, '考研英语');
    await seedQuestion(
      tester,
      dependencies,
      categoryId: category,
      text: '唯一一题',
      createdAt: 1000,
    );

    await openCategory(tester, category);
    await tester.tap(find.byKey(const ValueKey<String>('review-entry')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('review-reveal')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('review-remember')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('review-done')));
    await tester.pumpAndSettle();

    expect(find.text('未掌握 0'), findsOneWidget);
    expect(find.text('已掌握 1'), findsOneWidget);
    expect(find.text('这个分类暂时没有未掌握的题目'), findsOneWidget);
    final Text label = tester.widget<Text>(
      find.descendant(
        of: find.byKey(const ValueKey<String>('review-entry')),
        matching: find.text('开始复习'),
      ),
    );
    expect(label.style?.color, AppColors.textTertiary);
  });

  testWidgets('AC-10 复习全程不写打卡、不入离线队列、不调用 AI', (
    WidgetTester tester,
  ) async {
    final ScriptedAiClient aiClient = ScriptedAiClient();
    final AppDependencies dependencies = await pumpApp(
      tester,
      aiClient: aiClient,
    );
    final int category = await seedCategory(tester, dependencies, '考研英语');
    await seedQuestion(
      tester,
      dependencies,
      categoryId: category,
      text: '第一题',
      createdAt: 1000,
    );
    await seedQuestion(
      tester,
      dependencies,
      categoryId: category,
      text: '第二题',
      createdAt: 2000,
    );

    await openCategory(tester, category);
    await tester.tap(find.byKey(const ValueKey<String>('review-entry')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('review-reveal')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('review-remember')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('review-reveal')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('review-forgot')));
    await tester.pumpAndSettle();

    expect(await countRows(tester, dependencies, 'checkin_records'), 0);
    expect(await countRows(tester, dependencies, 'pending_submissions'), 0);
    expect(aiClient.qaCalls, 0);
    expect(aiClient.calls, 0);
  });

  testWidgets('AC-11 移动到其他分类后列表与详情同步更新', (WidgetTester tester) async {
    final AppDependencies dependencies = await pumpApp(tester);
    final int from = await seedCategory(tester, dependencies, '考研英语');
    final int to = await seedCategory(tester, dependencies, '高数');
    final int question = await seedQuestion(
      tester,
      dependencies,
      categoryId: from,
      text: '要移动的题',
      createdAt: 1000,
    );

    await openCategory(tester, from);
    await openQuestion(tester, question);
    await openMoreActions(tester);
    await tester.tap(find.byKey(const ValueKey<String>('action-move')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey<String>('move-category-$to')));
    await tester.pumpAndSettle();

    expect(
      (await readQuestion(tester, dependencies, question))['category_id'],
      to,
    );

    await goBack(tester);
    expect(find.text('这个分类暂时没有未掌握的题目'), findsOneWidget);

    await goBack(tester);
    await tester.tap(find.byKey(ValueKey<String>('wrong-category-$to')));
    await tester.pumpAndSettle();
    expect(find.text('要移动的题'), findsOneWidget);
  });

  testWidgets('AC-11 无其他分类时移动弹层只显示新建区', (WidgetTester tester) async {
    final AppDependencies dependencies = await pumpApp(tester);
    final int only = await seedCategory(tester, dependencies, '唯一分类');
    final int question = await seedQuestion(
      tester,
      dependencies,
      categoryId: only,
      text: '唯一的题',
      createdAt: 1000,
    );

    await openCategory(tester, only);
    await openQuestion(tester, question);
    await openMoreActions(tester);
    await tester.tap(find.byKey(const ValueKey<String>('action-move')));
    await tester.pumpAndSettle();

    expect(find.text('新建并移动'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('move-create-name')), findsOneWidget);
    expect(find.byKey(ValueKey<String>('move-category-$only')), findsNothing);
  });

  testWidgets('AC-12 详情页标记与取消已掌握立即生效，列表数量同步', (
    WidgetTester tester,
  ) async {
    final AppDependencies dependencies = await pumpApp(tester);
    final int category = await seedCategory(tester, dependencies, '考研英语');
    final int question = await seedQuestion(
      tester,
      dependencies,
      categoryId: category,
      text: '要标记的题',
      createdAt: 1000,
    );

    await openCategory(tester, category);
    await openQuestion(tester, question);
    await openMoreActions(tester);
    await tester.tap(
      find.byKey(const ValueKey<String>('action-toggle-mastered')),
    );
    await tester.pumpAndSettle();
    expect(
      (await readQuestion(tester, dependencies, question))['mastered'],
      1,
    );

    await goBack(tester);
    expect(find.text('未掌握 0'), findsOneWidget);
    expect(find.text('已掌握 1'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('filter-mastered')));
    await tester.pumpAndSettle();
    await openQuestion(tester, question);
    await openMoreActions(tester);
    expect(find.text('取消已掌握'), findsOneWidget);
    await tester.tap(
      find.byKey(const ValueKey<String>('action-toggle-mastered')),
    );
    await tester.pumpAndSettle();
    expect(
      (await readQuestion(tester, dependencies, question))['mastered'],
      0,
    );
  });

  testWidgets('AC-13 删除需二次确认，取消不变，确认后删除并返回列表', (
    WidgetTester tester,
  ) async {
    final AppDependencies dependencies = await pumpApp(tester);
    final int category = await seedCategory(tester, dependencies, '考研英语');
    final int question = await seedQuestion(
      tester,
      dependencies,
      categoryId: category,
      text: '要删除的题',
      createdAt: 1000,
    );

    await openCategory(tester, category);
    await openQuestion(tester, question);
    await openMoreActions(tester);
    await tester.tap(find.byKey(const ValueKey<String>('action-delete')));
    await tester.pumpAndSettle();
    expect(find.textContaining('不可恢复'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('delete-cancel')));
    await tester.pumpAndSettle();
    expect(await countRows(tester, dependencies, 'wrong_questions'), 1);

    await openMoreActions(tester);
    await tester.tap(find.byKey(const ValueKey<String>('action-delete')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('delete-confirm')));
    await tester.pumpAndSettle();

    expect(await countRows(tester, dependencies, 'wrong_questions'), 0);
    expect(find.text('未掌握 0'), findsOneWidget, reason: '确认后回到题目列表');

    await goBack(tester);
    expect(find.text('考研英语'), findsOneWidget, reason: '删除只删题目，分类保留');
  });

  testWidgets('P-07 小屏 320 宽：顶栏「退出」与进度不重叠且各自完整可见', (
    WidgetTester tester,
  ) async {
    final AppDependencies dependencies = await pumpApp(
      tester,
      physicalSize: const Size(320 * 3, 568 * 3),
    );
    final int category = await seedCategory(tester, dependencies, '考研英语');
    await seedQuestion(
      tester,
      dependencies,
      categoryId: category,
      text: '第一题',
      createdAt: 1000,
    );
    await seedQuestion(
      tester,
      dependencies,
      categoryId: category,
      text: '第二题',
      createdAt: 2000,
    );

    await openCategory(tester, category);
    await tester.tap(find.byKey(const ValueKey<String>('review-entry')));
    await tester.pumpAndSettle();

    void expectNoOverlap(String where) {
      final Rect exit = tester.getRect(
        find.byKey(const ValueKey<String>('review-exit')),
      );
      final Rect progress = tester.getRect(
        find.byKey(const ValueKey<String>('review-progress')),
      );
      expect(exit.overlaps(progress), isFalse, reason: where);
      expect(
        progress.left,
        greaterThanOrEqualTo(exit.right),
        reason: '$where：进度不得压到「退出」',
      );
      expect(progress.right, lessThanOrEqualTo(320), reason: '$where：进度不得出屏');
      expect(find.text('退出'), findsOneWidget);
      expect(find.text('第 1 / 2'), findsOneWidget);
    }

    expectNoOverlap('题干态');

    await tester.tap(find.byKey(const ValueKey<String>('review-reveal')));
    await tester.pumpAndSettle();
    expectNoOverlap('答案态');
  });
}
