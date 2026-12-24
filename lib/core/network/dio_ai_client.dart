import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../storage/api_config.dart';
import 'ai_client.dart';
import 'ai_failure.dart';
import 'ai_models.dart';
import 'ai_prompts.dart';
import 'ai_response_parser.dart';

/// 真实 AI 客户端：OpenAI 兼容协议 `POST {base_url}/chat/completions`。
///
/// 四条实测约束（SPEC M11 2.2，不可按「更合理」的方式改）：
/// 1. 请求体固定带 `"thinking": {"type": "disabled"}`，否则 content 为空；
/// 2. 计划与方向固定带 `"response_format": {"type": "json_object"}`；
/// 3. 解析前统一剥 ```json 围栏（由 [AiResponseParser] 完成）；
/// 4. 默认模型与提示词禁用 LaTeX。
class DioAiClient implements AiClient, AiConnectionTester {
  DioAiClient({
    required this.configReader,
    required this.dio,
    this.requestTimeout = const Duration(seconds: 90),
    this.probeTimeout = const Duration(seconds: 15),
    this.retryDelays = const <Duration>[
      Duration(seconds: 1),
      Duration(seconds: 3),
      Duration(seconds: 8),
    ],
  });

  /// 每次请求前读取当前配置，不缓存（SPEC M11 4）。
  final AiConfigReader configReader;
  final Dio dio;

  /// 正式请求超时：实测计划生成最慢 62 s，留余量后定 90 s（SPEC M11 2.5）。
  final Duration requestTimeout;

  /// 测试连接超时。
  final Duration probeTimeout;

  /// 429 / 5xx 的退避间隔：最多重试 3 次（SPEC M11 2.5）。
  final List<Duration> retryDelays;

  static const int _qaMaxTokens = 2048;
  static const int _planMaxTokens = 4096;
  static const int _noteMaxTokens = 2048;

  @override
  Future<QaAnswer> answerQuestion(QaRequestInput input) async {
    if (input.isEmpty) {
      throw const AiParseException('提问内容为空');
    }
    final ApiConfig config = await configReader();
    final String raw = await _complete(
      config: config,
      model: config.qaModel,
      messages: <Map<String, Object?>>[
        _system(AiPrompts.qaSystem),
        ...input.history.map((AiChatMessage message) => message.toJson()),
        _user(
          text: input.text,
          imageBytes: input.imageBytes,
          imageInstruction: AiPrompts.imageQuestion,
        ),
      ],
      maxTokens: _qaMaxTokens,
    );
    return _parse(() => AiResponseParser.parseQa(raw));
  }

  @override
  Future<PlanDraft> generatePlan({
    required String examContent,
    required String ddl,
  }) async {
    final ApiConfig config = await configReader();
    final String raw = await _complete(
      config: config,
      model: config.planModel,
      jsonMode: true,
      messages: <Map<String, Object?>>[
        _system(AiPrompts.planSystem),
        _user(
          text: AiPrompts.planUser(
            examContent: examContent,
            ddl: ddl,
            today: DateTime.now().toIso8601String().substring(0, 10),
          ),
        ),
      ],
      maxTokens: _planMaxTokens,
    );
    return _parse(() => AiResponseParser.parsePlan(raw));
  }

  @override
  Future<DirectionAnswer> answerDirection(DirectionRequestInput input) async {
    if (input.isEmpty) {
      throw const AiParseException('方向提问内容为空');
    }
    final ApiConfig config = await configReader();
    final String raw = await _complete(
      config: config,
      model: config.planModel,
      jsonMode: true,
      messages: <Map<String, Object?>>[
        _system(AiPrompts.directionSystem),
        ...input.history.map((AiChatMessage message) => message.toJson()),
        _user(
          text: input.text.trim().isEmpty
              ? ''
              : AiPrompts.directionUser(question: input.text.trim()),
          imageBytes: input.imageBytes,
          imageInstruction: AiPrompts.directionImage,
        ),
      ],
      maxTokens: _planMaxTokens,
    );
    return _parse(() => AiResponseParser.parseDirection(raw));
  }

  @override
  Future<NoteDraft> generateNote(NoteRequestInput input) async {
    if (input.isEmpty) {
      throw const AiParseException('资料内容为空');
    }
    final ApiConfig config = await configReader();
    final String raw = await _complete(
      config: config,
      model: config.planModel,
      messages: <Map<String, Object?>>[
        _system(AiPrompts.noteSystem),
        _user(
          text: input.text.trim().isEmpty
              ? ''
              : AiPrompts.noteUser(text: input.text.trim()),
          imageBytes: input.imageBytes,
          imageInstruction: AiPrompts.noteImage,
        ),
      ],
      maxTokens: _noteMaxTokens,
    );
    return _parse(() => AiResponseParser.parseNote(raw));
  }

