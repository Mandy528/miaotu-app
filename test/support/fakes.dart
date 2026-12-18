import 'package:miaotu/core/network/ai_client.dart';
import 'package:miaotu/core/network/ai_models.dart';
import 'package:miaotu/core/network/ai_response_parser.dart';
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

/// 按脚本依次返回计划原始 JSON 的 AI 客户端：用于生成成功/失败/重试与覆盖场景。
/// 非法 JSON 与普通 Mock 一样走真实解析链路并抛 [AiParseException]。
class ScriptedAiClient implements AiClient {
  ScriptedAiClient({required this.planResponses});

  final List<String> planResponses;
  int _calls = 0;

  int get calls => _calls;

  @override
  Future<QaAnswer> answerQuestion(String question) async {
    return AiResponseParser.parseQa(MockAiResponses.defaultQaJson);
  }

  @override
  Future<PlanDraft> generatePlan({
    required String examContent,
    required String ddl,
  }) async {
    final int index = _calls < planResponses.length
        ? _calls
        : planResponses.length - 1;
    _calls += 1;
    return AiResponseParser.parsePlan(planResponses[index]);
  }
}
