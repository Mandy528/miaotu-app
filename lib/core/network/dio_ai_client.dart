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
      // 200 响应的业务错误没有 HTTP 状态码，展示时用业务码（如 1002）代替。
      return AiProbeResult(
        failure: error.kind,
        statusCode: error.statusCode ?? error.providerCode,
      );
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
    final String url = _endpoint(config.baseUrl);

    for (int attempt = 0; ; attempt++) {
      try {
        final Response<Object?> response = await dio.post<Object?>(
          url,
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
        _logFailure(
          failure,
          config: config,
          url: url,
          model: model,
          response: error.response,
        );
        final bool retryable =
            failure.kind == AiFailureKind.rateLimited ||
            failure.kind == AiFailureKind.serverError;
        if (!retry || !retryable || attempt >= retryDelays.length) {
          throw failure;
        }
        await Future<void>.delayed(retryDelays[attempt]);
      } on AiRequestException catch (failure) {
        // 2xx 但 body 是业务错误、或内容不合契约：同样留一条可定位的日志。
        _logFailure(failure, config: config, url: url, model: model);
        rethrow;
      }
    }
  }

  /// 失败诊断（P1-2 / 1.7.0+18）：最终请求地址、模型名、Key 后四位，
  /// 绝不打印完整 Key、请求头与请求体。
  static void _logFailure(
    AiRequestException failure, {
    required ApiConfig config,
    required String url,
    required String model,
    Response<Object?>? response,
  }) {
    final String message = _redact(failure.detail ?? '', config.apiKey);
    // 只有服务端错误与内容不合契约时才带响应体片段：
    // 用来判断 5xx 是智谱返回还是被代理 / 运营商替换成了 HTML。
    final bool withBody =
        failure.kind == AiFailureKind.serverError ||
        failure.kind == AiFailureKind.parseFailure;
    final String snippet = withBody
        ? _redact(_responseSnippet(response?.data), config.apiKey)
        : '';
    debugPrint(
      '[AI] 失败 url=$url model=$model keyTail=${_keyTail(config.apiKey)} '
      'kind=${failure.kind.name} status=${failure.statusCode ?? '-'} '
      'code=${failure.providerCode ?? '-'} message=$message'
      '${snippet.isEmpty ? '' : ' body=$snippet'}',
    );
  }

  /// 只暴露后四位：够核对是哪把 Key，又不构成泄露。
  static String _keyTail(String apiKey) {
    final String key = apiKey.trim();
    if (key.length <= 4) {
      return '****';
    }
    return '****${key.substring(key.length - 4)}';
  }

  /// 非 JSON 响应（如被代理或运营商替换的 HTML）也要能看出来，因此保留截断片段。
  static String _responseSnippet(Object? data) {
    if (data == null) {
      return '';
    }
    final String text = data is String
        ? data
        : (data is Map<Object?, Object?> || data is List<Object?>)
        ? jsonEncode(data)
        : data.toString();
    final String flat = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (flat.isEmpty) {
      return '';
    }
    return flat.length <= 200 ? flat : '${flat.substring(0, 200)}…';
  }

  static String _redact(String text, String apiKey) {
    final String key = apiKey.trim();
    if (text.isEmpty || key.length < 6) {
      return text;
    }
    return text.replaceAll(key, '***');
  }

  /// 服务地址允许带或不带结尾斜杠，接口固定拼接 `/chat/completions`；
  /// 使用者若直接填了完整端点，也不再重复拼接。
  static String _endpoint(String baseUrl) {
    final String trimmed = baseUrl.trim();
    final String withoutSlash = trimmed.endsWith('/')
        ? trimmed.substring(0, trimmed.length - 1)
        : trimmed;
    if (withoutSlash.endsWith('/chat/completions')) {
      return withoutSlash;
    }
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
      throw _mapProviderError(
        code: _asInt(error['code']) ?? _asInt(decoded['code']),
        status: _asInt(decoded['status']) ?? 0,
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
        return const AiRequestException(AiFailureKind.offline);
      case DioExceptionType.unknown:
        // 响应已到达（有状态码）时不按断网处理：网关返回 HTML 的 5xx 也在这里。
        final Response<Object?>? response = error.response;
        final int? status = response?.statusCode;
        if (status != null && status >= 400) {
          return _mapStatus(
            status,
            providerCode: _providerCode(response?.data),
            detail: _providerMessage(response?.data),
          );
        }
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
    if (status == 429) {
      return AiRequestException(
        AiFailureKind.rateLimited,
        statusCode: status,
        providerCode: providerCode,
        detail: detail,
      );
    }
    // 智谱也会用 400 等状态携带鉴权 / 模型业务码，业务码优先于状态码判断。
    final AiRequestException? byCode = _byProviderCode(
      providerCode,
      statusCode: status,
      detail: detail,
    );
    if (byCode != null) {
      return byCode;
    }
    if (status == 404) {
      return AiRequestException(
        AiFailureKind.modelNotFound,
        statusCode: status,
        providerCode: providerCode,
      );
    }
    return AiRequestException(
      AiFailureKind.serverError,
      statusCode: status,
      providerCode: providerCode,
      detail: detail,
    );
  }

  /// 智谱业务码（P1-2 实测：`{"error":{"code":"401","message":"令牌已过期或验证不正确"}}`）：
  /// 1000–1004 鉴权类、1211 模型不存在、1302–1305 限流。
  static AiRequestException? _byProviderCode(
    int? code, {
    required int? statusCode,
    String? detail,
  }) {
    if (code == null) {
      return null;
    }
    if (code == 1211) {
      return AiRequestException(
        AiFailureKind.modelNotFound,
        statusCode: statusCode,
        providerCode: code,
        detail: detail,
      );
    }
    if (code == 1302 || code == 1303 || code == 1304 || code == 1305) {
      return AiRequestException(
        AiFailureKind.rateLimited,
        statusCode: statusCode,
        providerCode: code,
        detail: detail,
      );
    }
    // 智谱实测：鉴权失败返回 `{"error":{"code":"401","message":"令牌已过期或验证不正确"}}`，
    // 200 响应里也会带 1000–1004。
    if (code == 401 ||
        code == 403 ||
        (code >= 1000 && code <= 1004)) {
      return AiRequestException(
        AiFailureKind.invalidKey,
        statusCode: statusCode,
        providerCode: code,
        detail: detail,
      );
    }
    return null;
  }

  /// 2xx 响应里带 `error` 的业务错误：按业务码归类，
  /// 不再统一伪装成 500「服务不可达」（P1-2 根因）。
  static AiRequestException _mapProviderError({
    int? code,
    required int status,
    String? detail,
  }) {
    final int? statusCode = status == 0 ? null : status;
    final AiRequestException? byCode = _byProviderCode(
      code,
      statusCode: statusCode,
      detail: detail,
    );
    if (byCode != null) {
      return byCode;
    }
    return AiRequestException(
      AiFailureKind.serverError,
      statusCode: statusCode,
      providerCode: code,
      detail: detail,
    );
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
