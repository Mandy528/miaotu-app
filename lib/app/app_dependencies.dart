import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../core/db/app_database.dart';
import '../core/db/database_schema.dart';
import '../core/media/question_image_picker.dart';
import '../core/network/ai_client.dart';
import '../core/storage/api_config.dart';
import '../core/storage/config_store.dart';

/// 应用外部依赖的唯一创建与注入点：main 里创建，测试里替换实现。
class AppDependencies {
  const AppDependencies({
    required this.database,
    required this.configStore,
    required this.secureKeyStore,
    required this.aiClient,
    required this.imagePicker,
    required this.initialConfig,
  });

  final AppDatabase database;
  final ConfigStore configStore;
  final SecureKeyStore secureKeyStore;
  final AiClient aiClient;
  final QuestionImagePicker imagePicker;
  final ApiConfig initialConfig;

  /// 生产装配：真实存储、真实 SQLite 文件、Mock AI、系统相机与相册。
  static Future<AppDependencies> production() async {
    final SharedPreferences preferences = await SharedPreferences.getInstance();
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
    );
  }

  /// 启动装配：读取本地配置并初始化数据库，应用启动即完成建表。
  static Future<AppDependencies> initialize({
    required AppDatabase database,
    required ConfigStore configStore,
    required SecureKeyStore secureKeyStore,
    required AiClient aiClient,
    required QuestionImagePicker imagePicker,
  }) async {
    final String? baseUrl = await configStore.readBaseUrl();
    final String? model = await configStore.readModel();
    final String? apiKey = await secureKeyStore.readApiKey();
    await database.open();

    return AppDependencies(
      database: database,
      configStore: configStore,
      secureKeyStore: secureKeyStore,
      aiClient: aiClient,
      imagePicker: imagePicker,
      initialConfig: ApiConfig(
        baseUrl: baseUrl ?? '',
        model: model ?? '',
        apiKey: apiKey ?? '',
      ),
    );
  }
}

