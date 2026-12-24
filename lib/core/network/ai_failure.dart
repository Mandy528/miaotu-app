import 'package:flutter/foundation.dart';

import '../storage/api_config.dart';

/// 七类失败（SPEC M11 2.6）：网络层先归一，业务层只按类处理，不再判断状态码。
enum AiFailureKind {
  /// 401 / 403：Key 无效或已过期。
  invalidKey,

  /// 404 或 provider code=1211：模型名不存在。
  modelNotFound,

  /// 429：池拥塞（1305）或账户限速（1302）。
  rateLimited,

  /// 5xx：服务端错误。
  serverError,

  /// 超过请求超时（90 s）。
  timeout,

  /// 无网络：沿用 M4 离线队列。
  offline,

  /// JSON 非法、缺必填字段、日期格式非法：不兜底。
  parseFailure,
}

/// 归一后的唯一异常类型：携带状态码与 provider code 仅供排查，业务层只看 [kind]。
/// 异常信息不含请求 Header，API Key 不会进入日志（SPEC M11 4）。
@immutable
class AiRequestException implements Exception {
  const AiRequestException(
    this.kind, {
    this.statusCode,
    this.providerCode,
    this.detail,
  });

  final AiFailureKind kind;
  final int? statusCode;
  final int? providerCode;

  /// 解析层给出的字段级说明；不含请求内容与 Key。
  final String? detail;

  @override
  String toString() {
    return 'AiRequestException(kind: $kind, statusCode: $statusCode, '
        'providerCode: $providerCode, detail: $detail)';
  }
}

/// 连接测试结果：成功时 [failure] 为 null（SPEC M11 2.7）。
@immutable
class AiProbeResult {
  const AiProbeResult({this.failure, this.statusCode});

  final AiFailureKind? failure;
  final int? statusCode;

  bool get ok => failure == null;
}

/// 「测试连接」接缝：用当前表单里的配置各发一次最小请求。
abstract interface class AiConnectionTester {
  Future<AiProbeResult> probe({
    required ApiConfig config,
    required String model,
  });
}
