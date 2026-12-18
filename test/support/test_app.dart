import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miaotu/app/app_dependencies.dart';
import 'package:miaotu/app/miaotu_app.dart';
import 'package:miaotu/core/db/app_database.dart';
import 'package:miaotu/core/network/ai_client.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fakes.dart';

/// 所有测试都从这个接缝进入：构造依赖 → 启动应用根组件。
Future<AppDependencies> buildTestDependencies({
  FakeConfigStore? configStore,
  FakeSecureKeyStore? secureKeyStore,
  MockAiResponses responses = const MockAiResponses(),
}) async {
  return AppDependencies.initialize(
    database: AppDatabase(
      factory: databaseFactoryFfi,
      resolvePath: () async => inMemoryDatabasePath,
    ),
    configStore: configStore ?? FakeConfigStore(),
    secureKeyStore: secureKeyStore ?? FakeSecureKeyStore(),
    aiClient: MockAiClient(responses: responses),
  );
}

/// 固定手机视口 + 关闭动效，保证组件测试稳定。
void configureTestView(WidgetTester tester) {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(
    tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
  );
}

Future<void> showApp(WidgetTester tester, AppDependencies dependencies) async {
  await tester.pumpWidget(MiaotuApp(dependencies: dependencies));
  await tester.pump();
}

Future<AppDependencies> pumpApp(
  WidgetTester tester, {
  FakeConfigStore? configStore,
  FakeSecureKeyStore? secureKeyStore,
  MockAiResponses responses = const MockAiResponses(),
}) async {
  configureTestView(tester);
  sqfliteFfiInit();
  late AppDependencies dependencies;
  await tester.runAsync(() async {
    dependencies = await buildTestDependencies(
      configStore: configStore,
      secureKeyStore: secureKeyStore,
      responses: responses,
    );
  });
  await showApp(tester, dependencies);
  return dependencies;
}
