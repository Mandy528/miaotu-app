import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:miaotu/app/app_dependencies.dart';
import 'package:miaotu/core/network/ai_client.dart';
import 'package:miaotu/core/ui/app_demo_banner.dart';
import 'package:miaotu/core/utils/date_format.dart';
import 'package:miaotu/features/qa/presentation/widgets/qa_message_bubble.dart';
import 'package:sqflite/sqflite.dart';

import 'support/fakes.dart';
import 'support/test_app.dart';
import 'support/ui_actions.dart';

/// M4 离线队列与错误引导（SPEC M4 5.2）：未配置、断网、重试上限、重启续跑。

Finder get qaInput => find.byKey(const ValueKey<String>('qa-input'));
Finder get qaSend => find.byKey(const ValueKey<String>('qa-send'));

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

Future<void> openQa(WidgetTester tester) async {
  await tapTab(tester, '答疑');
}

/// 输入并点发送，只推进到「已发出/已入队」这一步。
Future<void> typeAndSend(WidgetTester tester, String text) async {
  await tester.enterText(qaInput, text);
  await tester.pump();
  await tester.tap(qaSend);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 20));
}

/// 模拟系统恢复网络：队列应自动续跑。
Future<void> goOnline(
  WidgetTester tester,
  FakeNetworkStatusMonitor network,
) async {
  network.setOnline(true);
  await tester.pump();
  // Mock 客户端有 300 ms 模拟耗时，分几次推进时间让队列跑完。
  for (int step = 0; step < 5; step++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
  await tester.pumpAndSettle();
}

Future<void> restartApp(
  WidgetTester tester,
  AppDependencies dependencies,
) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
  await showApp(tester, dependencies);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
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

Future<void> submitPlanRequest(
  WidgetTester tester, {
  required String exam,
  required DateTime ddl,
}) async {
  await tester.enterText(planExamField(), exam);
  await pickPlanPeriod(tester, start: DateTime.now(), end: ddl);
  await tester.tap(find.text('生成计划'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

void main() {
  const String queuedTitle = '已排队，联网后自动重试';
  const String queuedHint = '不用重发，恢复网络后自动提交';
  const String defaultAnswer = '示例解答：先把方程化为一般形式，再判断能否因式分解。';

  testWidgets('AC-05 未配置 Key：演示标注条常驻、照样回答、不入队', (
    WidgetTester tester,
  ) async {
    final ScriptedAiClient aiClient = ScriptedAiClient();
    final AppDependencies dependencies = await pumpApp(
      tester,
      aiConfigured: false,
      aiClient: aiClient,
    );

    await openQa(tester);
    // 空态就有标注条，且固定在顶部（不随消息滚动消失）。
    expect(find.byType(AppDemoBanner), findsOneWidget);
    expect(find.text('演示数据 · 未配置 API Key'), findsOneWidget);

    await typeAndSend(tester, '这道题怎么做');
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text(defaultAnswer), findsOneWidget);
    expect(aiClient.qaCalls, 1);
    expect(find.byType(AppDemoBanner), findsOneWidget);
    expect(await countDb(tester, dependencies, 'pending_submissions'), 0);
  });

  testWidgets('AC-05/AC-17 演示模式断网也不入队：直接用内置样本回答', (
    WidgetTester tester,
  ) async {
    final FakeNetworkStatusMonitor network = FakeNetworkStatusMonitor();
    final ScriptedAiClient aiClient = ScriptedAiClient();
    final AppDependencies dependencies = await pumpApp(
      tester,
      aiConfigured: false,
      aiClient: aiClient,
      networkStatus: network,
    );
    network.setOnline(false);
    await tester.pump();

    await openQa(tester);
    await typeAndSend(tester, '断网时的演示提问');
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text(defaultAnswer), findsOneWidget);
    expect(aiClient.qaCalls, 1);
    expect(await countDb(tester, dependencies, 'pending_submissions'), 0);
  });

  testWidgets('AC-06 填入 Key 保存后标注条消失，下一次提问走真实链路', (
    WidgetTester tester,
  ) async {
    final ScriptedAiClient aiClient = ScriptedAiClient();
    await pumpApp(tester, aiConfigured: false, aiClient: aiClient);

    await openQa(tester);
    expect(find.byType(AppDemoBanner), findsOneWidget);

    await tapTab(tester, '我的');
    await tester.enterText(profileField(3), 'sk-miaotu-test');
    await tester.tap(find.text('保存配置'));
    await tester.pump();
    await tester.pump();

    await tapTab(tester, '答疑');
    expect(find.byType(AppDemoBanner), findsNothing);

    await typeAndSend(tester, '这道题怎么做');
    await tester.pump(const Duration(milliseconds: 400));
    expect(aiClient.qaCalls, 1);
    expect(find.text(defaultAnswer), findsOneWidget);
  });

  testWidgets('AC-03/AC-04 断网入队：排队气泡 + 队列一条，联网后自动替换为回答', (
    WidgetTester tester,
  ) async {
    final FakeNetworkStatusMonitor network = FakeNetworkStatusMonitor(
      online: false,
    );
    final ScriptedAiClient aiClient = ScriptedAiClient();
    final AppDependencies dependencies = await pumpApp(
      tester,
      networkStatus: network,
      aiClient: aiClient,
    );

    await openQa(tester);
    await typeAndSend(tester, '断网时的问题');

    expect(find.text(queuedTitle), findsOneWidget);
    expect(find.text(queuedHint), findsOneWidget);
    expect(find.byType(QaQueuedBubble), findsOneWidget);
    expect(aiClient.qaCalls, 0);
    expect(await countDb(tester, dependencies, 'pending_submissions'), 1);

    final List<Map<String, Object?>> rows = await queryDb(
      tester,
      dependencies,
      'SELECT * FROM pending_submissions',
    );
    expect(rows.single['type'], 'qa');
    expect(rows.single['status'], 'pending');
    expect(rows.single['retry_count'], 0);
    expect(rows.single['payload_json'] as String, contains('断网时的问题'));

    await goOnline(tester, network);

    expect(find.text(queuedTitle), findsNothing);
    expect(find.text(defaultAnswer), findsOneWidget);
    expect(aiClient.qaCalls, 1);
    expect(await countDb(tester, dependencies, 'pending_submissions'), 0);
    // 原位替换：提问只有一条。
    expect(find.byType(QaUserTextBubble), findsOneWidget);
  });

  testWidgets('AC-05 首次 + 2 次自动重试后不再自动发起，保留记录并可手动重试', (WidgetTester tester) async {
    final FakeNetworkStatusMonitor network = FakeNetworkStatusMonitor(
      online: false,
    );
    final ScriptedAiClient aiClient = ScriptedAiClient(
      qaResponses: <String>[
        '{"answer": ',
        '{"answer": ',
        '{"answer": ',
        MockAiResponses.defaultQaJson,
      ],
    );
    final AppDependencies dependencies = await pumpApp(
      tester,
      networkStatus: network,
      aiClient: aiClient,
    );

    await openQa(tester);
    await typeAndSend(tester, '一直失败的问题');
    await goOnline(tester, network);

    expect(find.text('多次自动重试未成功，可手动重试'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);
    expect(aiClient.qaCalls, 3);

    final List<Map<String, Object?>> rows = await queryDb(
      tester,
      dependencies,
      'SELECT * FROM pending_submissions',
    );
    expect(rows.length, 1);
    expect(rows.single['status'], 'manual');
    expect(rows.single['retry_count'], 3);

    // 首次 + 2 次自动重试（合计 3 次）后不再自动发起：
    // 再次断网 / 恢复网络也不应产生第 4 次请求。
    network.setOnline(false);
    await tester.pump();
    await goOnline(tester, network);
    expect(aiClient.qaCalls, 3);
    final List<Map<String, Object?>> afterRetry = await queryDb(
      tester,
      dependencies,
      'SELECT * FROM pending_submissions',
    );
    expect(afterRetry.single['status'], 'manual');
    expect(afterRetry.single['retry_count'], 3);

    await tester.tap(find.text('重试'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();

    expect(find.text(defaultAnswer), findsOneWidget);
    expect(find.text('多次自动重试未成功，可手动重试'), findsNothing);
    expect(await countDb(tester, dependencies, 'pending_submissions'), 0);
    // 手动重试不新增提问。
    expect(find.byType(QaUserTextBubble), findsOneWidget);
  });

  testWidgets('AC-06 断网生成计划入队，联网成功后直接进入预览', (WidgetTester tester) async {
    final FakeNetworkStatusMonitor network = FakeNetworkStatusMonitor(
      online: false,
    );
    final AppDependencies dependencies = await pumpApp(
      tester,
      networkStatus: network,
    );

    await openPlanInput(tester);
    await submitPlanRequest(
      tester,
      exam: '考研英语一',
      ddl: DateTime.now().add(const Duration(days: 10)),
    );

    expect(find.text(queuedTitle), findsOneWidget);
    expect(await countDb(tester, dependencies, 'pending_submissions'), 1);
    final List<Map<String, Object?>> rows = await queryDb(
      tester,
      dependencies,
      'SELECT * FROM pending_submissions',
    );
    expect(rows.single['type'], 'plan');
    expect(rows.single['payload_json'] as String, contains('考研英语一'));

    await goOnline(tester, network);

    expect(find.text('预览计划'), findsOneWidget);
    expect(await countDb(tester, dependencies, 'pending_submissions'), 0);
    // 生成成功但尚未采纳：不写库。
    expect(await countDb(tester, dependencies, 'plans'), 0);
  });

  testWidgets('AC-06 不在生成流程内时，计划页出现一次性「计划已生成，去查看」', (
    WidgetTester tester,
  ) async {
    final FakeNetworkStatusMonitor network = FakeNetworkStatusMonitor(
      online: false,
    );
    final AppDependencies dependencies = await pumpApp(
      tester,
      networkStatus: network,
    );

    await openPlanInput(tester);
    await submitPlanRequest(
      tester,
      exam: '考研政治',
      ddl: DateTime.now().add(const Duration(days: 10)),
    );
    expect(find.text(queuedTitle), findsOneWidget);

    // 退出生成流程：返回输入页，再回到计划页。
    await tester.tap(find.byIcon(LucideIcons.arrowLeft));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(LucideIcons.arrowLeft));
    await tester.pumpAndSettle();
    expect(find.text('还没有学习计划'), findsOneWidget);

    await goOnline(tester, network);

    expect(find.text('计划已生成，去查看'), findsOneWidget);
    expect(await countDb(tester, dependencies, 'pending_submissions'), 0);

    await tester.tap(find.text('计划已生成，去查看'));
    await tester.pumpAndSettle();
    expect(find.text('预览计划'), findsOneWidget);
    expect(find.text('采纳计划'), findsOneWidget);
    // 一次性：返回计划页后提示不再出现。
    await tester.tap(find.byIcon(LucideIcons.arrowLeft));
    await tester.pumpAndSettle();
    expect(find.text('计划已生成，去查看'), findsNothing);
  });

  testWidgets('AC-07 拍照入队记临时路径，成功后删文件并清空路径', (WidgetTester tester) async {
    final FakeNetworkStatusMonitor network = FakeNetworkStatusMonitor(
      online: false,
    );
    final FakeTempImageStore tempImages = FakeTempImageStore();
    final FakeQuestionImagePicker picker = FakeQuestionImagePicker(
      bytes: _tinyPng,
    );
    final AppDependencies dependencies = await pumpApp(
      tester,
      networkStatus: network,
      tempImageStore: tempImages,
      imagePicker: picker,
    );

    await openQa(tester);
    await tester.tap(find.byKey(const ValueKey<String>('qa-camera')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    expect(find.text(queuedTitle), findsOneWidget);
    expect(tempImages.files.length, 1);
    final List<Map<String, Object?>> rows = await queryDb(
      tester,
      dependencies,
      'SELECT * FROM pending_submissions',
    );
    final String imagePath = rows.single['image_path']! as String;
    expect(tempImages.files.containsKey(imagePath), isTrue);

    await goOnline(tester, network);

    expect(tempImages.files, isEmpty);
    expect(tempImages.deleted, <String>[imagePath]);
    expect(await countDb(tester, dependencies, 'pending_submissions'), 0);
    expect(
      find.text('示例解答：先配方得到 f(x)=(x-2)²-1，再比较区间端点与顶点的取值。'),
      findsOneWidget,
    );
  });

  testWidgets('AC-08 杀进程重启后队列仍在，联网继续重试并出答案', (WidgetTester tester) async {
    final FakeNetworkStatusMonitor network = FakeNetworkStatusMonitor(
      online: false,
    );
    final ScriptedAiClient aiClient = ScriptedAiClient();
    final AppDependencies dependencies = await pumpApp(
      tester,
      networkStatus: network,
      aiClient: aiClient,
    );

    await openQa(tester);
    await typeAndSend(tester, '重启前的问题');
    expect(await countDb(tester, dependencies, 'pending_submissions'), 1);

    await restartApp(tester, dependencies);
    expect(await countDb(tester, dependencies, 'pending_submissions'), 1);
    expect(aiClient.qaCalls, 0);

    await goOnline(tester, network);
    expect(await countDb(tester, dependencies, 'pending_submissions'), 0);
    expect(aiClient.qaCalls, 1);

    // 重启后的会话是空的：答案补回会话，不丢结果。
    await openQa(tester);
    expect(find.text('重启前的问题'), findsOneWidget);
    expect(find.text(defaultAnswer), findsOneWidget);
  });

  testWidgets('AC-09/AC-10 调用失败：错误气泡可重试、不新增提问、页面可继续使用', (
    WidgetTester tester,
  ) async {
    final ScriptedAiClient aiClient = ScriptedAiClient(
      qaResponses: <String>['{"answer": ', MockAiResponses.defaultQaJson],
    );
    final AppDependencies dependencies = await pumpApp(
      tester,
      aiClient: aiClient,
    );

    await openQa(tester);
    await typeAndSend(tester, '第一道题');
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('解答失败，请重试'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);
    expect(await countDb(tester, dependencies, 'pending_submissions'), 0);

    await tester.tap(find.text('重试'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text(defaultAnswer), findsOneWidget);
    expect(find.text('解答失败，请重试'), findsNothing);
    expect(find.byType(QaUserTextBubble), findsOneWidget);
    expect(aiClient.qaCalls, 2);

    // 失败后仍可继续提问。
    await typeAndSend(tester, '第二道题');
    await tester.pump(const Duration(milliseconds: 50));
    expect(aiClient.qaCalls, 3);
    await tester.drag(find.byType(ListView), const Offset(0, -1200));
    await tester.pump();
    expect(find.text('第二道题'), findsOneWidget);
  });
}

/// 1×1 透明 PNG：图片气泡与 Image.memory 解码的最小合法样本。
final Uint8List _tinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8'
  'z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);
