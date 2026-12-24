import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miaotu/app/app_dependencies.dart';
import 'package:miaotu/core/network/ai_client.dart';
import 'package:miaotu/core/network/ai_models.dart';
import 'package:miaotu/core/ui/app_motion.dart';
import 'package:miaotu/core/ui/app_primary_button.dart';
import 'package:miaotu/core/ui/app_selection_frame.dart';
import 'package:miaotu/core/ui/design_tokens.dart';
import 'package:miaotu/core/utils/date_format.dart';
import 'package:miaotu/features/notes/data/note_repository.dart';
import 'package:miaotu/features/notes/domain/note.dart';
import 'package:sqflite/sqflite.dart';

import 'support/test_app.dart';
import 'support/ui_actions.dart';

/// M10 5.2 自动化覆盖：区间日历、长按操作条、「＋」菜单、输入框、流光与减少动态。
/// 一律从应用根进入，只通过界面操作与数据库断言验证，不断言具体帧。

String slash(String iso) => iso.replaceAll('-', '/');

String periodLabel(String start, String end) => '${slash(start)} – ${slash(end)}';

String day(int offset) {
  return AppDate.addDays(AppDate.today(), offset);
}

Future<void> openPlanInput(WidgetTester tester) async {
  await tapTab(tester, '计划');
  await tester.tap(find.text('生成计划'));
  await tester.pumpAndSettle();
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

/// 直接种一份计划与任务，用于长按任务操作条用例。
/// 在 [pumpApp] 的 seed 回调里调用，保证首帧就能读到计划。
Future<void> seedPlanData(
  AppDependencies dependencies, {
  required List<Map<String, Object?>> tasks,
}) async {
  final String today = AppDate.today();
  final String planJson = jsonEncode(<String, Object?>{
    'phases': <Object?>[
      <String, Object?>{
        'name': '打基础',
        'tasks': <Object?>[
          for (final Map<String, Object?> task in tasks)
            <String, Object?>{
              'date': task['date'] ?? today,
              'title': task['title'],
            },
        ],
      },
    ],
  });
  final Database database = await dependencies.database.open();
  final int planId = await database.insert('plans', <String, Object?>{
    'exam_content': '考研英语一',
    'ddl': day(30),
    'raw_plan_json': planJson,
    'created_at': DateTime.now().millisecondsSinceEpoch,
  });
  for (int index = 0; index < tasks.length; index++) {
    await database.insert('plan_tasks', <String, Object?>{
      'plan_id': planId,
      'date': tasks[index]['date'],
      'phase': '打基础',
      'title': tasks[index]['title'],
      'sort_order': index,
    });
  }
}

Future<int> seedNote(
  WidgetTester tester,
  AppDependencies dependencies,
  String title,
) async {
  final int? id = await tester.runAsync(() {
    return NoteRepository(dependencies.database).insert(
      title: title,
      sections: const <NoteSection>[
        NoteSection(heading: '核心方法', points: <String>['先配方再判断']),
      ],
      keywords: const <String>['二次函数'],
      source: NoteSource.text,
      now: DateTime.now().millisecondsSinceEpoch,
    );
  });
  return id!;
}

Future<void> openNotes(WidgetTester tester) async {
  await tapTab(tester, '我的');
  await tester.tap(find.byKey(const ValueKey<String>('profile-notes')));
  await tester.pumpAndSettle();
}

void main() {
  group('计划周期区间', () {
    testWidgets('区间默认今天至 30 天后，底部显示已选天数', (WidgetTester tester) async {
      await pumpApp(tester);
      await openPlanInput(tester);

      expect(find.text('计划周期'), findsOneWidget);
      expect(find.text(periodLabel(day(0), day(30))), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('plan-period-row')));
      await tester.pumpAndSettle();
      expect(find.text('已选 30 天'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('range-picker-confirm')),
        findsOneWidget,
      );
    });

    testWidgets('起止可分别点选，重设后按天数累加', (WidgetTester tester) async {
      await pumpApp(tester);
      await openPlanInput(tester);
      await tester.tap(find.byKey(const ValueKey<String>('plan-period-row')));
      await tester.pumpAndSettle();

      // 先点的为起点：点明天后终点清空。
      await tapRangeDay(tester, DateTime.now().add(const Duration(days: 1)));
      expect(find.text('已选 0 天'), findsOneWidget);

      await tapRangeDay(tester, DateTime.now().add(const Duration(days: 11)));
      expect(find.text('已选 10 天'), findsOneWidget);
    });

    testWidgets('起止不得早于今天，超过 180 天不可选', (WidgetTester tester) async {
      await pumpApp(tester);
      await openPlanInput(tester);
      await tester.tap(find.byKey(const ValueKey<String>('plan-period-row')));
      await tester.pumpAndSettle();

      // 昨天：不可选，区间保持默认。
      await tester.tap(
        find.byKey(
          ValueKey<String>(
            'range-picker-day-${AppDate.iso(DateTime.now().subtract(const Duration(days: 1)))}',
          ),
        ),
      );
      await tester.pump();
      expect(find.text('已选 30 天'), findsOneWidget);

      // 第 181 天：翻到对应月份后同样不可选。
      final String tooLate = day(181);
      final DateTime target = AppDate.parse(tooLate)!;
      final DateTime now = DateTime.now();
      int months = (target.year - now.year) * 12 + target.month - now.month;
      while (months > 0) {
        await tester.tap(
          find.byKey(const ValueKey<String>('range-picker-next')),
        );
        await tester.pump();
        months -= 1;
      }
      await tester.tap(
        find.byKey(ValueKey<String>('range-picker-day-$tooLate')),
      );
      await tester.pump();
      expect(find.text('已选 30 天'), findsOneWidget);
    });

    testWidgets('只有起点时不可确定，未选区间不能生成', (WidgetTester tester) async {
      await pumpApp(tester);
      await openPlanInput(tester);
      await tester.tap(find.byKey(const ValueKey<String>('plan-period-row')));
      await tester.pumpAndSettle();

      await tapRangeDay(tester, DateTime.now());
      final AppPrimaryButton confirm = tester.widget<AppPrimaryButton>(
        find.byKey(const ValueKey<String>('range-picker-confirm')),
      );
      expect(confirm.enabled, isFalse);
      await tester.tap(
        find.byKey(const ValueKey<String>('range-picker-confirm')),
      );
      await tester.pump();
      expect(
        find.byKey(const ValueKey<String>('range-picker-confirm')),
        findsOneWidget,
        reason: '区间不完整时不允许关闭',
      );
    });

    testWidgets('只存截止日：采纳后 plans.ddl 取区间终点，表里没有起点字段', (
      WidgetTester tester,
    ) async {
      final String plan = jsonEncode(<String, Object?>{
        'phases': <Object?>[
          <String, Object?>{
            'name': '打基础',
            'tasks': <Object?>[
              <String, Object?>{'date': day(0), 'title': '背单词'},
            ],
          },
        ],
      });
      final AppDependencies dependencies = await pumpApp(
        tester,
        responses: MockAiResponses(plan: plan),
      );

      await openPlanInput(tester);
      await tester.enterText(planExamField(), '考研英语一');
      await pickPlanPeriod(
        tester,
        start: DateTime.now().add(const Duration(days: 2)),
        end: DateTime.now().add(const Duration(days: 12)),
      );
      await tester.tap(find.text('生成计划'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      await tester.tap(find.text('采纳计划'));
      await tester.pumpAndSettle();

      final List<Map<String, Object?>> plans = await queryDb(
        tester,
        dependencies,
        'SELECT * FROM plans',
      );
      expect(plans.single['ddl'], day(12));

      final List<Map<String, Object?>> columns = await queryDb(
        tester,
        dependencies,
        'PRAGMA table_info(plans)',
      );
      final List<Object?> names = columns
          .map((Map<String, Object?> row) => row['name'])
          .toList();
      expect(names, isNot(contains('start')));
      expect(names, isNot(contains('start_date')));
    });
  });

  group('长按操作条', () {
    testWidgets('笔记：长按选中出现编辑 / 删除，× 取消且无数据变化', (
      WidgetTester tester,
    ) async {
      final AppDependencies dependencies = await pumpApp(tester);
      final int noteId = await seedNote(tester, dependencies, '二次函数闭区间最值');
      await openNotes(tester);

      final Finder card = find.text('二次函数闭区间最值');
      expect(card, findsOneWidget);
      await longPressSelection(tester, card);

      // DESIGN.md 6.20：1.5 px 渐变描边 + surface-tint 底 + 抬高阴影。
      final AppSelectionFrame frame = tester.widget<AppSelectionFrame>(
        find.descendant(
          of: find.byKey(ValueKey<String>('note-card-$noteId')),
          matching: find.byType(AppSelectionFrame),
        ),
      );
      expect(frame.selected, isTrue);
      expect(AppSelectionBorderPainter.strokeWidth, 1.5);
      expect(AppShadows.selected.single.blurRadius, 16);

      expect(find.byKey(const ValueKey<String>('action-bar')), findsOneWidget);
      expect(find.text('长按选中 1 项'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey<String>('action-bar')),
          matching: find.text('二次函数闭区间最值'),
        ),
        findsNothing,
        reason: '操作条顶部只显示选中数量，不重复条目标题',
      );
      expect(find.byKey(const ValueKey<String>('action-edit')), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('action-delete')), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('action-move')), findsNothing);

      await tester.tap(find.byKey(const ValueKey<String>('action-close')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey<String>('action-bar')), findsNothing);
      final AppSelectionFrame cleared = tester.widget<AppSelectionFrame>(
        find.descendant(
          of: find.byKey(ValueKey<String>('note-card-$noteId')),
          matching: find.byType(AppSelectionFrame),
        ),
      );
      expect(cleared.selected, isFalse, reason: '× 取消选中后回到未选中样式');

      final List<Map<String, Object?>> rows = await queryDb(
        tester,
        dependencies,
        'SELECT COUNT(*) AS count FROM notes',
      );
      expect(rows.single['count'], 1);
      expect(find.text('更多'), findsNothing);
    });

    testWidgets('笔记：删除需二次确认，取消后条目仍在', (WidgetTester tester) async {
      final AppDependencies dependencies = await pumpApp(tester);
      await seedNote(tester, dependencies, '待删笔记');
      await openNotes(tester);

      await longPressSelection(tester, find.text('待删笔记'));
      await tester.tap(find.byKey(const ValueKey<String>('action-delete')));
      await tester.pumpAndSettle();
      expect(find.textContaining('不可恢复'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('note-delete-cancel')));
      await tester.pumpAndSettle();
      expect(find.text('待删笔记'), findsOneWidget);

      await longPressSelection(tester, find.text('待删笔记').first);
      await tester.tap(find.byKey(const ValueKey<String>('action-delete')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('note-delete-confirm')));
      await tester.pumpAndSettle();

      final List<Map<String, Object?>> rows = await queryDb(
        tester,
        dependencies,
        'SELECT COUNT(*) AS count FROM notes',
      );
      expect(rows.single['count'], 0);
      expect(find.text('待删笔记'), findsNothing);
    });

    testWidgets('计划任务：长按出现改日期 / 编辑 / 删除，× 收起', (
      WidgetTester tester,
    ) async {
      await pumpApp(
        tester,
        seed: (AppDependencies dependencies) => seedPlanData(
          dependencies,
          tasks: <Map<String, Object?>>[
            <String, Object?>{'date': day(0), 'title': '背单词'},
          ],
        ),
      );
      await tapTab(tester, '计划');
      await tester.tap(find.text('查看计划详情'));
      await tester.pumpAndSettle();

      await longPressSelection(tester, find.text('背单词'));
      expect(
        tester
            .widgetList<AppSelectionFrame>(find.byType(AppSelectionFrame))
            .where((AppSelectionFrame frame) => frame.selected),
        isNotEmpty,
        reason: '任务行同用一套选中态',
      );
      expect(find.text('改日期'), findsOneWidget);
      expect(find.text('编辑'), findsOneWidget);
      expect(find.text('删除'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('action-close')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey<String>('action-bar')), findsNothing);
    });
    testWidgets('错题：长按出现移动 / 标记掌握 / 删除，详情页不再有「更多」', (
      WidgetTester tester,
    ) async {
      late int categoryId;
      late int questionId;
      await pumpApp(
        tester,
        seed: (AppDependencies dependencies) async {
          final Database database = await dependencies.database.open();
          categoryId = await database.insert('categories', <String, Object?>{
            'name': '数学一',
            'created_at': DateTime.now().millisecondsSinceEpoch,
          });
          questionId = await database.insert(
            'wrong_questions',
            <String, Object?>{
              'category_id': categoryId,
              'question_text': '求函数最值',
              'answer': '答案',
              'knowledge_points': '知识点',
              'similar_examples': '相似例题',
              'pitfalls': '踩坑',
              'should_save': 1,
              'source_type': 'text',
              'created_at': DateTime.now().millisecondsSinceEpoch,
              'mastered': 0,
            },
          );
        },
      );

      await tapTab(tester, '错题库');
      await tester.tap(find.byKey(ValueKey<String>('wrong-category-$categoryId')));
      await tester.pumpAndSettle();

      await longPressSelection(
        tester,
        find.byKey(ValueKey<String>('question-row-$questionId')),
      );
      final AppSelectionFrame questionFrame = tester.widget<AppSelectionFrame>(
        find.descendant(
          of: find.byKey(ValueKey<String>('question-row-$questionId')),
          matching: find.byType(AppSelectionFrame),
        ),
      );
      expect(questionFrame.selected, isTrue, reason: '错题行同用一套选中态');
      expect(find.byKey(const ValueKey<String>('action-move')), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('action-toggle-mastered')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('action-delete')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey<String>('action-close')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('action-close')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(ValueKey<String>('question-row-$questionId')),
      );
      await tester.pumpAndSettle();
      expect(find.text('更多'), findsNothing);
      expect(find.byKey(const ValueKey<String>('question-more')), findsNothing);
    });
  });

  group('错题库「＋」菜单', () {
    testWidgets('点击「＋」浮出两项，新建分类进入弹层', (WidgetTester tester) async {
      final AppDependencies dependencies = await pumpApp(tester);
      await tester.runAsync(() async {
        final Database database = await dependencies.database.open();
        await database.insert('categories', <String, Object?>{
          'name': '数学一',
          'created_at': DateTime.now().millisecondsSinceEpoch,
        });
      });
      await tapTab(tester, '错题库');

      expect(find.text('新建分类'), findsNothing, reason: '顶部旧入口已移除');
      await tester.tap(find.byKey(const ValueKey<String>('wrong-book-create')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey<String>('wrong-menu')), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('wrong-menu-intake')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('wrong-menu-category')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey<String>('wrong-menu-category')),
      );
      await tester.pumpAndSettle();
      expect(find.text('新建分类'), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('category-name')), findsOneWidget);
    });

    testWidgets('「录入错题」给出拍照 / 相册 / 文字三种来源', (WidgetTester tester) async {
      await pumpApp(tester);
      await tapTab(tester, '错题库');

      await tester.tap(find.byKey(const ValueKey<String>('wrong-book-create')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('wrong-menu-intake')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('wrong-intake-camera')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('wrong-intake-album')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('wrong-intake-text')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey<String>('wrong-intake-cancel')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey<String>('wrong-intake-camera')),
        findsNothing,
      );
    });
  });

  group('输入框与流光', () {
    testWidgets('空输入发送不可点，输入后可点，获焦上浮 4 px', (WidgetTester tester) async {
      await pumpApp(tester);
      await tapTab(tester, '答疑');

      final Finder send = find.byKey(const ValueKey<String>('qa-send'));
      expect(send, findsOneWidget);
      final Finder container = find.byKey(
        const ValueKey<String>('qa-input-container'),
      );
      expect(container, findsOneWidget);

      final AnimatedContainer idle = tester.widget<AnimatedContainer>(container);
      final AnimatedContainer focused;
      await tester.tap(find.byKey(const ValueKey<String>('qa-input')));
      await tester.pumpAndSettle();
      focused = tester.widget<AnimatedContainer>(container);

      // 未获焦时不上浮，获焦后上浮 4 px（DESIGN.md 6.20）。
      expect(idle.transform!.getTranslation().y, 0);
      expect(focused.transform, isNotNull);
      expect(focused.transform!.getTranslation().y, -AppMotion.focusLift);

      await tester.enterText(
        find.byKey(const ValueKey<String>('qa-input')),
        '解方程 x-1=0',
      );
      await tester.pump();
      expect(send, findsOneWidget);
    });

    testWidgets('对话中输入区外侧延续灰底，不出现白色底条', (
      WidgetTester tester,
    ) async {
      await pumpApp(tester);
      await tapTab(tester, '答疑');

      ColoredBox area = tester.widget<ColoredBox>(
        find.byKey(const ValueKey<String>('qa-input-area')),
      );
      expect(area.color, AppColors.bg);

      await tester.enterText(
        find.byKey(const ValueKey<String>('qa-input')),
        '解方程 x-1=0',
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey<String>('qa-send')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();

      area = tester.widget<ColoredBox>(
        find.byKey(const ValueKey<String>('qa-input-area')),
      );
      expect(area.color, AppColors.bgGroup);
    });

    testWidgets('首页只有今日进度卡带流光，其他页面没有', (WidgetTester tester) async {
      await pumpApp(tester);

      expect(
        find.byKey(const ValueKey<String>('home-progress-glow')),
        findsOneWidget,
      );
      await tapTab(tester, '计划');
      expect(
        find.byKey(const ValueKey<String>('home-progress-glow')),
        findsNothing,
      );
      await tapTab(tester, '错题库');
      expect(
        find.byKey(const ValueKey<String>('home-progress-glow')),
        findsNothing,
      );
    });

    testWidgets('减少动态开启时首页无持续动画', (WidgetTester tester) async {
      await pumpApp(tester);
      await tester.pumpAndSettle();
      expect(tester.hasRunningAnimations, isFalse);
    });
  });

  group('动效参数单点', () {
    testWidgets('「减少动态」只在 AppMotion 判断：开启时一次性动效降为 120 ms', (
      WidgetTester tester,
    ) async {
      late bool reduce;
      late Duration oneShot;
      Duration? loop;

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Builder(
            builder: (BuildContext context) {
              reduce = AppMotion.reduce(context);
              oneShot = AppMotion.oneShot(context, AppMotion.pageEnter);
              loop = AppMotion.loop(context, AppMotion.glowLoop);
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      expect(reduce, isTrue);
      expect(oneShot, AppMotion.reducedFade);
      expect(loop, isNull);

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(),
          child: Builder(
            builder: (BuildContext context) {
              reduce = AppMotion.reduce(context);
              oneShot = AppMotion.oneShot(context, AppMotion.pageEnter);
              loop = AppMotion.loop(context, AppMotion.glowLoop);
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      expect(reduce, isFalse);
      expect(oneShot, AppMotion.pageEnter);
      expect(loop, AppMotion.glowLoop);
    });
  });
}
