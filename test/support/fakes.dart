import 'package:miaotu/core/storage/config_store.dart';

/// 记录写入情况的偏好存储替身：保存分流断言依赖这里的痕迹。
class FakeConfigStore implements ConfigStore {
  final Map<String, String> values = <String, String>{};
  final List<String> writtenKeys = <String>[];

  @override
  Future<String?> readBaseUrl() async =>
      values[SharedPreferencesConfigStore.baseUrlKey];

  @override
  Future<String?> readModel() async =>
      values[SharedPreferencesConfigStore.modelKey];

  @override
  Future<void> writeBaseUrl(String baseUrl) async {
    values[SharedPreferencesConfigStore.baseUrlKey] = baseUrl;
    writtenKeys.add(SharedPreferencesConfigStore.baseUrlKey);
  }

  @override
  Future<void> writeModel(String model) async {
    values[SharedPreferencesConfigStore.modelKey] = model;
    writtenKeys.add(SharedPreferencesConfigStore.modelKey);
  }
}

/// 安全存储替身：只有 API Key 一个槽位。
class FakeSecureKeyStore implements SecureKeyStore {
  String? apiKey;
  int writeCount = 0;

  @override
  Future<String?> readApiKey() async => apiKey;

  @override
  Future<void> writeApiKey(String apiKey) async {
    this.apiKey = apiKey;
    writeCount += 1;
  }
}
