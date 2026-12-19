import 'dart:async';
import 'dart:typed_data';

import 'package:miaotu/core/media/question_image_picker.dart';
import 'package:miaotu/core/media/temp_image_store.dart';
import 'package:miaotu/core/network/ai_client.dart';
import 'package:miaotu/core/network/ai_models.dart';
import 'package:miaotu/core/network/ai_response_parser.dart';
import 'package:miaotu/core/network/network_status.dart';
import 'package:miaotu/core/storage/config_store.dart';

/// 记录写入情况的偏好存储替身：保存分流断言依赖这里的痕迹。
class FakeConfigStore implements ConfigStore {
  FakeConfigStore({String? baseUrl, String? model}) {
    if (baseUrl != null) {
      values[SharedPreferencesConfigStore.baseUrlKey] = baseUrl;
    }
    if (model != null) {
      values[SharedPreferencesConfigStore.modelKey] = model;
    }
  }

  /// 已配置状态：默认测试都从这里起步，未配置场景显式传空存储。
  factory FakeConfigStore.configured({
    String baseUrl = 'https://api.miaotu.test/v1',
    String model = 'miaotu-test-model',
  }) {
    return FakeConfigStore(baseUrl: baseUrl, model: model);
  }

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
  FakeSecureKeyStore({this.apiKey});

  /// 已配置状态：与 [FakeConfigStore.configured] 配套使用。
  factory FakeSecureKeyStore.configured({String apiKey = 'sk-miaotu-test'}) {
    return FakeSecureKeyStore(apiKey: apiKey);
  }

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

/// 网络状态替身：测试用 [setOnline] 模拟系统连接事件，不轮询。
class FakeNetworkStatusMonitor implements NetworkStatusMonitor {
  FakeNetworkStatusMonitor({this.online = true});

  final StreamController<bool> _changes = StreamController<bool>.broadcast();

  /// 当前网络状态：测试可读，修改请用 [setOnline]。
  bool online;
  bool started = false;

  @override
  bool get isOnline => online;

  @override
  Stream<bool> get onChanged => _changes.stream;

  @override
  Future<void> start() async {
    started = true;
  }

  @override
  Future<void> dispose() async {
    await _changes.close();
  }

  /// 模拟断网 / 恢复：恢复时队列应自动续跑。
  void setOnline(bool value) {
    if (online == value) {
      return;
    }
    online = value;
    _changes.add(value);
  }
}

/// 临时图片替身：用内存 Map 代替文件系统，记录写入与删除。
class FakeTempImageStore implements TempImageStore {
  final Map<String, Uint8List> files = <String, Uint8List>{};
  final List<String> deleted = <String>[];
  int _sequence = 0;

  @override
  Future<String> save(Uint8List bytes) async {
    _sequence += 1;
    final String path = '/fake/pending-image-$_sequence.png';
    files[path] = bytes;
    return path;
  }

  @override
  Future<Uint8List?> read(String path) async => files[path];

  @override
  Future<void> delete(String path) async {
    files.remove(path);
    deleted.add(path);
  }
}

/// 图片选择替身：按脚本返回固定图片字节，并记录来源调用。
class FakeQuestionImagePicker implements QuestionImagePicker {
  FakeQuestionImagePicker({this.bytes});

  /// 为 null 时模拟用户取消选择。
  Uint8List? bytes;
  final List<QuestionImageSource> calls = <QuestionImageSource>[];

  @override
  Future<PickedQuestionImage?> pick(QuestionImageSource source) async {
    calls.add(source);
    final Uint8List? data = bytes;
    return data == null ? null : PickedQuestionImage(data);
  }
}

/// 按脚本依次返回答疑 / 计划原始 JSON 的 AI 客户端：
/// 非法 JSON 与普通 Mock 一样走真实解析链路并抛 [AiParseException]。
class ScriptedAiClient implements AiClient {
  ScriptedAiClient({
    this.planResponses = const <String>[],
    List<String>? qaResponses,
    this.qaDelay = Duration.zero,
  }) : qaResponses = qaResponses ?? <String>[MockAiResponses.defaultQaJson];

  final List<String> planResponses;
  final List<String> qaResponses;

  /// 答疑请求的模拟耗时，用于观察「正在解答」占位。
  final Duration qaDelay;

  /// 最近一次答疑请求，用于断言图片入参与文字入参。
  QaRequestInput? lastQaInput;

  int _planCalls = 0;
  int _qaCalls = 0;

  int get calls => _planCalls;

  int get qaCalls => _qaCalls;

  @override
  Future<QaAnswer> answerQuestion(QaRequestInput input) async {
    lastQaInput = input;
    final int index = _qaCalls < qaResponses.length
        ? _qaCalls
        : qaResponses.length - 1;
    _qaCalls += 1;
    if (qaDelay > Duration.zero) {
      await Future<void>.delayed(qaDelay);
    }
    return AiResponseParser.parseQa(qaResponses[index]);
  }

  @override
  Future<PlanDraft> generatePlan({
    required String examContent,
    required String ddl,
  }) async {
    final int index = _planCalls < planResponses.length
        ? _planCalls
        : planResponses.length - 1;
    _planCalls += 1;
    return AiResponseParser.parsePlan(planResponses[index]);
  }
}
