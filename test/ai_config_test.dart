import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miaotu/app/app_dependencies.dart';
import 'package:miaotu/core/storage/config_store.dart';
import 'package:miaotu/core/ui/app_bottom_nav.dart';
import 'package:miaotu/core/ui/app_ip_image.dart';
import 'package:miaotu/core/ui/app_primary_button.dart';
import 'package:miaotu/features/profile/presentation/profile_page.dart';

import 'support/fakes.dart';
import 'support/test_app.dart';
import 'support/ui_actions.dart';

const String baseUrlValue = 'https://api.example.com/v1';
const String modelValue = 'miaotu-test-model';
const String apiKeyValue = 'sk-local-secret';

void main() {
  testWidgets('AC-09 我的页：三个输入框、唯一主按钮、两条静态信息行', (WidgetTester tester) async {
    await pumpApp(tester);
    await tapTab(tester, '我的');

    final Finder profile = find.byType(ProfilePage);

    expect(
      find.descendant(of: profile, matching: find.byType(TextField)),
      findsNWidgets(3),
    );
    expect(
      find.descendant(of: profile, matching: find.byType(AppPrimaryButton)),
      findsOneWidget,
    );
    expect(find.text('AI 配置'), findsOneWidget);
    expect(find.text('Base URL'), findsOneWidget);
    expect(find.text('模型'), findsOneWidget);
    expect(find.text('API Key'), findsOneWidget);
    expect(find.text('保存配置'), findsOneWidget);
    expect(find.text('喵途'), findsOneWidget);
    expect(find.text('关于喵途'), findsOneWidget);
    expect(find.text('1.6.0'), findsOneWidget);
    expect(find.text('数据说明'), findsOneWidget);
    expect(find.text('仅存本机'), findsOneWidget);

    final Finder avatar = find.descendant(
      of: profile,
      matching: find.byType(AppIpImage),
    );
    expect(avatar, findsOneWidget);
    expect(tester.widget<AppIpImage>(avatar).size, 72);
    expect(tester.widget<AppIpImage>(avatar).variant, AppIpVariant.fullBody);

    expect(tester.widget<TextField>(profileField(2)).obscureText, isTrue);
  });

  testWidgets('AC-10 三项必填：空值与纯空格都不保存并显示字段错误', (WidgetTester tester) async {
    final FakeConfigStore configStore = FakeConfigStore();
    final FakeSecureKeyStore secureKeyStore = FakeSecureKeyStore();
    await pumpApp(
      tester,
      configStore: configStore,
      secureKeyStore: secureKeyStore,
    );
    await tapTab(tester, '我的');

    await tester.tap(find.text('保存配置'));
    await tester.pump();

    expect(find.text('请输入 Base URL'), findsOneWidget);
    expect(find.text('请输入模型名称'), findsOneWidget);
    expect(find.text('请输入 API Key'), findsOneWidget);
    expect(configStore.writtenKeys, isEmpty);
    expect(secureKeyStore.writeCount, 0);

    for (int index = 0; index < 3; index++) {
      await tester.enterText(profileField(index), '   ');
    }
    await tester.tap(find.text('保存配置'));
    await tester.pump();

    expect(find.text('请输入 Base URL'), findsOneWidget);
    expect(find.text('请输入模型名称'), findsOneWidget);
    expect(find.text('请输入 API Key'), findsOneWidget);
    expect(configStore.writtenKeys, isEmpty);
    expect(secureKeyStore.writeCount, 0);
    expect(find.text('配置已保存'), findsNothing);

    await tester.enterText(profileField(0), baseUrlValue);
    await tester.tap(find.text('保存配置'));
    await tester.pump();

    expect(find.text('请输入 Base URL'), findsNothing);
    expect(find.text('请输入模型名称'), findsOneWidget);
    expect(find.text('请输入 API Key'), findsOneWidget);
  });

  testWidgets('AC-11/AC-13 保存分流：偏好存储只有两项，安全存储只有 Key', (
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
    await tester.enterText(profileField(1), '  $modelValue  ');
    await tester.enterText(profileField(2), '  $apiKeyValue  ');
    await tester.tap(find.text('保存配置'));
    await tester.pump();
    await tester.pump();

    expect(find.text('配置已保存'), findsOneWidget);
    expect(configStore.values, <String, String>{
      SharedPreferencesConfigStore.baseUrlKey: baseUrlValue,
      SharedPreferencesConfigStore.modelKey: modelValue,
    });
    expect(configStore.writtenKeys, <String>[
      SharedPreferencesConfigStore.baseUrlKey,
      SharedPreferencesConfigStore.modelKey,
    ]);
    expect(secureKeyStore.apiKey, apiKeyValue);
    expect(secureKeyStore.writeCount, 1);

    // API Key 不得出现在偏好存储里。
    expect(configStore.values.values, isNot(contains(apiKeyValue)));
    // 本页没有「测试连接」或 Mock 开关。
    expect(find.text('测试连接'), findsNothing);
    expect(find.textContaining('Mock'), findsNothing);

    // Toast 位于底部 Tab 上方。
    expect(
      tester.getBottomLeft(find.text('配置已保存')).dy,
      lessThan(tester.getTopLeft(find.byType(AppBottomNav)).dy),
    );

    // 停留 1.6 s 后淡出（DESIGN.md 6.21）。
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('配置已保存'), findsNothing);
  });

  testWidgets('AC-12 重启后配置恢复且 API Key 仍为掩码', (WidgetTester tester) async {
    final FakeConfigStore configStore = FakeConfigStore();
    final FakeSecureKeyStore secureKeyStore = FakeSecureKeyStore();
    await pumpApp(
      tester,
      configStore: configStore,
      secureKeyStore: secureKeyStore,
    );
    await tapTab(tester, '我的');

    await tester.enterText(profileField(0), baseUrlValue);
    await tester.enterText(profileField(1), modelValue);
    await tester.enterText(profileField(2), apiKeyValue);
    await tester.tap(find.text('保存配置'));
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
      modelValue,
    );

    final TextField apiKeyField = tester.widget<TextField>(profileField(2));
    expect(apiKeyField.controller!.text, apiKeyValue);
    expect(apiKeyField.obscureText, isTrue);

    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
  });
}
