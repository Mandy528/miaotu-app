import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 非敏感配置：base_url 与 model，只能写入 shared_preferences。
abstract interface class ConfigStore {
  Future<String?> readBaseUrl();

  Future<String?> readModel();

  Future<void> writeBaseUrl(String baseUrl);

  Future<void> writeModel(String model);
}

/// 敏感配置：API Key，只能写入安全存储。
abstract interface class SecureKeyStore {
  Future<String?> readApiKey();

  Future<void> writeApiKey(String apiKey);
}

class SharedPreferencesConfigStore implements ConfigStore {
  SharedPreferencesConfigStore(this._preferences);

  static const String baseUrlKey = 'ai.base_url';
  static const String modelKey = 'ai.model';

  final SharedPreferences _preferences;

  @override
  Future<String?> readBaseUrl() async => _preferences.getString(baseUrlKey);

  @override
  Future<String?> readModel() async => _preferences.getString(modelKey);

  @override
  Future<void> writeBaseUrl(String baseUrl) async {
    await _preferences.setString(baseUrlKey, baseUrl);
  }

  @override
  Future<void> writeModel(String model) async {
    await _preferences.setString(modelKey, model);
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
