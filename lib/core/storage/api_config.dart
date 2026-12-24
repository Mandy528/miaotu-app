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
