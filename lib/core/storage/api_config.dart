import 'package:flutter/foundation.dart';

/// AI provider 配置的唯一不可变对象：三项一起构成一份配置。
@immutable
class ApiConfig {
  const ApiConfig({
    required this.baseUrl,
    required this.model,
    required this.apiKey,
  });

  const ApiConfig.empty() : baseUrl = '', model = '', apiKey = '';

  final String baseUrl;
  final String model;
  final String apiKey;

  ApiConfig trimmed() => ApiConfig(
    baseUrl: baseUrl.trim(),
    model: model.trim(),
    apiKey: apiKey.trim(),
  );

  ApiConfig copyWith({String? baseUrl, String? model, String? apiKey}) {
    return ApiConfig(
      baseUrl: baseUrl ?? this.baseUrl,
      model: model ?? this.model,
      apiKey: apiKey ?? this.apiKey,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is ApiConfig &&
        other.baseUrl == baseUrl &&
        other.model == model &&
        other.apiKey == apiKey;
  }

  @override
  int get hashCode => Object.hash(baseUrl, model, apiKey);

  @override
  String toString() {
    // API Key 永远不进入日志或调试输出。
    return 'ApiConfig(baseUrl: $baseUrl, model: $model, apiKey: ***)';
  }
}
