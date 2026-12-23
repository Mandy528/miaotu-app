import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miaotu/app/app_dependencies.dart';
import 'package:miaotu/core/db/database_schema.dart';
import 'package:miaotu/core/network/ai_client.dart';
import 'package:miaotu/core/network/ai_response_parser.dart';
import 'package:miaotu/core/ui/app_primary_button.dart';
import 'package:miaotu/core/ui/app_top_nav.dart';
import 'package:miaotu/core/utils/date_format.dart';
import 'package:miaotu/features/qa/presentation/widgets/direction_answer_card.dart';
import 'package:miaotu/features/qa/presentation/widgets/qa_message_bubble.dart';
import 'package:sqflite/sqflite.dart';

import 'support/fakes.dart';
import 'support/test_app.dart';
import 'support/ui_actions.dart';

/// 1×1 透明 PNG：图片气泡与 Image.memory 解码的最小合法样本。
final Uint8List tinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8'
  'z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

String directionJson({
  String conclusion = '半年准备省考可行',
  List<String> path = const <String>['前两个月过行测'],
  List<String> milestones = const <String>['提前两个月筛岗位'],
  List<String> pitfalls = const <String>['只刷题不总结'],
}) {
  return jsonEncode(<String, Object?>{
    'conclusion': conclusion,
    'path': path,
    'milestones': milestones,
    'pitfalls': pitfalls,
  });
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

Finder get qaInput => find.byKey(const ValueKey<String>('qa-input'));
Finder get qaSend => find.byKey(const ValueKey<String>('qa-send'));
Finder get directionEntry =>
    find.byKey(const ValueKey<String>('qa-direction-entry'));
Finder get planButton =>
    find.byKey(const ValueKey<String>('direction-plan-button'));
Finder get directionNotice => find.text('正在聊方向，回答可转成计划');

/// 从答疑空态胶囊进入方向对话。
Future<void> enterDirection(WidgetTester tester) async {
  await tapTab(tester, '答疑');
  await tester.tap(directionEntry);
  await tester.pump();
}

/// 在方向对话里问一句并等待回答（默认 Mock 延迟 300 ms）。
Future<void> askDirection(WidgetTester tester, String text) async {
  await tester.enterText(qaInput, text);
  await tester.pump();
  await tester.tap(qaSend);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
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

/// 走既有计划流程造一份已采纳的计划。
Future<void> createPlan(WidgetTester tester) async {
  await tapTab(tester, '计划');
  await tester.tap(find.text('生成计划'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await tester.enterText(planExamField(), '考研英语一');
  await pickPlanPeriod(
    tester,
    start: DateTime.now(),
    end: DateTime.now().add(const Duration(days: 10)),
  );
  await tester.tap(find.text('生成计划'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  await tester.pumpAndSettle();
  await tester.tap(find.text('采纳计划'));
  await tester.pumpAndSettle();
}

String fieldText(WidgetTester tester, Finder field) {
  return tester.widget<TextField>(field).controller?.text ?? '';
}

void main() {
  testWidgets('AC-01 答疑空态显示方向胶囊，有消息后不显示', (WidgetTester tester) async {
    await pumpApp(tester);
    await tapTab(tester, '答疑');

    expect(find.text('不确定学什么方向？聊聊'), findsOneWidget);
    expect(directionEntry, findsOneWidget);

    await tester.enterText(qaInput, '解方程 x-1=0');
    await tester.pump();
    await tester.tap(qaSend);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(directionEntry, findsNothing);
    expect(find.text('不确定学什么方向？聊聊'), findsNothing);
  });

  testWidgets('AC-02 点胶囊进入方向对话：页头与说明行', (WidgetTester tester) async {
    await pumpApp(tester);
    await enterDirection(tester);

    expect(find.text('方向咨询'), findsOneWidget);
    expect(directionNotice, findsOneWidget);
    // 进入方向后胶囊不再出现，避免重复进入。
    expect(directionEntry, findsNothing);
    expect(find.text('输入题目'), findsOneWidget);
    expect(currentTabIndex(tester), 1);
  });

  testWidgets('AC-03 计划空态入口跳到答疑并处于方向模式', (WidgetTester tester) async {
    await pumpApp(tester);
    await tapTab(tester, '计划');

    expect(find.text('不确定方向？先看看建议'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('plan-direction-entry')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(currentTabIndex(tester), 1);
    expect(find.text('方向咨询'), findsOneWidget);
    expect(directionNotice, findsOneWidget);
  });

  testWidgets('AC-04 方向对话支持文字、拍照与相册', (WidgetTester tester) async {
    final FakeQuestionImagePicker picker = FakeQuestionImagePicker(
      bytes: tinyPng,
    );
    final ScriptedAiClient aiClient = ScriptedAiClient();
    await pumpApp(tester, aiClient: aiClient, imagePicker: picker);
    await enterDirection(tester);

    await askDirection(tester, '想考公，半年够吗');
    expect(aiClient.lastDirectionInput?.text, '想考公，半年够吗');
    expect(find.byType(DirectionAnswerCard), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('qa-camera')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(picker.calls.single.name, 'camera');
    expect(aiClient.lastDirectionInput?.imageBytes, isNotNull);

    await tester.tap(find.byKey(const ValueKey<String>('qa-album')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(picker.calls.last.name, 'album');
    // 三种输入都走方向契约，普通答疑的答题契约一次都没被调用。
    expect(aiClient.directionCalls, 3);
    expect(aiClient.lastDirectionInput?.imageBytes, isNotNull);
    expect(find.byType(DirectionAnswerCard), findsWidgets);
    expect(aiClient.qaCalls, 0);
  });

  testWidgets('AC-05 方向回答卡固定四段且顺序不变', (WidgetTester tester) async {
    final ScriptedAiClient aiClient = ScriptedAiClient(
      directionResponses: <String>[
        directionJson(
          conclusion: '结论内容甲',
          path: <String>['路径一', '路径二'],
          milestones: <String>['节点一'],
          pitfalls: <String>['误区一'],
        ),
      ],
    );
    await pumpApp(tester, aiClient: aiClient);
    await enterDirection(tester);
    await askDirection(tester, '想考公，半年够吗');

    expect(find.text('一句话结论'), findsOneWidget);
    expect(find.text('准备路径'), findsOneWidget);
    expect(find.text('关键节点'), findsOneWidget);
    expect(find.text('常见误区'), findsOneWidget);

    expect(find.text('结论内容甲'), findsOneWidget);
    // 准备路径是有序要点，关键节点与常见误区是无序要点。
    expect(find.text('1. 路径一\n2. 路径二'), findsOneWidget);
    expect(find.text('· 节点一'), findsOneWidget);
    expect(find.text('· 误区一'), findsOneWidget);

    final double conclusionY = tester.getTopLeft(find.text('一句话结论')).dy;
    final double pathY = tester.getTopLeft(find.text('准备路径')).dy;
    final double milestoneY = tester.getTopLeft(find.text('关键节点')).dy;
    final double pitfallY = tester.getTopLeft(find.text('常见误区')).dy;
    expect(conclusionY, lessThan(pathY));
    expect(pathY, lessThan(milestoneY));
    expect(milestoneY, lessThan(pitfallY));
    // 四段顺序之后才是卡底按钮。
    expect(tester.getTopLeft(planButton).dy, greaterThan(pitfallY));
  });

  testWidgets('AC-06 缺段或类型不符判失败并给重试，不展示残缺结果', (
    WidgetTester tester,
  ) async {
    final ScriptedAiClient aiClient = ScriptedAiClient(
      directionResponses: <String>[
        jsonEncode(<String, Object?>{
          'conclusion': '只有结论',
          'path': <String>['路径一'],
          'pitfalls': <String>['误区一'],
        }),
        jsonEncode(<String, Object?>{
          'conclusion': '结论乙',
          'path': '不是数组',
          'milestones': <String>['节点一'],
          'pitfalls': <String>['误区一'],
        }),
        directionJson(conclusion: '重试后的结论'),
      ],
    );
    final AppDependencies dependencies = await pumpApp(
      tester,
      aiClient: aiClient,
    );
    await enterDirection(tester);

    await askDirection(tester, '第一次提问');
    expect(find.text('解答失败，请重试'), findsOneWidget);
    expect(find.text('只有结论'), findsNothing);
    expect(find.text('一句话结论'), findsNothing);
    expect(planButton, findsNothing);

    // 重试复用原请求：类型不符仍然失败，不追加使用者消息。
    await tester.tap(find.text('重试'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('解答失败，请重试'), findsOneWidget);
    expect(find.text('一句话结论'), findsNothing);
    expect(find.byType(QaUserTextBubble), findsOneWidget);

    await tester.tap(find.text('重试'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('重试后的结论'), findsOneWidget);
    expect(find.text('解答失败，请重试'), findsNothing);
    expect(aiClient.directionCalls, 3);
    expect(await countDb(tester, dependencies, 'wrong_questions'), 0);
  });

  testWidgets('AC-07 只有最新一条回答卡显示「用它生成计划」', (
    WidgetTester tester,
  ) async {
    final ScriptedAiClient aiClient = ScriptedAiClient(
      directionResponses: <String>[
        directionJson(conclusion: '第一条结论'),
        directionJson(conclusion: '第二条结论'),
      ],
    );
    await pumpApp(tester, aiClient: aiClient);
    await enterDirection(tester);

    await askDirection(tester, '先问一句');
    expect(planButton, findsOneWidget);

    await askDirection(tester, '再问一句');
    expect(find.byType(DirectionAnswerCard), findsNWidgets(2));
    expect(planButton, findsOneWidget);

    final Finder latestCard = find.byType(DirectionAnswerCard).last;
    final Finder firstCard = find.byType(DirectionAnswerCard).first;
    expect(
      find.descendant(of: latestCard, matching: find.text('用它生成计划')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: firstCard, matching: find.text('用它生成计划')),
      findsNothing,
    );
  });

  testWidgets('AC-08/AC-09 转计划只预填文本，截止日期必须自选', (
    WidgetTester tester,
  ) async {
    final ScriptedAiClient aiClient = ScriptedAiClient(
      directionResponses: <String>[
        directionJson(
          conclusion: '结论内容甲',
          path: <String>['路径一', '路径二'],
        ),
      ],
    );
    await pumpApp(tester, aiClient: aiClient);
    await enterDirection(tester);
    await askDirection(tester, '想考公，半年够吗');

    await tester.tap(planButton);
    await tester.pumpAndSettle();

    // 已进入 P-08，考试内容与补充说明预填且可编辑。
    expect(find.text('生成学习计划'), findsOneWidget);
    expect(currentTabIndex(tester), 3);
    expect(fieldText(tester, planExamField()), '想考公，半年够吗');
    final String note = fieldText(tester, planNoteField());
    expect(note, contains('结论内容甲'));
    expect(note, contains('准备路径：'));
    expect(note, contains('1. 路径一'));
    expect(note, contains('2. 路径二'));

    await tester.enterText(planNoteField(), '改成别的要求');
    await tester.pump();
    expect(fieldText(tester, planNoteField()), '改成别的要求');

    // 计划周期默认今天至 30 天后，不由方向消息预填（SPEC M10 2.1）。
    expect(find.text('计划周期'), findsOneWidget);
    final String start = AppDate.iso(DateTime.now());
    final String end = AppDate.addDays(start, 30);
    expect(
      find.text('${start.replaceAll('-', '/')} – ${end.replaceAll('-', '/')}'),
      findsOneWidget,
    );
    final AppPrimaryButton submit = tester.widget<AppPrimaryButton>(
      find.byKey(const ValueKey<String>('plan-submit')),
    );
    expect(submit.enabled, isTrue, reason: '默认区间合法即可生成');
    expect(find.text('正在生成你的计划'), findsNothing);
  });

  testWidgets('AC-10 已有计划先替换确认，取消则原地不动', (
    WidgetTester tester,
  ) async {
    final ScriptedAiClient aiClient = ScriptedAiClient(
      planResponses: <String>[MockAiResponses.buildDefaultPlanJson()],
    );
    final AppDependencies dependencies = await pumpApp(
      tester,
      aiClient: aiClient,
    );
    await createPlan(tester);
    expect(await countDb(tester, dependencies, 'plans'), 1);

    await enterDirection(tester);
    await askDirection(tester, '想考公，半年够吗');
    await tester.tap(planButton);
    await tester.pumpAndSettle();

    expect(find.text('替换现有计划？'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    expect(find.text('替换现有计划？'), findsNothing);
    expect(find.text('方向咨询'), findsOneWidget);
    expect(find.text('生成学习计划'), findsNothing);
    final List<Map<String, Object?>> plans = await queryDb(
      tester,
      dependencies,
      'SELECT exam_content FROM plans',
    );
    expect(plans.single['exam_content'], '考研英语一');

    // 确认后才进入需求输入，并带上方向预填。
    await tester.tap(planButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认替换'));
    await tester.pumpAndSettle();

    expect(find.text('生成学习计划'), findsOneWidget);
    expect(fieldText(tester, planExamField()), '想考公，半年够吗');
    expect(await countDb(tester, dependencies, 'plans'), 1);
  });

  testWidgets('AC-11 对话不落库，退出后回到普通答疑空态', (WidgetTester tester) async {
    final AppDependencies dependencies = await pumpApp(tester);
    await enterDirection(tester);
    await askDirection(tester, '想考公，半年够吗');

    expect(find.text('方向咨询'), findsOneWidget);
    for (final String table in <String>[
      'wrong_questions',
      'plans',
      'plan_tasks',
      'checkin_records',
      'pending_submissions',
      'notes',
    ]) {
      expect(await countDb(tester, dependencies, table), 0, reason: table);
    }

    // 离开答疑再回来：方向态复位，会话清空。
    await tapTab(tester, '首页');
    await tester.pump();
    await tapTab(tester, '答疑');
    await tester.pump();

    expect(
      find.descendant(
        of: find.byType(AppTopNav),
        matching: find.text('答疑'),
      ),
      findsOneWidget,
    );
    expect(find.text('方向咨询'), findsNothing);
    expect(directionNotice, findsNothing);
    expect(find.text('想考公，半年够吗'), findsNothing);
    expect(find.text('有什么不会的，直接问我'), findsOneWidget);
    expect(directionEntry, findsOneWidget);

    // 普通答疑不受影响：仍是原来的回答卡。
    await tester.enterText(qaInput, '这道题怎么做');
    await tester.pump();
    await tester.tap(qaSend);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(DirectionAnswerCard), findsNothing);
    expect(find.text('录入错题库'), findsOneWidget);
  });

  testWidgets('AC-12 本版本不新增表、不改字段结构', (WidgetTester tester) async {
    final AppDependencies dependencies = await pumpApp(tester);
    await enterDirection(tester);
    await askDirection(tester, '想考公，半年够吗');

    final List<Map<String, Object?>> tables = await queryDb(
      tester,
      dependencies,
      "SELECT name FROM sqlite_master WHERE type = 'table'"
      " AND name NOT LIKE 'sqlite_%' AND name <> 'android_metadata'",
    );
    expect(
      tables.map((Map<String, Object?> row) => row['name']).toSet(),
      DatabaseSchema.tableNames.toSet(),
    );

    final List<Map<String, Object?>> version = await queryDb(
      tester,
      dependencies,
      'PRAGMA user_version',
    );
    expect(Sqflite.firstIntValue(version), DatabaseSchema.version);
  });

  test('AC-06 方向契约解析：缺段、空数组、类型不符都失败', () {
    for (final String raw in <String>[
      '{"path": ["a"], "milestones": ["b"], "pitfalls": ["c"]}',
      '{"conclusion": "结论", "path": [], "milestones": ["b"], "pitfalls": ["c"]}',
      '{"conclusion": "结论", "path": ["a"], "milestones": [1], "pitfalls": ["c"]}',
      '{"conclusion": "结论", "path": ["a"], "milestones": ["b"], "pitfalls": "c"}',
      '{"conclusion": "", "path": ["a"], "milestones": ["b"], "pitfalls": ["c"]}',
    ]) {
      expect(
        () => AiResponseParser.parseDirection(raw),
        throwsA(isA<AiParseException>()),
        reason: raw,
      );
    }

    final direction = AiResponseParser.parseDirection(
      directionJson(
        conclusion: '结论',
        path: <String>['a'],
        milestones: <String>['b'],
        pitfalls: <String>['c'],
      ),
    );
    expect(direction.conclusion, '结论');
    expect(direction.path, <String>['a']);
    expect(direction.milestones, <String>['b']);
    expect(direction.pitfalls, <String>['c']);
  });
}