  /// 测试连接：用给定配置与模型发一次最小请求，不重试（SPEC M11 2.7）。
  @override
  Future<AiProbeResult> probe({
    required ApiConfig config,
    required String model,
  }) async {
    try {
      await _complete(
        config: config,
        model: model,
        messages: <Map<String, Object?>>[
          _system(AiPrompts.qaSystem),
          _user(text: AiPrompts.ping),
        ],
        maxTokens: 8,
        timeout: probeTimeout,
        retry: false,
      );
      return const AiProbeResult();
    } on AiRequestException catch (error) {
      return AiProbeResult(failure: error.kind, statusCode: error.statusCode);
    }
  }

  /// 三类请求共用的构造器：差异只在模型名、messages 与是否带 response_format。
  Future<String> _complete({
    required ApiConfig config,
    required String model,
    required List<Map<String, Object?>> messages,
    required int maxTokens,
    bool jsonMode = false,
    Duration? timeout,
    bool retry = true,
  }) async {
    final Map<String, Object?> body = <String, Object?>{
      'model': model,
      'messages': messages,
      'max_tokens': maxTokens,
      'temperature': 0.3,
      // 实测约束 1：不关闭思考时 content 会返回空字符串。
      'thinking': <String, Object?>{'type': 'disabled'},
      // 实测约束 2：计划与方向要求返回 JSON 对象。
      if (jsonMode) 'response_format': <String, Object?>{'type': 'json_object'},
    };
    final Duration effective = timeout ?? requestTimeout;

    for (int attempt = 0; ; attempt++) {
      try {
        final Response<Object?> response = await dio.post<Object?>(
          _endpoint(config.baseUrl),
          data: body,
          options: Options(
            headers: <String, Object?>{
              'Authorization': 'Bearer ${config.apiKey}',
              'Content-Type': 'application/json',
            },
            sendTimeout: effective,
            receiveTimeout: effective,
            validateStatus: (int? status) =>
                status != null && status >= 200 && status < 300,
          ),
        );
        return _extractContent(response.data);
      } on DioException catch (error) {
        final AiRequestException failure = _mapError(error);
        final bool retryable =
            failure.kind == AiFailureKind.rateLimited ||
            failure.kind == AiFailureKind.serverError;
        if (!retry || !retryable || attempt >= retryDelays.length) {
          throw failure;
        }
        await Future<void>.delayed(retryDelays[attempt]);
      }
    }
  }

  /// 服务地址允许带或不带结尾斜杠，接口固定拼接 `/chat/completions`。
  static String _endpoint(String baseUrl) {
    final String trimmed = baseUrl.trim();
    final String withoutSlash = trimmed.endsWith('/')
        ? trimmed.substring(0, trimmed.length - 1)
        : trimmed;
    return '$withoutSlash/chat/completions';
  }

  static Map<String, Object?> _system(String content) =>
      <String, Object?>{'role': 'system', 'content': content};

  /// 文字提问为单条文本；拍照 / 相册为多模态（text + base64 data URL）。
  static Map<String, Object?> _user({
    required String text,
    Uint8List? imageBytes,
    String imageInstruction = '',
  }) {
    final String trimmed = text.trim();
    if (imageBytes == null) {
      return <String, Object?>{'role': 'user', 'content': trimmed};
    }
    return <String, Object?>{
      'role': 'user',
      'content': <Map<String, Object?>>[
        <String, Object?>{
          'type': 'text',
          'text': trimmed.isEmpty ? imageInstruction : trimmed,
        },
        <String, Object?>{
          'type': 'image_url',
          'image_url': <String, Object?>{
            'url':
                'data:${_mime(imageBytes)};base64,${base64Encode(imageBytes)}',
          },
        },
      ],
    };
  }

