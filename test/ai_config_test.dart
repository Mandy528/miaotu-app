import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miaotu/core/network/ai_failure.dart';
import 'package:miaotu/core/storage/api_config.dart';
import 'package:miaotu/core/storage/config_store.dart';
import 'package:miaotu/core/ui/app_text_button.dart';

import 'support/fakes.dart';
import 'support/test_app.dart';
import 'support/ui_actions.dart';

const String baseUrlValue = 'https://api.example.com/v1';
const String qaModelValue = 'glm-4.6v-flashx';
const String planModelValue = 'glm-4.5-flash';
const String apiKeyValue = 'sk-local-secret-3f7a';

/// 点「测试连接」并核对结果行（SPEC M11 2.7）。
Future<void> _probeAndExpect(
  WidgetTester tester,
  List<AiProbeResult> results,
  List<String> lines,
) async {
  await pumpApp(
    tester,
    connectionTester: FakeAiConnectionTester(results: results),
  );
  await openAiConfigPage(tester);
  await tapTestConnection(tester);
  for (final String line in lines) {
    expect(find.text(line), findsOneWidget);
  }
}

void main() {
  testWidgets('AC-01 P-13 只放入口，P-16 四行默认值、无保存按钮', (
    WidgetTester tester,
  ) async {
    await pumpApp(
      tester,
      configStore: FakeConfigStore(),
      secureKeyStore: FakeSecureKeyStore(),
    );
    await tapTab(tester, '我的');

    // P-13 不再内嵌输入框组与保存按钮，只有「AI 配置」列表项。
    expect(find.text('AI 配置'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('保存配置'), findsNothing);

    await openAiConfigPage(tester);

    expect(find.byType(TextField), findsNWidgets(4));
    expect(find.text('保存配置'), findsNothing);
    expect(find.text('恢复默认'), findsOneWidget);
    expect(
      tester.widget<TextField>(profileField(0)).controller!.text,
      ApiConfig.defaultBaseUrl,
    );
    expect(
      tester.widget<TextField>(profileField(1)).controller!.text,
      ApiConfig.defaultQaModel,
    );
    expect(
      tester.widget<TextField>(profileField(2)).controller!.text,
      ApiConfig.defaultPlanModel,
    );
    expect(tester.widget<TextField>(profileField(3)).controller!.text, isEmpty);
  });

  testWidgets('AC-01 前三行必填、Key 可空：空值不保存并显示字段错误', (
    WidgetTester tester,
  ) async {
    final FakeConfigStore configStore = FakeConfigStore();
    final FakeSecureKeyStore secureKeyStore = FakeSecureKeyStore();
    await pumpApp(
      tester,
      configStore: configStore,
      secureKeyStore: secureKeyStore,
    );
    await openAiConfigPage(tester);

    await tester.enterText(profileField(0), '');
    await tester.enterText(profileField(1), '');
    await tester.enterText(profileField(2), '');
    // 测试连接前先走同一套保存校验，不通过就不发请求。
    await tapTestConnection(tester);

    expect(find.text('请输入服务地址'), findsOneWidget);
    expect(find.text('请输入答疑模型'), findsOneWidget);
    expect(find.text('请输入计划模型'), findsOneWidget);
    expect(configStore.values, isEmpty);
    expect(secureKeyStore.apiKey ?? '', isEmpty);

    // Key 留空也能保存：即演示模式。
    await tester.enterText(profileField(0), baseUrlValue);
    await tester.enterText(profileField(1), qaModelValue);
    await tester.enterText(profileField(2), planModelValue);
    await leaveAiConfigPage(tester);

    expect(
      configStore.values[SharedPreferencesConfigStore.baseUrlKey],
      baseUrlValue,
    );
    expect(secureKeyStore.apiKey ?? '', isEmpty);
  });

  testWidgets('AC-01 保存分流：离开 P-16 即保存，Key 只进安全存储', (
    WidgetTester tester,
  ) async {
    final FakeConfigStore configStore = FakeConfigStore();
    final FakeSecureKeyStore secureKeyStore = FakeSecureKeyStore();
    await pumpApp(
      tester,
      configStore: configStore,
      secureKeyStore: secureKeyStore,
    );
    await openAiConfigPage(tester);

    await tester.enterText(profileField(0), '  $baseUrlValue  ');
    await tester.enterText(profileField(1), qaModelValue);
    await tester.enterText(profileField(2), planModelValue);
    await tester.enterText(profileField(3), apiKeyValue);
    await leaveAiConfigPage(tester);

    expect(
      configStore.values[SharedPreferencesConfigStore.baseUrlKey],
      baseUrlValue,
    );
    expect(
      configStore.values[SharedPreferencesConfigStore.qaModelKey],
      qaModelValue,
    );
    expect(
      configStore.values[SharedPreferencesConfigStore.planModelKey],
      planModelValue,
    );
    expect(secureKeyStore.apiKey, apiKeyValue);
    // 已回到「我的」。
    expect(find.text('复习笔记'), findsOneWidget);
  });

  testWidgets('AC-02 Key 默认密文只露后四位，眼睛图标可切明文', (
    WidgetTester tester,
  ) async {
    await pumpApp(tester);
    await openAiConfigPage(tester);
    await tester.enterText(profileField(3), apiKeyValue);
    await tester.pump();

    final String masked = '${'•' * (apiKeyValue.length - 4)}3f7a';
    expect(renderedFieldText(tester, profileField(3)), masked);
    expect(
      tester.widget<TextField>(profileField(3)).controller!.text,
      apiKeyValue,
    );

    await tester.tap(find.byKey(const ValueKey<String>('api-key-visibility')));
    await tester.pump();
    expect(renderedFieldText(tester, profileField(3)), apiKeyValue);

    await tester.tap(find.byKey(const ValueKey<String>('api-key-visibility')));
    await tester.pump();
    expect(renderedFieldText(tester, profileField(3)), masked);
  });

  testWidgets('AC-03 测试连接成功：两个模型分行显示连接正常', (
    WidgetTester tester,
  ) async {
    await _probeAndExpect(tester, <AiProbeResult>[
      const AiProbeResult(statusCode: 200),
      const AiProbeResult(statusCode: 200),
    ], <String>['答疑模型 · 连接正常', '计划模型 · 连接正常']);
  });

  testWidgets('AC-03 测试连接失败：Key 无效与模型名不存在', (
    WidgetTester tester,
  ) async {
    await _probeAndExpect(tester, <AiProbeResult>[
      const AiProbeResult(failure: AiFailureKind.invalidKey, statusCode: 401),
      const AiProbeResult(failure: AiFailureKind.modelNotFound, statusCode: 404),
    ], <String>['答疑模型 · API Key 无效（401）', '计划模型 · 模型名不存在（404）']);
  });

  testWidgets('AC-03 测试连接失败：两个模型都被限流', (
    WidgetTester tester,
  ) async {
    await _probeAndExpect(tester, <AiProbeResult>[
      const AiProbeResult(failure: AiFailureKind.rateLimited, statusCode: 429),
      const AiProbeResult(failure: AiFailureKind.rateLimited, statusCode: 429),
    ], <String>[
      '答疑模型 · 能连通，但当前被限流（429）',
      '计划模型 · 能连通，但当前被限流（429）',
    ]);
  });

  testWidgets('AC-03 测试连接失败：连不上服务地址', (
    WidgetTester tester,
  ) async {
    await _probeAndExpect(tester, <AiProbeResult>[
      const AiProbeResult(failure: AiFailureKind.offline),
    ], <String>['无法连接服务地址 · 检查网络或地址是否以 /v4 结尾']);
  });

  testWidgets('AC-04 改 Key 或模型名后，上一次测试结果立即清空', (
    WidgetTester tester,
  ) async {
    await pumpApp(tester);
    await openAiConfigPage(tester);

    await tapTestConnection(tester);
    expect(find.text('答疑模型 · 连接正常'), findsOneWidget);

    await tester.enterText(profileField(3), 'sk-changed-key');
    await tester.pump();
    expect(find.text('答疑模型 · 连接正常'), findsNothing);

    // 再测：先保存当前输入，用保存后的配置发请求。
    await tapTestConnection(tester);
    expect(find.text('答疑模型 · 连接正常'), findsOneWidget);

    await tester.enterText(profileField(1), 'glm-4.5-flash');
    await tester.pump();
    expect(find.text('答疑模型 · 连接正常'), findsNothing);
  });

  testWidgets('AC-22 实际请求地址：尾斜杠归一、不重复拼接、只读', (
    WidgetTester tester,
  ) async {
    await pumpApp(
      tester,
      configStore: FakeConfigStore(),
      secureKeyStore: FakeSecureKeyStore(),
      // 测试环境 Ahem 字体每字符宽=字号，390 宽下完整 URL 必然省略；
      // 加宽视口才能逐字核对三种拼接结果。
      physicalSize: const Size(1200 * 3, 844 * 3),
    );
    await openAiConfigPage(tester);

    Text actual() => tester.widget<Text>(
      find.byKey(const ValueKey<String>('actual-request-url')),
    );

    // DESIGN 6.22 示例：默认地址拼出完整请求地址。
    expect(
      actual().data,
      '实际请求 https://open.bigmodel.cn/api/paas/v4/chat/completions',
    );

    // 带尾斜杠。
    await tester.enterText(profileField(0), 'https://a.b/');
    await tester.pump();
    expect(actual().data, '实际请求 https://a.b/chat/completions');

    // 不带尾斜杠。
    await tester.enterText(profileField(0), 'https://a.b');
    await tester.pump();
    expect(actual().data, '实际请求 https://a.b/chat/completions');

    // 已含 /chat/completions：不重复拼接。
    await tester.enterText(profileField(0), 'https://a.b/chat/completions');
    await tester.pump();
    expect(actual().data, '实际请求 https://a.b/chat/completions');

    // 重复斜杠归一，协议部分的 // 保留。
    await tester.enterText(profileField(0), 'https://a.b//');
    await tester.pump();
    expect(actual().data, '实际请求 https://a.b/chat/completions');

    // 只读、不可编辑：表单仍只有四个输入框，这一行是纯文本。
    expect(find.byType(TextField), findsNWidgets(4));
    expect(actual().maxLines, 1);
    expect(actual().softWrap, isFalse);
  });

  testWidgets('AC-22 超长地址中部省略且不换行', (WidgetTester tester) async {
    await pumpApp(
      tester,
      configStore: FakeConfigStore(),
      secureKeyStore: FakeSecureKeyStore(),
      physicalSize: const Size(1200 * 3, 844 * 3),
    );
    await openAiConfigPage(tester);

    final String longHost = List<String>.filled(120, 'a').join();
    await tester.enterText(profileField(0), 'https://$longHost.example.com/v4');
    await tester.pump();

    final Text line = tester.widget<Text>(
      find.byKey(const ValueKey<String>('actual-request-url')),
    );
    expect(line.data, contains('…'));
    expect(line.data!.startsWith('实际请求 https://'), isTrue);
    expect(line.data!.endsWith('/chat/completions'), isTrue);
    expect(line.maxLines, 1);
    expect(line.softWrap, isFalse);
  });

  testWidgets('AC-23 恢复默认：三格回默认、Key 不变、Toast、无对话框', (
    WidgetTester tester,
  ) async {
    final FakeConfigStore configStore = FakeConfigStore.configured();
    await pumpApp(tester, configStore: configStore);
    await openAiConfigPage(tester);

    // 已保存的是非默认值，按钮可点。
    expect(
      tester
          .widget<AppTextButton>(
            find.byKey(const ValueKey<String>('ai-restore-defaults')),
          )
          .enabled,
      isTrue,
    );

    await tester.enterText(profileField(3), apiKeyValue);
    await tester.enterText(profileField(0), 'https://other.example.com/v9');
    await tester.enterText(profileField(1), 'glm-custom-qa');
    await tester.enterText(profileField(2), 'glm-custom-plan');
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey<String>('ai-restore-defaults')));
    await tester.pumpAndSettle();

    expect(
      tester.widget<TextField>(profileField(0)).controller!.text,
      ApiConfig.defaultBaseUrl,
    );
    expect(
      tester.widget<TextField>(profileField(1)).controller!.text,
      ApiConfig.defaultQaModel,
    );
    expect(
      tester.widget<TextField>(profileField(2)).controller!.text,
      ApiConfig.defaultPlanModel,
    );
    // 绝不动 API Key。
    expect(tester.widget<TextField>(profileField(3)).controller!.text, apiKeyValue);
    expect(
      configStore.values[SharedPreferencesConfigStore.baseUrlKey],
      ApiConfig.defaultBaseUrl,
    );
    expect(find.text('已恢复默认值'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);

    // 三格均已默认：按钮置灰不可点。
    expect(
      tester
          .widget<AppTextButton>(
            find.byKey(const ValueKey<String>('ai-restore-defaults')),
          )
          .enabled,
      isFalse,
    );
  });

  testWidgets('AC-23 三格均默认时恢复按钮不可点', (WidgetTester tester) async {
    await pumpApp(
      tester,
      configStore: FakeConfigStore(),
      secureKeyStore: FakeSecureKeyStore(),
    );
    await openAiConfigPage(tester);

    expect(
      tester
          .widget<AppTextButton>(
            find.byKey(const ValueKey<String>('ai-restore-defaults')),
          )
          .enabled,
      isFalse,
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('ai-restore-defaults')),
      warnIfMissed: false,
    );
    await tester.pumpAndSettle();
    expect(find.text('已恢复默认值'), findsNothing);
  });

  testWidgets('服务地址保存前规范化并校验格式', (WidgetTester tester) async {
    final FakeConfigStore configStore = FakeConfigStore();
    final FakeSecureKeyStore secureKeyStore = FakeSecureKeyStore();
    await pumpApp(
      tester,
      configStore: configStore,
      secureKeyStore: secureKeyStore,
    );
    await openAiConfigPage(tester);

    // 首尾空格、中间空格、零宽字符都要清掉后再保存。
    await tester.enterText(profileField(0), ' https://api.exa\u200B mple.com/v4 ');
    await leaveAiConfigPage(tester);

    expect(find.text('服务地址格式不正确'), findsNothing);
    expect(
      configStore.values[SharedPreferencesConfigStore.baseUrlKey],
      'https://api.example.com/v4',
    );

    // 非 https 一律不合格：重新进入后点测试连接触发校验，不写入存储。
    await openAiConfigPage(tester);
    await tester.enterText(profileField(0), 'http://api.example.com/v4');
    await tapTestConnection(tester);
    expect(find.text('服务地址格式不正确'), findsOneWidget);
    expect(
      configStore.values[SharedPreferencesConfigStore.baseUrlKey],
      'https://api.example.com/v4',
    );

    // 空地址仍提示必填。
    await tester.enterText(profileField(0), '   ');
    await tapTestConnection(tester);
    expect(find.text('请输入服务地址'), findsOneWidget);
  });
}
