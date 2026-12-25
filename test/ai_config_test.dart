import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miaotu/app/app_dependencies.dart';
import 'package:miaotu/core/network/ai_failure.dart';
import 'package:miaotu/core/storage/api_config.dart';
import 'package:miaotu/core/storage/config_store.dart';
import 'package:miaotu/core/ui/app_bottom_nav.dart';
import 'package:miaotu/core/ui/app_demo_banner.dart';
import 'package:miaotu/core/ui/app_ip_image.dart';
import 'package:miaotu/core/ui/app_primary_button.dart';
import 'package:miaotu/features/profile/presentation/profile_page.dart';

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
  await tapTab(tester, '我的');
  await tapTestConnection(tester);
  await tester.pump();
  await tester.pump();
  for (final String line in lines) {
    expect(find.text(line), findsOneWidget);
  }
}

/// 配置卡新增「实际请求地址」一行后变高，点按钮前先等布局稳定并滚到可见（1.7.0+18）。
Future<void> tapSave(WidgetTester tester) async {
  final Finder save = find.text('保存配置');
  await tester.pumpAndSettle();
  await tester.ensureVisible(save);
  await tester.pumpAndSettle();
  await tester.tap(save);
  await tester.pump();
  await tester.pump();
}

Future<void> tapTestConnection(WidgetTester tester) async {
  final Finder button = find.byKey(const ValueKey<String>('ai-test-connection'));
  await tester.pumpAndSettle();
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pump();
  await tester.pump();
}

