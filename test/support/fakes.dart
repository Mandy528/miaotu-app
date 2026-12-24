import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:miaotu/core/media/question_image_picker.dart';
import 'package:miaotu/core/media/temp_image_store.dart';
import 'package:miaotu/core/network/ai_client.dart';
import 'package:miaotu/core/network/ai_failure.dart';
import 'package:miaotu/core/network/ai_models.dart';
import 'package:miaotu/core/network/ai_response_parser.dart';
import 'package:miaotu/core/network/network_status.dart';
import 'package:miaotu/core/notifications/reminder_platform.dart';
import 'package:miaotu/core/storage/api_config.dart';
import 'package:miaotu/core/storage/config_store.dart';
import 'package:miaotu/core/storage/plan_adjust_store.dart';
import 'package:miaotu/core/storage/reminder_store.dart';

/// 记录写入情况的偏好存储替身：保存分流断言依赖这里的痕迹。
class FakeConfigStore implements ConfigStore {
  FakeConfigStore({String? baseUrl, String? qaModel, String? planModel}) {
    if (baseUrl != null) {
      values[SharedPreferencesConfigStore.baseUrlKey] = baseUrl;
    }
    if (qaModel != null) {
      values[SharedPreferencesConfigStore.qaModelKey] = qaModel;
    }
    if (planModel != null) {
      values[SharedPreferencesConfigStore.planModelKey] = planModel;
    }
  }

  /// 已配置状态：默认测试都从这里起步，未配置场景显式传空存储。
  factory FakeConfigStore.configured({
    String baseUrl = 'https://api.miaotu.test/v1',
    String qaModel = 'miaotu-test-qa-model',
    String planModel = 'miaotu-test-plan-model',
  }) {
    return FakeConfigStore(
      baseUrl: baseUrl,
      qaModel: qaModel,
      planModel: planModel,
    );
  }

  final Map<String, String> values = <String, String>{};
  final List<String> writtenKeys = <String>[];

  @override
  Future<String?> readBaseUrl() async =>
      values[SharedPreferencesConfigStore.baseUrlKey];

  @override
  Future<String?> readQaModel() async =>
      values[SharedPreferencesConfigStore.qaModelKey];

  @override
  Future<String?> readPlanModel() async =>
      values[SharedPreferencesConfigStore.planModelKey];

  @override
  Future<void> writeBaseUrl(String baseUrl) async {
    values[SharedPreferencesConfigStore.baseUrlKey] = baseUrl;
    writtenKeys.add(SharedPreferencesConfigStore.baseUrlKey);
  }

  @override
  Future<void> writeQaModel(String model) async {
    values[SharedPreferencesConfigStore.qaModelKey] = model;
    writtenKeys.add(SharedPreferencesConfigStore.qaModelKey);
  }

