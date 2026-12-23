import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:miaotu/app/app_dependencies.dart';
import 'package:miaotu/core/media/question_image_picker.dart';
import 'package:miaotu/core/ui/app_bottom_nav.dart';
import 'package:miaotu/core/ui/app_ip_image.dart';
import 'package:miaotu/core/ui/app_primary_button.dart';
import 'package:miaotu/core/ui/design_tokens.dart';
import 'package:miaotu/core/utils/date_format.dart';
import 'package:miaotu/features/qa/presentation/widgets/category_sheet.dart';
import 'package:miaotu/features/qa/presentation/widgets/qa_message_bubble.dart';
import 'package:miaotu/features/wrong_book/presentation/question_detail_page.dart';
import 'package:miaotu/features/wrong_book/presentation/question_list_page.dart';
import 'package:miaotu/features/wrong_book/presentation/wrong_book_page.dart';
import 'package:sqflite/sqflite.dart';

import 'support/fakes.dart';
import 'support/test_app.dart';
import 'support/ui_actions.dart';

/// 1×1 透明 PNG：图片气泡与 Image.memory 解码的最小合法样本。
final Uint8List tinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8'
  'z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

String qaJson({
  String questionText = '转写题干',
  String answer = '答案示例',
  List<String> knowledgePoints = const <String>['知识点一'],
  List<String> similarExamples = const <String>['相似例题一'],
  List<String> pitfalls = const <String>['容易踩的坑一'],
  bool shouldSave = true,
}) {
  return jsonEncode(<String, Object?>{
    'questionText': questionText,
    'answer': answer,
    'knowledgePoints': knowledgePoints,
    'similarExamples': similarExamples,
    'pitfalls': pitfalls,
    'shouldSave': shouldSave,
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

/// 直接落一条分类，模拟已有分类的用户。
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

/// 直接落一条错题，用于题目列表与详情的展示断言。
Future<int> insertQuestion(
  WidgetTester tester,
  AppDependencies dependencies, {
  required int categoryId,
  required String questionText,
  required int createdAt,
}) async {
  final int? id = await tester.runAsync(() async {
    final Database database = await dependencies.database.open();
    return database.insert('wrong_questions', <String, Object?>{
      'category_id': categoryId,
      'question_text': questionText,
      'answer': '答案内容',
      'knowledge_points': '知识点 A · 知识点 B',
      'similar_examples': '相似例题内容',
      'pitfalls': '踩坑内容',
      'should_save': 1,
      'source_type': 'text',
      'created_at': createdAt,
    });
  });
  return id ?? -1;
}

Future<void> openQa(WidgetTester tester) async {
  await tapTab(tester, '答疑');
}

Finder get qaInput => find.byKey(const ValueKey<String>('qa-input'));
Finder get qaSend => find.byKey(const ValueKey<String>('qa-send'));
Finder get sheet => find.byType(CategorySheet);

Finder inSheet(Finder matching) {
  return find.descendant(of: sheet, matching: matching);
}

Color sendIconColor(WidgetTester tester) {
  return tester.widget<Icon>(find.byIcon(LucideIcons.arrowUp)).color!;
}

Future<void> typeText(WidgetTester tester, String text) async {
  await tester.enterText(qaInput, text);
  await tester.pump();
}

Future<void> tapSend(WidgetTester tester) async {
  await tester.tap(qaSend);
  await tester.pump();
}

/// 发送一条文字提问并等待 Mock 解答完成（默认 Mock 延迟 300 ms）。
Future<void> ask(WidgetTester tester, String text) async {
  await typeText(tester, text);
  await tapSend(tester);
  await tester.pump(const Duration(milliseconds: 400));
}

/// 点最后一条「录入错题库」并等弹层展开。
Future<void> openCategorySheet(WidgetTester tester) async {
  final Finder buttons = find.text('录入错题库');
  final Finder target = buttons.last;
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> pickImage(WidgetTester tester, String sourceKey) async {
  await tester.tap(find.byKey(ValueKey<String>(sourceKey)));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  testWidgets('AC-01/AC-06 空态、输入栏与发送置灰', (WidgetTester tester) async {
    await pumpApp(tester);
    await openQa(tester);

    expect(find.text('有什么不会的，直接问我'), findsOneWidget);
    expect(find.text('文字、拍照都可以'), findsOneWidget);
    expect(find.byType(AppIpImage), findsOneWidget);
    expect(currentTabIndex(tester), 1);
    expect(find.text('输入题目'), findsOneWidget);

    // 文字与图片都为空：发送不可用。
    expect(sendIconColor(tester), AppColors.textTertiary);
    await tester.tap(qaSend);
    await tester.pump();
    expect(find.text('正在解答'), findsNothing);

    await typeText(tester, '解方程 x-1=0');
    expect(sendIconColor(tester), AppColors.bg);
  });

  testWidgets('AC-02/AC-03 文字提问、占位回答与回答卡结构顺序', (
    WidgetTester tester,
  ) async {
    final ScriptedAiClient aiClient = ScriptedAiClient(
      qaResponses: <String>[
        qaJson(
          answer: '答案正文：一般形式为 x²-4=0',
          knowledgePoints: <String>['知识点甲', '知识点乙'],
          similarExamples: <String>['相似例题甲'],
          pitfalls: <String>['踩坑甲'],
        ),
      ],
      qaDelay: const Duration(milliseconds: 200),
    );
    await pumpApp(tester, aiClient: aiClient);
    await openQa(tester);

    await typeText(tester, '解方程 x²-4=0');
    await tapSend(tester);

    // 立即出现使用者气泡与解答中气泡，发送按钮置灰。
    expect(find.text('解方程 x²-4=0'), findsOneWidget);
    expect(find.byType(QaUserTextBubble), findsOneWidget);
    expect(find.text('正在解答'), findsOneWidget);
    expect(sendIconColor(tester), AppColors.textTertiary);

    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('正在解答'), findsNothing);
    expect(find.text('答案正文：一般形式为 x²-4=0'), findsOneWidget);
    expect(find.text('知识点甲 · 知识点乙'), findsOneWidget);
    expect(find.text('相似例题甲'), findsOneWidget);
    expect(find.text('踩坑甲'), findsOneWidget);
    expect(find.text('录入错题库'), findsOneWidget);

    // 顺序固定：答案 → 知识点 → 相似例题 → 容易踩的坑 → 卡底动作。
    final double answerY = tester
        .getTopLeft(find.text('答案正文：一般形式为 x²-4=0'))
        .dy;
    final double knowledgeY = tester.getTopLeft(find.text('知识点')).dy;
    final double exampleY = tester.getTopLeft(find.text('相似例题')).dy;
    final double pitfallY = tester.getTopLeft(find.text('容易踩的坑')).dy;
    final double collectY = tester.getTopLeft(find.text('录入错题库')).dy;
    expect(answerY, lessThan(knowledgeY));
    expect(knowledgeY, lessThan(exampleY));
    expect(exampleY, lessThan(pitfallY));
    expect(pitfallY, lessThan(collectY));
  });

  testWidgets('AC-07 失败回答可重试且不重复追加提问', (WidgetTester tester) async {
    final ScriptedAiClient aiClient = ScriptedAiClient(
      qaResponses: <String>['{"answer": ', qaJson(answer: '重试后的答案')],
    );
    await pumpApp(tester, aiClient: aiClient);
    await openQa(tester);

    await ask(tester, '这道题怎么做');

    expect(find.text('解答失败，请重试'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);
    expect(find.text('这道题怎么做'), findsOneWidget);

    await tester.tap(find.text('重试'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('重试后的答案'), findsOneWidget);
    expect(find.text('解答失败，请重试'), findsNothing);
    // 重试复用原请求：使用者消息只有一条。
    expect(find.byType(QaUserTextBubble), findsOneWidget);
    expect(aiClient.qaCalls, 2);
  });

  testWidgets('AC-07 缺 questionText 视为该条失败，不兜底原文字', (
    WidgetTester tester,
  ) async {
    final ScriptedAiClient aiClient = ScriptedAiClient(
      qaResponses: <String>[
        jsonEncode(<String, Object?>{
          'answer': '只有答案',
          'knowledgePoints': <String>['知识点'],
          'similarExamples': <String>['例题'],
          'pitfalls': <String>['坑'],
          'shouldSave': true,
        }),
        qaJson(questionText: '重试后的转写题干', answer: '重试后的答案'),
      ],
    );
    final AppDependencies dependencies = await pumpApp(
      tester,
      aiClient: aiClient,
    );
    await openQa(tester);

    await ask(tester, '这道题怎么做');

    expect(find.text('只有答案'), findsNothing);
    expect(find.text('解答失败，请重试'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);

    await tester.tap(find.text('重试'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('重试后的答案'), findsOneWidget);
    expect(find.byType(QaUserTextBubble), findsOneWidget);
    expect(aiClient.qaCalls, 2);
    expect(await countDb(tester, dependencies, 'wrong_questions'), 0);
  });

  testWidgets('AC-05/AC-09/AC-17 图片提问、录入与来源类型', (
    WidgetTester tester,
  ) async {
    final FakeQuestionImagePicker picker = FakeQuestionImagePicker(
      bytes: tinyPng,
    );
    final ScriptedAiClient aiClient = ScriptedAiClient(
      qaResponses: <String>[
        qaJson(questionText: '拍照转写题干', answer: '拍照答案'),
        qaJson(questionText: '相册转写题干', answer: '相册答案'),
      ],
    );
    final AppDependencies dependencies = await pumpApp(
      tester,
      aiClient: aiClient,
      imagePicker: picker,
    );
    final int categoryId = await insertCategory(
      tester,
      dependencies,
      '考研英语',
    );

    await openQa(tester);
    await pickImage(tester, 'qa-camera');

    // 图片气泡出现，请求带图片字节、无文字。
    expect(find.byType(QaUserImageBubble), findsOneWidget);
    expect(picker.calls.single, QuestionImageSource.camera);
    expect(aiClient.lastQaInput?.imageBytes, isNotNull);
    expect(aiClient.lastQaInput?.text, '');
    expect(find.text('拍照答案'), findsOneWidget);

    // 录入到已有分类，来源类型为 photo，题干用转写文本。
    await openCategorySheet(tester);
    await tester.tap(find.byKey(ValueKey<String>('category-row-$categoryId')));
    await tester.pumpAndSettle();

    expect(find.text('已加入「考研英语」'), findsOneWidget);
    final List<Map<String, Object?>> rows = await queryDb(
      tester,
      dependencies,
      'SELECT * FROM wrong_questions',
    );
    expect(rows.length, 1);
    expect(rows.single['question_text'], '拍照转写题干');
    expect(rows.single['source_type'], 'photo');
    expect(rows.single['answer'], '拍照答案');

    // 相册来源记为 album。
    await tester.pump(const Duration(seconds: 2));
    await pickImage(tester, 'qa-album');
    await openCategorySheet(tester);
    await tester.tap(find.byKey(ValueKey<String>('category-row-$categoryId')));
    await tester.pumpAndSettle();

    final List<Map<String, Object?>> saved = await queryDb(
      tester,
      dependencies,
      'SELECT * FROM wrong_questions ORDER BY id ASC',
    );
    expect(saved.length, 2);
    expect(saved.last['source_type'], 'album');
    expect(saved.last['question_text'], '相册转写题干');

    // 图片不落库：表结构里没有图片字段。
    final List<Map<String, Object?>> columns = await queryDb(
      tester,
      dependencies,
      'PRAGMA table_info(wrong_questions)',
    );
    expect(
      columns.where(
        (Map<String, Object?> column) =>
            (column['name']! as String).contains('image'),
      ),
      isEmpty,
    );
  });

  testWidgets('AC-08/AC-18 未录入不落库且会话不持久', (WidgetTester tester) async {
    final AppDependencies dependencies = await pumpApp(tester);
    await openQa(tester);

    await ask(tester, '第一道题');
    await ask(tester, '第二道题');

    expect(find.text('第一道题'), findsOneWidget);
    expect(find.text('第二道题'), findsOneWidget);
    expect(await countDb(tester, dependencies, 'wrong_questions'), 0);
    expect(await countDb(tester, dependencies, 'categories'), 0);

    // 重建应用根：答疑回到空态。
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await showApp(tester, dependencies);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    await openQa(tester);
    expect(find.text('有什么不会的，直接问我'), findsOneWidget);
    expect(find.text('第一道题'), findsNothing);
    expect(find.text('第二道题'), findsNothing);
  });

  testWidgets('AC-09/AC-12 有分类时录入落库并提示分类名', (WidgetTester tester) async {
    final ScriptedAiClient aiClient = ScriptedAiClient(
      qaResponses: <String>[
        qaJson(
          questionText: '作者对政策的态度是？（转写）',
          answer: '态度题应选 neutral',
          knowledgePoints: <String>['态度题', '褒贬词识别'],
          similarExamples: <String>['相似题 A'],
          pitfalls: <String>['坑 B'],
        ),
      ],
    );
    final AppDependencies dependencies = await pumpApp(
      tester,
      aiClient: aiClient,
    );
    final int categoryId = await insertCategory(tester, dependencies, '数学一');

    await openQa(tester);
    await ask(tester, '作者对政策的态度是？');

    await openCategorySheet(tester);
    expect(inSheet(find.text('选择分类')), findsOneWidget);
    expect(inSheet(find.text('数学一')), findsOneWidget);
    expect(inSheet(find.text('0 题')), findsOneWidget);

    await tester.tap(find.byKey(ValueKey<String>('category-row-$categoryId')));
    await tester.pumpAndSettle();

    expect(find.text('已加入「数学一」'), findsOneWidget);
    final List<Map<String, Object?>> rows = await queryDb(
      tester,
      dependencies,
      'SELECT * FROM wrong_questions',
    );
    expect(rows.length, 1);
    final Map<String, Object?> row = rows.single;
    expect(row['category_id'], categoryId);
    // 题干取自契约 questionText，不用手输文字兜底。
    expect(row['question_text'], '作者对政策的态度是？（转写）');
    expect(row['answer'], '态度题应选 neutral');
    expect(row['knowledge_points'], '态度题 · 褒贬词识别');
    expect(row['similar_examples'], '相似题 A');
    expect(row['pitfalls'], '坑 B');
    expect(row['should_save'], 1);
    expect(row['source_type'], 'text');

    // 提示 1.6 秒后消失（DESIGN.md 6.21），淡出 200 ms。
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('已加入「数学一」'), findsNothing);
  });

  testWidgets('AC-10 无分类时只能先新建再录入', (WidgetTester tester) async {
    final AppDependencies dependencies = await pumpApp(tester);
    await openQa(tester);
    await ask(tester, '第一道错题');

    await openCategorySheet(tester);

    // 只显示新建区，不能跳过。
    expect(inSheet(find.text('选择分类')), findsOneWidget);
    expect(inSheet(find.text('分类名称')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('category-create')), findsNothing);
    expect(find.byType(AppPrimaryButton), findsOneWidget);
    expect(await countDb(tester, dependencies, 'wrong_questions'), 0);

    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey<String>('category-name')),
        matching: find.byType(TextField),
      ),
      '专业课文献',
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('category-create-submit')),
    );
    await tester.pumpAndSettle();

    expect(inSheet(find.text('专业课文献')), findsOneWidget);
    expect(inSheet(find.text('0 题')), findsOneWidget);
    expect(await countDb(tester, dependencies, 'categories'), 1);

    final List<Map<String, Object?>> categories = await queryDb(
      tester,
      dependencies,
      'SELECT * FROM categories',
    );
    await tester.tap(
      find.byKey(
        ValueKey<String>('category-row-${categories.single['id']! as int}'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('已加入「专业课文献」'), findsOneWidget);
    expect(await countDb(tester, dependencies, 'wrong_questions'), 1);
  });

  testWidgets('AC-10 分类名称为空时不可提交', (WidgetTester tester) async {
    final AppDependencies dependencies = await pumpApp(tester);
    await openQa(tester);
    await ask(tester, '第一道错题');
    await openCategorySheet(tester);

    await tester.tap(
      find.byKey(const ValueKey<String>('category-create-submit')),
    );
    await tester.pump();

    expect(inSheet(find.text('请输入分类名称')), findsOneWidget);
    expect(await countDb(tester, dependencies, 'categories'), 0);
  });

  testWidgets('AC-11 取消录入不写库、不提示', (WidgetTester tester) async {
    final AppDependencies dependencies = await pumpApp(tester);
    await insertCategory(tester, dependencies, '考研英语');

    await openQa(tester);
    await ask(tester, '不收录的题目');
    await openCategorySheet(tester);
    expect(inSheet(find.text('选择分类')), findsOneWidget);

    // 点遮罩关闭弹层。
    await tester.tapAt(const Offset(195, 60));
    await tester.pumpAndSettle();

    expect(find.byType(CategorySheet), findsNothing);
    expect(await countDb(tester, dependencies, 'wrong_questions'), 0);
    expect(find.textContaining('已加入'), findsNothing);
  });

  testWidgets('AC-13/AC-14 分类题数实时聚合', (WidgetTester tester) async {
    final AppDependencies dependencies = await pumpApp(tester);

    await tapTab(tester, '错题库');
    await tester.pump();
    expect(find.text('还没有分类'), findsOneWidget);
    expect(find.text('先建一个分类，再把错题收进去'), findsOneWidget);

    await tester.tap(find.text('新建分类'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey<String>('category-name')),
        matching: find.byType(TextField),
      ),
      '考研英语',
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('category-create-submit')),
    );
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byType(WrongBookPage),
        matching: find.text('考研英语'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(WrongBookPage),
        matching: find.text('0 题'),
      ),
      findsOneWidget,
    );

    // 录入一条后回到错题库，题数实时变为 1。
    await openQa(tester);
    await ask(tester, '一道题');
    await openCategorySheet(tester);
    await tester.tap(inSheet(find.text('考研英语')));
    await tester.pumpAndSettle();

    await tester.pump(const Duration(seconds: 2));
    await tapTab(tester, '错题库');
    await tester.pump();
    expect(
      find.descendant(
        of: find.byType(WrongBookPage),
        matching: find.text('1 题'),
      ),
      findsOneWidget,
    );
    expect(await countDb(tester, dependencies, 'wrong_questions'), 1);
  });

  testWidgets('AC-06 键盘弹起时隐藏底部 Tab、输入栏随之上移', (
    WidgetTester tester,
  ) async {
    await pumpApp(tester);
    await openQa(tester);
    final double inputTopBefore = tester.getTopLeft(qaInput).dy;
    expect(find.byType(AppBottomNav), findsOneWidget);

    tester.view.viewInsets = const FakeViewPadding(bottom: 900);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();

    expect(find.byType(AppBottomNav), findsNothing);
    expect(tester.getTopLeft(qaInput).dy, lessThan(inputTopBefore));
    expect(qaInput, findsOneWidget);
  });

  testWidgets('AC-15/AC-16 题目列表倒序与详情四段', (WidgetTester tester) async {
    final AppDependencies dependencies = await pumpApp(tester);
    final int categoryId = await insertCategory(tester, dependencies, '考研英语');
    const String longStem =
        'The author suggests that the policy should be reconsidered by the '
        'committee, and the underlined sentence implies a passive voice that '
        'must be translated carefully in Chinese without losing the agent.';
    final int older = DateTime.now()
        .subtract(const Duration(minutes: 5))
        .millisecondsSinceEpoch;
    final int newer = DateTime.now().millisecondsSinceEpoch;
    await insertQuestion(
      tester,
      dependencies,
      categoryId: categoryId,
      questionText: longStem,
      createdAt: older,
    );
    await insertQuestion(
      tester,
      dependencies,
      categoryId: categoryId,
      questionText: '较新的题目',
      createdAt: newer,
    );

    await tapTab(tester, '错题库');
    await tester.pump();
    expect(
      find.descendant(
        of: find.byType(WrongBookPage),
        matching: find.text('2 题'),
      ),
      findsOneWidget,
    );

    await tester.tap(
      find.byKey(ValueKey<String>('wrong-category-$categoryId')),
    );
    await tester.pumpAndSettle();

    expect(find.byType(QuestionListPage), findsOneWidget);
    // 错题库列表不展示图片。
    expect(find.byType(Image), findsNothing);
    // 按收录时间倒序：较新的在上。
    expect(
      tester.getTopLeft(find.text('较新的题目')).dy,
      lessThan(tester.getTopLeft(find.text(longStem)).dy),
    );
    // 列表只做两行截断，存储保持完整原文。
    final Text stemText = tester.widget<Text>(find.text(longStem));
    expect(stemText.maxLines, 2);
    expect(stemText.overflow, TextOverflow.ellipsis);
    final List<Map<String, Object?>> stored = await queryDb(
      tester,
      dependencies,
      'SELECT question_text FROM wrong_questions WHERE created_at = ?',
      <Object?>[older],
    );
    expect(stored.single['question_text'], longStem);

    await tester.tap(find.text(longStem));
    await tester.pumpAndSettle();

    expect(find.byType(QuestionDetailPage), findsOneWidget);
    expect(find.text('题目详情'), findsOneWidget);
    expect(find.text('题目'), findsOneWidget);
    expect(find.text(longStem), findsOneWidget);
    expect(
      find.text(
        AppDate.monthDay(
          AppDate.iso(DateTime.fromMillisecondsSinceEpoch(older)),
        ),
      ),
      findsOneWidget,
    );
    expect(find.text('答案内容'), findsOneWidget);
    expect(find.text('知识点 A · 知识点 B'), findsOneWidget);
    expect(find.text('相似例题内容'), findsOneWidget);
    expect(find.text('踩坑内容'), findsOneWidget);
    expect(find.text('录入错题库'), findsNothing);
    // 错题库不展示图片。
    expect(find.byType(Image), findsNothing);
  });
}
