import 'package:flutter/foundation.dart';

/// 配置的读取接缝：网络层每次请求前调用，保证改完配置立即生效。
typedef AiConfigReader = Future<ApiConfig> Function();

/// AI provider 配置的唯一不可变对象：服务地址、两个模型名与 API Key 一起构成一份配置。
/// 前三项有默认值（SPEC M11 2.1），使用者通常只填 Key；Key 为空即演示模式（SPEC M11 2.3）。
@immutable
class ApiConfig {
  const ApiConfig({
    required this.baseUrl,
    required this.qaModel,
    required this.planModel,
    required this.apiKey,
  });

  const ApiConfig.empty()
    : baseUrl = '',
      qaModel = '',
      planModel = '',
      apiKey = '';

  /// 默认预填：智谱 GLM 实测可用组合（SPEC M11 2.2）。
  /// `glm-4.6v-flash` 与 `glm-4.7-flash` 免费档持续 429，不作为默认值。
  static const String defaultBaseUrl = 'https://open.bigmodel.cn/api/paas/v4';
  static const String defaultQaModel = 'glm-4.6v-flashx';
  static const String defaultPlanModel = 'glm-4.5-flash';

  final String baseUrl;
  final String qaModel;
  final String planModel;
  final String apiKey;

  /// Key 为空即演示模式：不发真实请求，改用内置演示样本（SPEC M11 2.3）。
  bool get isDemo => apiKey.trim().isEmpty;

  /// 零宽字符与所有空白：复制粘贴常见 BOM、ZWSP、不可见换行，一律在保存前清掉。
  static final RegExp _invisible = RegExp(r'[\s\u200B-\u200D\u2060\uFEFF]');

  /// 地址格式：只接受 https，且不允许空白（1.7.0+18）。
  static final RegExp _baseUrlPattern = RegExp(r'^https://[^\s]+$');

  /// 服务地址规范化：去掉首尾与**中间**空白、零宽字符。
  /// 保存、展示与请求共用这一份结果，避免「看到的」和「发出去的」不一致。
  static String normalizeEndpoint(String raw) {
    return raw.replaceAll(_invisible, '');
  }

  static bool isValidBaseUrl(String value) {
    return _baseUrlPattern.hasMatch(value);
  }

  /// 实际请求地址，只保留 host + path（不带协议、查询与片段），供配置页截图核对。
  String get requestEndpoint {
    final Uri? uri = Uri.tryParse(baseUrl.trim());
    if (uri == null || uri.host.isEmpty) {
      return '';
    }
    final String path = uri.path.endsWith('/')
        ? uri.path.substring(0, uri.path.length - 1)
        : uri.path;
    final String endpoint = path.endsWith('/chat/completions')
        ? path
        : '$path/chat/completions';
    return '${uri.host}$endpoint';
  }

  ApiConfig trimmed() => ApiConfig(
    baseUrl: baseUrl.trim(),
    qaModel: qaModel.trim(),
    planModel: planModel.trim(),
    apiKey: apiKey.trim(),
  );

  ApiConfig copyWith({
    String? baseUrl,
    String? qaModel,
    String? planModel,
    String? apiKey,
  }) {
    return ApiConfig(
      baseUrl: baseUrl ?? this.baseUrl,
      qaModel: qaModel ?? this.qaModel,
      planModel: planModel ?? this.planModel,
      apiKey: apiKey ?? this.apiKey,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is ApiConfig &&
        other.baseUrl == baseUrl &&
        other.qaModel == qaModel &&
        other.planModel == planModel &&
        other.apiKey == apiKey;
  }

  @override
  int get hashCode => Object.hash(baseUrl, qaModel, planModel, apiKey);

  @override
  String toString() {
    // API Key 永远不进入日志或调试输出。
    return 'ApiConfig(baseUrl: $baseUrl, qaModel: $qaModel, '
        'planModel: $planModel, apiKey: ***)';
  }
}