  @override
  Future<void> writePlanModel(String model) async {
    values[SharedPreferencesConfigStore.planModelKey] = model;
    writtenKeys.add(SharedPreferencesConfigStore.planModelKey);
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

/// 「测试连接」替身：按脚本依次返回结果，并记录测了哪些模型。
class FakeAiConnectionTester implements AiConnectionTester {
  FakeAiConnectionTester({this.results = const <AiProbeResult>[]});

  /// 依次返回的结果；用完后重复最后一个。
  final List<AiProbeResult> results;
  final List<String> probedModels = <String>[];
  final List<ApiConfig> probedConfigs = <ApiConfig>[];

  @override
  Future<AiProbeResult> probe({
    required ApiConfig config,
    required String model,
  }) async {
    probedModels.add(model);
    probedConfigs.add(config);
    if (results.isEmpty) {
      return const AiProbeResult();
    }
    final int index = probedModels.length - 1 < results.length
        ? probedModels.length - 1
        : results.length - 1;
    return results[index];
  }
}

/// 按脚本依次返回答疑 / 计划 / 笔记 / 方向原始 JSON 的 AI 客户端：
/// 非法 JSON 与普通 Mock 一样走真实解析链路并抛 [AiParseException]。
class ScriptedAiClient implements AiClient {
  ScriptedAiClient({
    this.planResponses = const <String>[],
    List<String>? qaResponses,
    List<String>? noteResponses,
    List<String>? directionResponses,
    this.qaDelay = Duration.zero,
    this.noteDelay = Duration.zero,
    this.directionDelay = Duration.zero,
  }) : qaResponses = qaResponses ?? <String>[MockAiResponses.defaultQaJson],
       noteResponses =
           noteResponses ?? <String>[MockAiResponses.defaultNoteJson],
       directionResponses =
           directionResponses ??
           <String>[MockAiResponses.defaultDirectionJson];

  final List<String> planResponses;
  final List<String> qaResponses;
  final List<String> noteResponses;
  final List<String> directionResponses;

  /// 答疑请求的模拟耗时，用于观察「正在解答」占位。
  final Duration qaDelay;

  /// 笔记请求的模拟耗时，用于观察「正在整理笔记」占位。
  final Duration noteDelay;

  /// 方向请求的模拟耗时，用于观察「正在解答」占位。
  final Duration directionDelay;

  /// 最近一次答疑请求，用于断言图片入参与文字入参。
  QaRequestInput? lastQaInput;

  /// 最近一次笔记请求，用于断言图片入参与文字入参。
  NoteRequestInput? lastNoteInput;

  /// 最近一次方向请求，用于断言图片入参与文字入参。
  DirectionRequestInput? lastDirectionInput;

  int _planCalls = 0;
  int _qaCalls = 0;
  int _noteCalls = 0;
  int _directionCalls = 0;

  int get calls => _planCalls;

  int get qaCalls => _qaCalls;

  int get noteCalls => _noteCalls;

  int get directionCalls => _directionCalls;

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

  @override
  Future<NoteDraft> generateNote(NoteRequestInput input) async {
    lastNoteInput = input;
    final int index = _noteCalls < noteResponses.length
        ? _noteCalls
        : noteResponses.length - 1;
    _noteCalls += 1;
    if (noteDelay > Duration.zero) {
      await Future<void>.delayed(noteDelay);
    }
    return AiResponseParser.parseNote(noteResponses[index]);
  }

  @override
  Future<DirectionAnswer> answerDirection(DirectionRequestInput input) async {
    lastDirectionInput = input;
    final int index = _directionCalls < directionResponses.length
        ? _directionCalls
        : directionResponses.length - 1;
    _directionCalls += 1;
    if (directionDelay > Duration.zero) {
      await Future<void>.delayed(directionDelay);
    }
    return AiResponseParser.parseDirection(directionResponses[index]);
  }
}

/// 一条被排期的提醒，供测试断言「排了什么、文案是什么」。
@immutable
class ScheduledNotice {
  const ScheduledNotice({
    required this.triggerAt,
    required this.title,
    required this.body,
  });

  final DateTime triggerAt;
  final String title;
  final String body;
}

/// 提醒调度替身：只记录指令，不实际发通知（SPEC M5 5.1）。
class FakeReminderScheduler implements ReminderScheduler {
  final List<ScheduledNotice> scheduled = <ScheduledNotice>[];
  final List<String> commands = <String>[];
  final StreamController<void> _open = StreamController<void>.broadcast();

  /// 只取消下一条排期的次数。
  int get cancelCount =>
      commands.where((String command) => command == 'cancelSchedule').length;

  /// 清除已送达通知的次数：只有关闭开关 / 权限被拒才允许出现。
  int get clearCount =>
      commands.where((String command) => command == 'clearNotification').length;

  /// 当前唯一排期：先取消再排的语义下，最后一条就是唯一一条。
  ScheduledNotice? get current => scheduled.isEmpty ? null : scheduled.last;

  @override
  Stream<void> get onOpenRequested => _open.stream;

  @override
  Future<void> schedule({
    required DateTime triggerAt,
    required String title,
    required String body,
  }) async {
    commands.add('schedule');
    scheduled.add(
      ScheduledNotice(triggerAt: triggerAt, title: title, body: body),
    );
  }

  @override
  Future<void> cancelSchedule() async {
    commands.add('cancelSchedule');
  }

  @override
  Future<void> clearNotification() async {
    commands.add('clearNotification');
  }

  /// 模拟用户点击提醒通知。
  void requestOpen() => _open.add(null);
}

/// 通知权限替身：可指定申请前后的系统状态。
class FakeNotificationPermissionGateway
    implements NotificationPermissionGateway {
  FakeNotificationPermissionGateway({
    this.status = NotificationPermission.granted,
    this.afterRequest,
  });

  /// 当前系统状态；[request] 之后会更新成 [afterRequest]（未指定则不变）。
  NotificationPermission status;
  NotificationPermission? afterRequest;
  int requestCount = 0;
  int openSettingsCount = 0;

  @override
  Future<NotificationPermission> check() async => status;

  @override
  Future<NotificationPermission> request() async {
    requestCount += 1;
    final NotificationPermission? next = afterRequest;
    if (next != null) {
      status = next;
    }
    return status;
  }

  @override
  Future<void> openSettings() async {
    openSettingsCount += 1;
  }
}

/// 提醒配置替身：记录写入，供「重启恢复」用例复用同一份存储。
class FakeReminderSettingsStore implements ReminderSettingsStore {
  FakeReminderSettingsStore({this.enabled, this.minutes});

  bool? enabled;
  int? minutes;
  final List<String> writes = <String>[];

  @override
  Future<bool?> readEnabled() async => enabled;

  @override
  Future<int?> readMinutes() async => minutes;

  @override
  Future<void> writeEnabled(bool value) async {
    enabled = value;
    writes.add('enabled');
  }

  @override
  Future<void> writeMinutes(int value) async {
    minutes = value;
    writes.add('minutes');
  }
}

/// 重排幂等标记替身：按计划 id 记最近重排日期，供「同日不重复」用例复用。
class FakePlanAdjustStore implements PlanAdjustStore {
  final Map<int, String> dates = <int, String>{};
  final List<int> writes = <int>[];

  @override
  Future<String?> readLastReorderDate(int planId) async => dates[planId];

  @override
  Future<void> writeLastReorderDate(int planId, String date) async {
    dates[planId] = date;
    writes.add(planId);
  }
}

/// 时钟替身：固定「现在」，并可模拟系统改时间 / 切时区事件。
class FakeReminderClock implements ReminderClock {
  FakeReminderClock({required this.current});

  final StreamController<void> _changed = StreamController<void>.broadcast();
  DateTime current;

  @override
  DateTime now() => current;

  @override
  Stream<void> get onTimeChanged => _changed.stream;

  void setNow(DateTime value) {
    current = value;
  }

  /// 模拟系统时间或时区变化：提醒应按本地时间重排。
  void fireTimeChanged() => _changed.add(null);
}
