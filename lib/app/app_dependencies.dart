import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../core/db/app_database.dart';
import '../core/db/database_schema.dart';
import '../core/media/question_image_picker.dart';
import '../core/media/temp_image_store.dart';
import '../core/network/ai_client.dart';
import '../core/network/network_status.dart';
import '../core/notifications/reminder_platform.dart';
import '../core/storage/api_config.dart';
import '../core/storage/config_store.dart';
import '../core/storage/plan_adjust_store.dart';
import '../core/storage/reminder_store.dart';

/// 应用外部依赖的唯一创建与注入点：main 里创建，测试里替换实现。
class AppDependencies {
  const AppDependencies({
    required this.database,
    required this.configStore,
    required this.secureKeyStore,
    required this.aiClient,
    required this.imagePicker,
    required this.networkStatus,
    required this.tempImageStore,
    required this.initialConfig,
    required this.reminderStore,
    required this.reminderScheduler,
    required this.notificationPermission,
    required this.clock,
    required this.initialReminder,
    required this.planAdjustStore,
  });

  final AppDatabase database;
  final ConfigStore configStore;
  final SecureKeyStore secureKeyStore;
  final AiClient aiClient;
  final QuestionImagePicker imagePicker;

  /// 网络状态只由系统连接事件驱动（SPEC M4 4）。
  final NetworkStatusMonitor networkStatus;

  /// 离线入队时的临时图片文件（SPEC M4 4）。
  final TempImageStore tempImageStore;
  final ApiConfig initialConfig;

  /// 提醒配置（开关 + 时间）的偏好存储与启动快照（SPEC M5 2.5）。
  final ReminderSettingsStore reminderStore;
  final ReminderScheduler reminderScheduler;
  final NotificationPermissionGateway notificationPermission;
  final ReminderClock clock;
  final ReminderSettings initialReminder;

  /// 自动重排的幂等标记（SPEC M7 2.1）：只写偏好存储。
  final PlanAdjustStore planAdjustStore;

  /// 生产装配：真实存储、真实 SQLite 文件、Mock AI、系统相机与相册。
  static Future<AppDependencies> production() async {
    final SharedPreferences preferences = await SharedPreferences.getInstance();
    final PlatformReminderPlatform reminderPlatform = PlatformReminderPlatform();
    return initialize(
      database: AppDatabase(
        factory: databaseFactory,
        resolvePath: () async {
          final String directory = await getDatabasesPath();
          return '$directory/${DatabaseSchema.databaseName}';
        },
      ),
      configStore: SharedPreferencesConfigStore(preferences),
      secureKeyStore: FlutterSecureKeyStore(const FlutterSecureStorage()),
      aiClient: const MockAiClient(),
      imagePicker: ImagePickerQuestionImagePicker(ImagePicker()),
      networkStatus: PlatformChannelNetworkStatusMonitor(),
      tempImageStore: FileTempImageStore(),
      reminderStore: SharedPreferencesReminderSettingsStore(preferences),
      reminderScheduler: reminderPlatform,
      notificationPermission: reminderPlatform,
      clock: reminderPlatform,
      planAdjustStore: SharedPreferencesPlanAdjustStore(preferences),
    );
  }

  /// 启动装配：读取本地配置、初始化数据库并启动网络状态监听。
  static Future<AppDependencies> initialize({
    required AppDatabase database,
    required ConfigStore configStore,
    required SecureKeyStore secureKeyStore,
    required AiClient aiClient,
    required QuestionImagePicker imagePicker,
    required NetworkStatusMonitor networkStatus,
    required TempImageStore tempImageStore,
    required ReminderSettingsStore reminderStore,
    required ReminderScheduler reminderScheduler,
    required NotificationPermissionGateway notificationPermission,
    required ReminderClock clock,
    required PlanAdjustStore planAdjustStore,
  }) async {
    final String? baseUrl = await configStore.readBaseUrl();
    final String? model = await configStore.readModel();
    final String? apiKey = await secureKeyStore.readApiKey();
    final bool? reminderEnabled = await reminderStore.readEnabled();
    final int? reminderMinutes = await reminderStore.readMinutes();
    await database.open();
    await networkStatus.start();

    return AppDependencies(
      database: database,
      configStore: configStore,
      secureKeyStore: secureKeyStore,
      aiClient: aiClient,
      imagePicker: imagePicker,
      networkStatus: networkStatus,
      tempImageStore: tempImageStore,
      initialConfig: ApiConfig(
        baseUrl: baseUrl ?? '',
        model: model ?? '',
        apiKey: apiKey ?? '',
      ),
      reminderStore: reminderStore,
      reminderScheduler: reminderScheduler,
      notificationPermission: notificationPermission,
      clock: clock,
      planAdjustStore: planAdjustStore,
      initialReminder: ReminderSettings(
        enabled: reminderEnabled ?? false,
        minutes: reminderMinutes ?? ReminderSettings.defaultMinutes,
      ),
    );
  }
}
