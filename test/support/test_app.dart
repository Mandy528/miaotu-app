import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miaotu/app/app_dependencies.dart';
import 'package:miaotu/app/miaotu_app.dart';
import 'package:miaotu/core/db/app_database.dart';
import 'package:miaotu/core/media/question_image_picker.dart';
import 'package:miaotu/core/network/ai_client.dart';
import 'package:miaotu/core/network/ai_failure.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fakes.dart';

/// 所有测试都从这个接缝进入：构造依赖 → 启动应用根组件。
Future<AppDependencies> buildTestDependencies({
  FakeConfigStore? configStore,
  FakeSecureKeyStore? secureKeyStore,
  MockAiResponses? responses,
  AiClient? aiClient,
  AiConnectionTester? connectionTester,
  QuestionImagePicker? imagePicker,
  FakeNetworkStatusMonitor? networkStatus,
  FakeTempImageStore? tempImageStore,
  FakeReminderSettingsStore? reminderStore,
  FakeReminderScheduler? reminderScheduler,
  FakeNotificationPermissionGateway? notificationPermission,
  FakeReminderClock? clock,
  FakePlanAdjustStore? planAdjustStore,
  AppDatabase? database,
}) async {
  return AppDependencies.initialize(
    database:
        database ??
        AppDatabase(
          // 同 isolate 执行，让组件测试的 fake async 也能直接等待数据库读写；
          // 关闭单例缓存，避免不同用例共用同一个内存数据库。
          factory: databaseFactoryFfiNoIsolate,
          singleInstance: false,
          resolvePath: () async => inMemoryDatabasePath,
        ),
    configStore: configStore ?? FakeConfigStore.configured(),
    secureKeyStore: secureKeyStore ?? FakeSecureKeyStore.configured(),
    aiClient: aiClient ?? MockAiClient(responses: responses),
    connectionTester: connectionTester ?? FakeAiConnectionTester(),
    imagePicker: imagePicker ?? FakeQuestionImagePicker(),
    networkStatus: networkStatus ?? FakeNetworkStatusMonitor(),
    tempImageStore: tempImageStore ?? FakeTempImageStore(),
    reminderStore: reminderStore ?? FakeReminderSettingsStore(),
    reminderScheduler: reminderScheduler ?? FakeReminderScheduler(),
    notificationPermission:
        notificationPermission ?? FakeNotificationPermissionGateway(),
    clock:
        clock ??
        FakeReminderClock(current: _defaultNow()),
    planAdjustStore: planAdjustStore ?? FakePlanAdjustStore(),
  );
}

/// 默认时钟停在今天 09:00：提醒的排期断言不受真实时间影响。
DateTime _defaultNow() {
  final DateTime now = DateTime.now();
  return DateTime(now.year, now.month, now.day, 9);
}

/// 固定手机视口 + 关闭动效，保证组件测试稳定。
void configureTestView(
  WidgetTester tester, {
  Size physicalSize = const Size(390 * 3, 844 * 3),
}) {
  tester.view.physicalSize = physicalSize;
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
  MockAiResponses? responses,
  AiClient? aiClient,
  AiConnectionTester? connectionTester,
  QuestionImagePicker? imagePicker,
  FakeNetworkStatusMonitor? networkStatus,
  FakeTempImageStore? tempImageStore,
  FakeReminderSettingsStore? reminderStore,
  FakeReminderScheduler? reminderScheduler,
  FakeNotificationPermissionGateway? notificationPermission,
  FakeReminderClock? clock,
  FakePlanAdjustStore? planAdjustStore,
  AppDatabase? database,
  Future<void> Function(AppDependencies dependencies)? seed,
  bool aiConfigured = true,
  Size physicalSize = const Size(390 * 3, 844 * 3),
}) async {
  configureTestView(tester, physicalSize: physicalSize);
  sqfliteFfiInit();
  late AppDependencies dependencies;
  await tester.runAsync(() async {
    dependencies = await buildTestDependencies(
      configStore:
          configStore ??
          (aiConfigured ? FakeConfigStore.configured() : FakeConfigStore()),
      secureKeyStore:
          secureKeyStore ??
          (aiConfigured
              ? FakeSecureKeyStore.configured()
              : FakeSecureKeyStore()),
      responses: responses,
      aiClient: aiClient,
      connectionTester: connectionTester,
      imagePicker: imagePicker,
      networkStatus: networkStatus,
      tempImageStore: tempImageStore,
      reminderStore: reminderStore,
      reminderScheduler: reminderScheduler,
      notificationPermission: notificationPermission,
      clock: clock,
      planAdjustStore: planAdjustStore,
      database: database,
    );
    if (seed != null) {
      await seed(dependencies);
    }
  });
  await showApp(tester, dependencies);
  return dependencies;
}