void main() {
  testWidgets('AC-01 我的页 AI 配置：四行输入、默认值预填、唯一主按钮', (
    WidgetTester tester,
  ) async {
    final FakeConfigStore configStore = FakeConfigStore();
    final FakeSecureKeyStore secureKeyStore = FakeSecureKeyStore();
    await pumpApp(
      tester,
      configStore: configStore,
      secureKeyStore: secureKeyStore,
    );
    await tapTab(tester, '我的');

    final Finder profile = find.byType(ProfilePage);

    expect(
      find.descendant(of: profile, matching: find.byType(TextField)),
      findsNWidgets(4),
    );
    expect(
      find.descendant(of: profile, matching: find.byType(AppPrimaryButton)),
      findsOneWidget,
    );
    expect(find.text('AI 配置'), findsOneWidget);
    expect(find.text('服务地址'), findsOneWidget);
    expect(find.text('答疑模型'), findsOneWidget);
    expect(find.text('计划模型'), findsOneWidget);
    expect(find.text('API Key'), findsOneWidget);
    expect(find.text('测试连接'), findsOneWidget);
    expect(find.text('保存配置'), findsOneWidget);
    expect(find.text('喵途'), findsOneWidget);
    expect(find.text('关于喵途'), findsOneWidget);
    expect(find.text('1.7.0'), findsOneWidget);
    expect(find.text('数据说明'), findsOneWidget);
    expect(find.text('仅存本机'), findsOneWidget);

    // 前三行预填默认值，Key 为空（即演示模式）。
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
    expect(tester.widget<TextField>(profileField(3)).controller!.text, '');

    final Finder avatar = find.descendant(
      of: profile,
      matching: find.byType(AppIpImage),
    );
    expect(avatar, findsOneWidget);
    expect(tester.widget<AppIpImage>(avatar).size, 72);
    expect(tester.widget<AppIpImage>(avatar).variant, AppIpVariant.fullBody);
  });

  testWidgets('AC-02 API Key 默认只露后四位，眼睛图标可临时查看明文', (
    WidgetTester tester,
  ) async {
    await pumpApp(
      tester,
      secureKeyStore: FakeSecureKeyStore(apiKey: apiKeyValue),
    );
    await tapTab(tester, '我的');

    final Finder keyField = profileField(3);

    // 默认：除后四位外全部掩码，明文不出现在界面上。
    final String masked = renderedFieldText(tester, keyField);
    expect(masked.length, apiKeyValue.length);
    expect(masked.endsWith('3f7a'), isTrue);
    expect(masked.startsWith('•'), isTrue);
    expect(masked.contains('sk-'), isFalse);

    await tester.tap(find.byKey(const ValueKey<String>('api-key-visibility')));
    await tester.pump();

    expect(renderedFieldText(tester, keyField), apiKeyValue);

    await tester.tap(find.byKey(const ValueKey<String>('api-key-visibility')));
    await tester.pump();

    expect(renderedFieldText(tester, keyField), isNot(apiKeyValue));
    expect(renderedFieldText(tester, keyField).endsWith('3f7a'), isTrue);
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
    await tapTab(tester, '我的');

    for (int index = 0; index < 3; index++) {
      await tester.enterText(profileField(index), '   ');
    }
    await tapSave(tester);
    await tester.pump();

    expect(find.text('请输入服务地址'), findsOneWidget);
    expect(find.text('请输入答疑模型'), findsOneWidget);
    expect(find.text('请输入计划模型'), findsOneWidget);
    expect(configStore.writtenKeys, isEmpty);
    expect(secureKeyStore.writeCount, 0);
    expect(find.text('配置已保存'), findsNothing);

    await tester.enterText(profileField(0), baseUrlValue);
    await tapSave(tester);
    await tester.pump();

    expect(find.text('请输入服务地址'), findsNothing);
    expect(find.text('请输入答疑模型'), findsOneWidget);
    expect(find.text('请输入计划模型'), findsOneWidget);
  });

  testWidgets('AC-01 保存分流：服务地址与两个模型进偏好存储，Key 只进安全存储', (
    WidgetTester tester,
  ) async {
    final FakeConfigStore configStore = FakeConfigStore();
    final FakeSecureKeyStore secureKeyStore = FakeSecureKeyStore();
    await pumpApp(
      tester,
      configStore: configStore,
      secureKeyStore: secureKeyStore,
    );
    await tapTab(tester, '我的');

    await tester.enterText(profileField(0), '  $baseUrlValue  ');
    await tester.enterText(profileField(1), '  $qaModelValue  ');
    await tester.enterText(profileField(2), '  $planModelValue  ');
    await tester.enterText(profileField(3), '  $apiKeyValue  ');
    await tapSave(tester);
    await tester.pump();
    await tester.pump();

    expect(find.text('配置已保存'), findsOneWidget);
    expect(configStore.values, <String, String>{
      SharedPreferencesConfigStore.baseUrlKey: baseUrlValue,
      SharedPreferencesConfigStore.qaModelKey: qaModelValue,
      SharedPreferencesConfigStore.planModelKey: planModelValue,
    });
    expect(secureKeyStore.apiKey, apiKeyValue);
    expect(secureKeyStore.writeCount, 1);

    // API Key 不得出现在偏好存储里。
    expect(configStore.values.values, isNot(contains(apiKeyValue)));

    // 保存后演示标注条消失（演示模式只看 Key 是否为空）。
    await tapTab(tester, '答疑');
    expect(find.byType(AppDemoBanner), findsNothing);

    // Toast 位于底部 Tab 上方。
    await tapTab(tester, '我的');
    await tapSave(tester);
    await tester.pump();
    await tester.pump();
    expect(
      tester.getBottomLeft(find.text('配置已保存')).dy,
      lessThan(tester.getTopLeft(find.byType(AppBottomNav)).dy),
    );

    // 停留 1.6 s 后淡出（DESIGN.md 6.21）。
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('配置已保存'), findsNothing);
  });

  testWidgets('AC-12 重启后四行配置恢复且 API Key 仍为掩码', (
    WidgetTester tester,
  ) async {
    final FakeConfigStore configStore = FakeConfigStore();
    final FakeSecureKeyStore secureKeyStore = FakeSecureKeyStore();
    await pumpApp(
      tester,
      configStore: configStore,
      secureKeyStore: secureKeyStore,
    );
    await tapTab(tester, '我的');

    await tester.enterText(profileField(0), baseUrlValue);
    await tester.enterText(profileField(1), qaModelValue);
    await tester.enterText(profileField(2), planModelValue);
    await tester.enterText(profileField(3), apiKeyValue);
    await tapSave(tester);
    await tester.pump();
    await tester.pump();
    expect(find.text('配置已保存'), findsOneWidget);

    // 模拟杀进程重启：同一份本地存储，新的依赖与应用实例。
    late AppDependencies restarted;
    await tester.runAsync(() async {
      restarted = await buildTestDependencies(
        configStore: configStore,
        secureKeyStore: secureKeyStore,
      );
    });
    await showApp(tester, restarted);
    await tapTab(tester, '我的');

    expect(
      tester.widget<TextField>(profileField(0)).controller!.text,
      baseUrlValue,
    );
    expect(
      tester.widget<TextField>(profileField(1)).controller!.text,
      qaModelValue,
    );
    expect(
      tester.widget<TextField>(profileField(2)).controller!.text,
      planModelValue,
    );
    expect(
      tester.widget<TextField>(profileField(3)).controller!.text,
      apiKeyValue,
    );
    expect(renderedFieldText(tester, profileField(3)), isNot(apiKeyValue));

    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
  });

  testWidgets('AC-03 测试连接：成功两行分别展示，且用了各自的模型名', (
    WidgetTester tester,
  ) async {
    final FakeAiConnectionTester probeTester = FakeAiConnectionTester();
    await pumpApp(tester, connectionTester: probeTester);
    await tapTab(tester, '我的');

    await tapTestConnection(tester);
    await tester.pump();
    await tester.pump();

    expect(find.text('答疑模型 · 连接正常'), findsOneWidget);
    expect(find.text('计划模型 · 连接正常'), findsOneWidget);
    expect(probeTester.probedModels, <String>[
      'miaotu-test-qa-model',
      'miaotu-test-plan-model',
    ]);
  });

  testWidgets('AC-03 测试连接：Key 无效时只显示答疑模型一行', (
    WidgetTester tester,
  ) async {
    await _probeAndExpect(
      tester,
      const <AiProbeResult>[
        AiProbeResult(failure: AiFailureKind.invalidKey, statusCode: 401),
      ],
      <String>['答疑模型 · API Key 无效（401）'],
    );
  });

  testWidgets('AC-03 测试连接：计划模型名不存在时两行分别说明', (
    WidgetTester tester,
  ) async {
    await _probeAndExpect(
      tester,
      const <AiProbeResult>[
        AiProbeResult(),
        AiProbeResult(failure: AiFailureKind.modelNotFound, statusCode: 404),
      ],
      <String>['答疑模型 · 连接正常', '计划模型 · 模型名不存在（404）'],
    );
  });

  testWidgets('AC-03 测试连接：限流时说明能连通但被限流', (
    WidgetTester tester,
  ) async {
    await _probeAndExpect(
      tester,
      const <AiProbeResult>[
        AiProbeResult(failure: AiFailureKind.rateLimited, statusCode: 429),
      ],
      <String>['答疑模型 · 能连通，但当前被限流（429）'],
    );
  });

  testWidgets('AC-03 测试连接：连不上服务地址时合并成一行', (
    WidgetTester tester,
  ) async {
    await _probeAndExpect(
      tester,
      const <AiProbeResult>[AiProbeResult(failure: AiFailureKind.timeout)],
      <String>['无法连接服务地址 · 检查网络或地址是否以 /v4 结尾'],
    );
  });

  testWidgets('AC-04 改 Key 或模型名后，上一次测试结果立即清空', (
    WidgetTester tester,
  ) async {
    await pumpApp(tester);
    await tapTab(tester, '我的');

    await tapTestConnection(tester);
    await tester.pump();
    await tester.pump();
    expect(find.text('答疑模型 · 连接正常'), findsOneWidget);

    await tester.enterText(profileField(3), 'sk-changed-key');
    await tester.pump();
    expect(find.text('答疑模型 · 连接正常'), findsNothing);

    // 未保存时不允许测试：提示先保存，不产生新结果。
    await tapTestConnection(tester);
    await tester.pump();
    await tester.pump();
    expect(find.text('请先保存配置'), findsOneWidget);
    expect(find.text('答疑模型 · 连接正常'), findsNothing);

    await tapSave(tester);
    await tester.pump();
    await tester.pump();
    await tapTestConnection(tester);
    await tester.pump();
    await tester.pump();
    expect(find.text('答疑模型 · 连接正常'), findsOneWidget);

    await tester.enterText(profileField(1), 'glm-4.5-flash');
    await tester.pump();
    expect(find.text('答疑模型 · 连接正常'), findsNothing);
  });

  testWidgets('1.7.0+18 配置页显示实际请求地址，保存后才切换', (
    WidgetTester tester,
  ) async {
    final FakeConfigStore configStore = FakeConfigStore.configured();
    await pumpApp(tester, configStore: configStore);
    await tapTab(tester, '我的');

    expect(
      find.text('实际请求地址：api.miaotu.test/v1/chat/completions'),
      findsOneWidget,
    );

    // 只改表单不保存：实际请求地址仍显示已保存的那份。
    await tester.enterText(
      profileField(0),
      'https://other.example.com/api/v4',
    );
    await tester.pump();
    expect(
      find.text('实际请求地址：api.miaotu.test/v1/chat/completions'),
      findsOneWidget,
    );

    await tapSave(tester);
    await tester.pump();
    await tester.pump();
    expect(
      find.text('实际请求地址：other.example.com/api/v4/chat/completions'),
      findsOneWidget,
    );
  });

  testWidgets('1.7.0+18 服务地址保存前规范化并校验格式', (
    WidgetTester tester,
  ) async {
    final FakeConfigStore configStore = FakeConfigStore();
    final FakeSecureKeyStore secureKeyStore = FakeSecureKeyStore();
    await pumpApp(
      tester,
      configStore: configStore,
      secureKeyStore: secureKeyStore,
    );
    await tapTab(tester, '我的');

    // 首尾空格、中间空格、零宽字符都要清掉后再保存。
    await tester.enterText(
      profileField(0),
      ' https://api.exa\u200B mple.com/v4 ',
    );
    await tapSave(tester);
    await tester.pump();
    await tester.pump();

    expect(find.text('服务地址格式不正确'), findsNothing);
    expect(
      configStore.values[SharedPreferencesConfigStore.baseUrlKey],
      'https://api.example.com/v4',
    );
    expect(
      tester.widget<TextField>(profileField(0)).controller!.text,
      'https://api.example.com/v4',
    );

    // 非 https 一律不合格。
    await tester.enterText(profileField(0), 'http://api.example.com/v4');
    await tapSave(tester);
    await tester.pump();
    expect(find.text('服务地址格式不正确'), findsOneWidget);
    expect(
      configStore.values[SharedPreferencesConfigStore.baseUrlKey],
      'https://api.example.com/v4',
    );

    // 空地址仍提示必填。
    await tester.enterText(profileField(0), '   ');
    await tapSave(tester);
    await tester.pump();
    expect(find.text('请输入服务地址'), findsOneWidget);
  });

  testWidgets('1.7.0+18 恢复默认地址只回填表单，保存后生效', (
    WidgetTester tester,
  ) async {
    final FakeConfigStore configStore = FakeConfigStore.configured();
    await pumpApp(tester, configStore: configStore);
    await tapTab(tester, '我的');

    await tester.tap(find.text('恢复默认地址'));
    await tester.pump();

    expect(
      tester.widget<TextField>(profileField(0)).controller!.text,
      ApiConfig.defaultBaseUrl,
    );
    // 未保存：实际请求地址仍是已保存的那份。
    expect(
      find.text('实际请求地址：api.miaotu.test/v1/chat/completions'),
      findsOneWidget,
    );

    await tapSave(tester);
    await tester.pump();
    await tester.pump();
    expect(
      find.text(
        '实际请求地址：open.bigmodel.cn/api/paas/v4/chat/completions',
      ),
      findsOneWidget,
    );
    expect(
      configStore.values[SharedPreferencesConfigStore.baseUrlKey],
      ApiConfig.defaultBaseUrl,
    );
  });
}
