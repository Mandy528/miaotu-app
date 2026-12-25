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

  /// 实际请求地址：由 base_url 拼出完整的 `{base_url}/chat/completions`。
  /// 展示（P-16 只读行）与真实请求共用这一个方法，保证看到的就是发出去的（SPEC AC-22）。
  static String requestUrlFor(String raw) {
    final String input = raw.trim();
    if (input.isEmpty) {
      return '';
    }
    // 去除重复斜杠，但保留 https:// 的协议分隔符。
    final int schemeEnd = input.indexOf('://');
    final String scheme = schemeEnd < 0 ? '' : input.substring(0, schemeEnd + 3);
    final String rest = schemeEnd < 0 ? input : input.substring(schemeEnd + 3);
    String path = rest.replaceAll(RegExp('/+'), '/');
    while (path.endsWith('/')) {
      path = path.substring(0, path.length - 1);
    }
    if (path.endsWith('/chat/completions')) {
      return '$scheme$path';
    }
    return '$scheme$path/chat/completions';
  }

  /// 当前配置的实际请求地址。
  String get requestUrl => requestUrlFor(baseUrl);

  /// 三格是否都是默认值：只看服务地址与两个模型，与 API Key 无关（SPEC AC-23）。
  bool get isAllDefaults =>
      baseUrl.trim() == defaultBaseUrl &&
      qaModel.trim() == defaultQaModel &&
      planModel.trim() == defaultPlanModel;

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
