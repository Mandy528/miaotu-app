import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_config.dart';

/// 非敏感配置：服务地址与两个模型名，只能写入 shared_preferences。
abstract interface class ConfigStore {
  Future<String?> readBaseUrl();

  Future<String?> readQaModel();

  Future<String?> readPlanModel();

  Future<void> writeBaseUrl(String baseUrl);

  Future<void> writeQaModel(String model);

  Future<void> writePlanModel(String model);
}

/// 敏感配置：API Key，只能写入安全存储。
abstract interface class SecureKeyStore {
  Future<String?> readApiKey();

  Future<void> writeApiKey(String apiKey);
}

class SharedPreferencesConfigStore implements ConfigStore {
  SharedPreferencesConfigStore(this._preferences);

  static const String baseUrlKey = 'ai.base_url';
  static const String qaModelKey = 'ai.qa_model';
  static const String planModelKey = 'ai.plan_model';

  final SharedPreferences _preferences;

  @override
  Future<String?> readBaseUrl() async => _preferences.getString(baseUrlKey);

  @override
  Future<String?> readQaModel() async => _preferences.getString(qaModelKey);

  @override
  Future<String?> readPlanModel() async => _preferences.getString(planModelKey);

  @override
  Future<void> writeBaseUrl(String baseUrl) async {
    await _preferences.setString(baseUrlKey, baseUrl);
  }

  @override
  Future<void> writeQaModel(String model) async {
    await _preferences.setString(qaModelKey, model);
  }

  @override
  Future<void> writePlanModel(String model) async {
    await _preferences.setString(planModelKey, model);
  }
}

class FlutterSecureKeyStore implements SecureKeyStore {
  FlutterSecureKeyStore(this._storage);

  static const String apiKeyKey = 'ai.api_key';

  final FlutterSecureStorage _storage;

  @override
  Future<String?> readApiKey() => _storage.read(key: apiKeyKey);

  @override
  Future<void> writeApiKey(String apiKey) async {
    await _storage.write(key: apiKeyKey, value: apiKey);
  }
}

/// 每次请求前读取当前配置（不缓存），保证改完 Key 立即生效（SPEC M11 4）。
Future<ApiConfig> readApiConfig(
  ConfigStore configStore,
  SecureKeyStore secureKeyStore,
) async {
  final String? baseUrl = await configStore.readBaseUrl();
  final String? qaModel = await configStore.readQaModel();
  final String? planModel = await configStore.readPlanModel();
  final String? apiKey = await secureKeyStore.readApiKey();
  return ApiConfig(
    baseUrl: baseUrl == null || baseUrl.trim().isEmpty
        ? ApiConfig.defaultBaseUrl
        : baseUrl,
    qaModel: qaModel == null || qaModel.trim().isEmpty
        ? ApiConfig.defaultQaModel
        : qaModel,
    planModel: planModel == null || planModel.trim().isEmpty
        ? ApiConfig.defaultPlanModel
        : planModel,
    apiKey: apiKey ?? '',
  );
}