  /// 按文件头判断图片类型：相册原图可能是 PNG，压缩后多为 JPEG。
  static String _mime(Uint8List bytes) {
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return 'image/png';
    }
    return 'image/jpeg';
  }

  static String _extractContent(Object? data) {
    final Object? decoded;
    try {
      decoded = data is String ? jsonDecode(data) : data;
    } on FormatException {
      throw const AiRequestException(
        AiFailureKind.parseFailure,
        detail: '响应不是合法 JSON',
      );
    }
    if (decoded is! Map<String, Object?>) {
      throw const AiRequestException(
        AiFailureKind.parseFailure,
        detail: '响应不是 JSON 对象',
      );
    }
    final Object? error = decoded['error'];
    if (error is Map<String, Object?>) {
      throw _mapProviderCode(
        _asInt(error['code']) ?? _asInt(decoded['code']),
        statusCode: _asInt(decoded['status']) ?? 0,
        detail: error['message'] is String ? error['message'] as String : null,
      );
    }
    final Object? choices = decoded['choices'];
    if (choices is! List<Object?> || choices.isEmpty) {
      throw const AiRequestException(
        AiFailureKind.parseFailure,
        detail: '响应缺少 choices',
      );
    }
    final Object? first = choices.first;
    final Object? message = first is Map<String, Object?>
        ? first['message']
        : null;
    final Object? content = message is Map<String, Object?>
        ? message['content']
        : null;
    if (content is! String || content.trim().isEmpty) {
      // content 为空说明 max_tokens 被思考内容占满或模型未按契约返回。
      throw const AiRequestException(
        AiFailureKind.parseFailure,
        detail: 'content 为空',
      );
    }
    return content;
  }

  static AiRequestException _mapError(DioException error) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return const AiRequestException(AiFailureKind.timeout);
      case DioExceptionType.connectionError:
        return const AiRequestException(AiFailureKind.offline);
      case DioExceptionType.badResponse:
        final Response<Object?>? response = error.response;
        final int status = response?.statusCode ?? 0;
        final Object? data = response?.data;
        return _mapStatus(
          status,
          providerCode: _providerCode(data),
          detail: _providerMessage(data),
        );
      case DioExceptionType.badCertificate:
      case DioExceptionType.cancel:
      case DioExceptionType.unknown:
        return const AiRequestException(AiFailureKind.offline);
    }
  }

  static AiRequestException _mapStatus(
    int status, {
    int? providerCode,
    String? detail,
  }) {
    if (status == 401 || status == 403) {
      return AiRequestException(
        AiFailureKind.invalidKey,
        statusCode: status,
        providerCode: providerCode,
      );
    }
    if (status == 404 || providerCode == 1211) {
      return AiRequestException(
        AiFailureKind.modelNotFound,
        statusCode: status,
        providerCode: providerCode,
      );
    }
    if (status == 429) {
      return AiRequestException(
        AiFailureKind.rateLimited,
        statusCode: status,
        providerCode: providerCode,
        detail: detail,
      );
    }
    return AiRequestException(
      AiFailureKind.serverError,
      statusCode: status,
      providerCode: providerCode,
      detail: detail,
    );
  }

  /// provider 在自己的业务码里表达「模型不存在」时也归一到同一类。
  static AiRequestException _mapProviderCode(
    int? code, {
    required int statusCode,
    String? detail,
  }) {
    final int status = statusCode == 0 ? 500 : statusCode;
    return _mapStatus(status, providerCode: code, detail: detail);
  }

  static Object? _decode(Object? data) {
    if (data is String) {
      try {
        return jsonDecode(data);
      } on FormatException {
        return null;
      }
    }
    return data;
  }

  static int? _providerCode(Object? data) {
    final Object? decoded = _decode(data);
    if (decoded is! Map<String, Object?>) {
      return null;
    }
    final Object? error = decoded['error'];
    if (error is Map<String, Object?>) {
      return _asInt(error['code']);
    }
    return _asInt(decoded['code']);
  }

  static String? _providerMessage(Object? data) {
    final Object? decoded = _decode(data);
    if (decoded is! Map<String, Object?>) {
      return null;
    }
    final Object? error = decoded['error'];
    if (error is Map<String, Object?>) {
      final Object? message = error['message'];
      return message is String ? message : null;
    }
    final Object? message = decoded['message'];
    return message is String ? message : null;
  }

  static int? _asInt(Object? value) {
    if (value is int) {
      return value;
    }
    if (value is String) {
      return int.tryParse(value);
    }
    return null;
  }

  /// 解析失败不兜底、不造默认值（SPEC M11 2.6）。
  static T _parse<T>(T Function() parser) {
    try {
      return parser();
    } on AiParseException catch (error) {
      throw AiRequestException(
        AiFailureKind.parseFailure,
        detail: error.message,
      );
    }
  }
}
