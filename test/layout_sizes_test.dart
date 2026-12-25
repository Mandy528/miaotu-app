import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:miaotu/app/app_dependencies.dart';
import 'package:miaotu/core/ui/app_toast.dart';
import 'package:miaotu/core/utils/date_format.dart';
import 'package:miaotu/features/qa/presentation/qa_page.dart';
import 'package:miaotu/features/qa/presentation/widgets/qa_message_bubble.dart';
import 'package:sqflite/sqflite.dart';

import 'support/test_app.dart';
import 'support/ui_actions.dart';

/// AC-12/AC-13：两种 Android 屏幕尺寸下过一遍主要页面，加载表现不遮挡输入栏。

Finder get qaInput => find.byKey(const ValueKey<String>('qa-input'));
Finder get qaSend => find.byKey(const ValueKey<String>('qa-send'));

Future<int> insertCategory(
  WidgetTester tester,
  AppDependencies dependencies,
) async {
  final int? id = await tester.runAsync(() async {
    final Database database = await dependencies.database.open();
    return database.insert('categories', <String, Object?>{
      'name': '考研英语',
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
  });
  return id ?? -1;
}

Future<void> insertQuestion(
  WidgetTester tester,
  AppDependencies dependencies,
  int categoryId,
) async {
  await tester.runAsync(() async {
    final Database database = await dependencies.database.open();
    await database.insert('wrong_questions', <String, Object?>{
      'category_id': categoryId,
      'question_text':
          'The author suggests that the policy should be reconsidered by the '
          'committee, and the underlined sentence implies a passive voice that '
          'must be translated carefully without losing the agent.',
      'answer': '答案内容',
      'knowledge_points': '知识点 A · 知识点 B',
      'similar_examples': '相似例题内容',
      'pitfalls': '踩坑内容',
      'should_save': 1,
      'source_type': 'text',
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
  });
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

/// 每次推进后都确认没有布局异常（溢出、遮挡会以异常形式暴露）。
Future<void> expectNoLayoutError(WidgetTester tester, String where) async {
  expect(tester.takeException(), isNull, reason: where);
}

void main() {
  const Map<String, Size> screens = <String, Size>{
    '小屏 320×568': Size(320 * 3, 568 * 3),
    '常规屏 390×844': Size(390 * 3, 844 * 3),
  };

  for (final MapEntry<String, Size> screen in screens.entries) {
    testWidgets('AC-12/AC-13 ${screen.key}：主要页面与加载表现', (
      WidgetTester tester,
    ) async {
      final AppDependencies dependencies = await pumpApp(
        tester,
        physicalSize: screen.value,
      );
      await expectNoLayoutError(tester, '启动');

      // 首页
      expect(find.text('今日任务'), findsOneWidget);
      expect(find.text('生成计划'), findsOneWidget);
      await expectNoLayoutError(tester, '首页');

      // 答疑：空态 + 提问 + 解答中不遮挡输入栏
      await tapTab(tester, '答疑');
      expect(find.text('有什么不会的，直接问我'), findsOneWidget);
      await expectNoLayoutError(tester, '答疑空态');

      await tester.enterText(qaInput, '这道题怎么做');
      await tester.pump();
      await tester.tap(qaSend);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      expect(find.byType(QaPendingBubble), findsOneWidget);
      expect(
        tester.getBottomLeft(find.byType(QaPendingBubble)).dy,
        lessThanOrEqualTo(tester.getTopLeft(qaInput).dy),
        reason: '解答中气泡不得遮挡输入栏',
      );
      await expectNoLayoutError(tester, '答疑解答中');

      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('录入错题库'), findsOneWidget);
      await expectNoLayoutError(tester, '答疑回答卡');

      // Toast 在带输入栏页面位于输入栏上方 16（DESIGN 6.12）。
      final ProviderContainer container = ProviderScope.containerOf(
        tester.element(find.byType(QaPage)),
        listen: false,
      );
      container.read(toastControllerProvider.notifier).show('提示位置核对');
      await tester.pump();
      expect(
        tester.getBottomLeft(find.text('提示位置核对')).dy,
        lessThanOrEqualTo(tester.getTopLeft(qaInput).dy),
      );
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();

      // 计划：空态 → 输入页
      await tapTab(tester, '计划');
      expect(find.text('还没有学习计划'), findsOneWidget);
      await expectNoLayoutError(tester, '计划空态');

      await tester.tap(find.text('生成计划'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('考试内容'), findsOneWidget);
      expect(find.text('计划周期'), findsOneWidget);
      await expectNoLayoutError(tester, '计划输入页');

      await tester.enterText(planExamField(), '考研英语一');
      await tester.tap(find.byKey(const ValueKey<String>('plan-period-row')));
      await tester.pumpAndSettle();
      await expectNoLayoutError(tester, '区间日历弹层');
      await tapRangeDay(tester, DateTime.now());
      await tapRangeDay(tester, DateTime.now().add(const Duration(days: 10)));
      await tester.tap(
        find.byKey(const ValueKey<String>('range-picker-confirm')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('生成计划'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('正在生成你的计划'), findsOneWidget);
      await expectNoLayoutError(tester, '生成中');
      await tester.pumpAndSettle();
      expect(find.text('预览计划'), findsOneWidget);
      await expectNoLayoutError(tester, '预览页');
      await tester.tap(find.text('采纳计划'));
      await tester.pumpAndSettle();
      expect(find.textContaining('项已完成'), findsOneWidget);
      await expectNoLayoutError(tester, '计划首页');

      // 错题库：列表与详情
      final int categoryId = await insertCategory(tester, dependencies);
      await insertQuestion(tester, dependencies, categoryId);
      await tapTab(tester, '错题库');
      await tester.pump();
      expect(find.text('考研英语'), findsOneWidget);
      await expectNoLayoutError(tester, '错题库列表');

      await tester.tap(
        find.byKey(ValueKey<String>('wrong-category-$categoryId')),
      );
      await tester.pumpAndSettle();
      await expectNoLayoutError(tester, '题目列表');
      await tester.tap(find.textContaining('The author suggests'));
      await tester.pumpAndSettle();
      expect(find.text('题目详情'), findsOneWidget);
      await expectNoLayoutError(tester, '题目详情');

      // 我的
      await tester.tap(find.byIcon(LucideIcons.arrowLeft));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(LucideIcons.arrowLeft));
      await tester.pumpAndSettle();
      await tapTab(tester, '我的');
      expect(find.text('AI 配置'), findsOneWidget);
      await expectNoLayoutError(tester, '我的');
      await openAiConfigPage(tester);
      await expectNoLayoutError(tester, 'AI 配置');
      await leaveAiConfigPage(tester);
    });
  }
}
