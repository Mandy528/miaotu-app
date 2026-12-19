import 'package:flutter/foundation.dart';

import '../../wrong_book/domain/wrong_question.dart';

/// 待提交队列的记录类型：答疑与计划共用一张表（SPEC M4 4）。
enum PendingSubmissionType {
  qa('qa'),
  plan('plan');

  const PendingSubmissionType(this.dbValue);

  final String dbValue;

  static PendingSubmissionType fromDb(String value) {
    return values.firstWhere(
      (PendingSubmissionType type) => type.dbValue == value,
      orElse: () => qa,
    );
  }
}

/// 队列状态：pending 会自动重试；manual 表示自动重试已达上限，等用户手动重试。
enum PendingSubmissionStatus {
  pending('pending'),
  manual('manual');

  const PendingSubmissionStatus(this.dbValue);

  final String dbValue;

  static PendingSubmissionStatus fromDb(String value) {
    return values.firstWhere(
      (PendingSubmissionStatus status) => status.dbValue == value,
      orElse: () => pending,
    );
  }
}

/// 一条待提交记录：只存请求所需内容，不存 AI 回答（SPEC M4 2.2）。
@immutable
class PendingSubmission {
  const PendingSubmission({
    required this.id,
    required this.type,
    required this.payload,
    required this.imagePath,
    required this.status,
    required this.retryCount,
    required this.createdAt,
  });

  /// 自动尝试上限：首次 1 次 + 自动重试 2 次（合计 3 次）。
  /// 第 3 次仍失败后不再自动发起，只保留记录等待手动重试（SPEC M4 4）。
  static const int maxAttempts = 3;

  final int id;
  final PendingSubmissionType type;
  final Map<String, Object?> payload;
  final String? imagePath;
  final PendingSubmissionStatus status;
  final int retryCount;
  final int createdAt;

  /// 还能自动发起：仍为 pending 且总尝试次数未到上限。
  bool get canAutoRetry =>
      status == PendingSubmissionStatus.pending && retryCount < maxAttempts;

  PendingSubmission copyWith({
    PendingSubmissionStatus? status,
    int? retryCount,
    String? imagePath,
    bool clearImagePath = false,
  }) {
    return PendingSubmission(
      id: id,
      type: type,
      payload: payload,
      imagePath: clearImagePath ? null : (imagePath ?? this.imagePath),
      status: status ?? this.status,
      retryCount: retryCount ?? this.retryCount,
      createdAt: createdAt,
    );
  }
}

/// 答疑入队载荷：文字与来源；图片单独存临时路径，不进 payload。
@immutable
class PendingQaPayload {
  const PendingQaPayload({required this.text, required this.source});

  final String text;
  final WrongQuestionSource source;

  Map<String, Object?> toJson() {
    return <String, Object?>{'text': text, 'source': source.dbValue};
  }

  static PendingQaPayload fromJson(Map<String, Object?> json) {
    return PendingQaPayload(
      text: json['text'] as String? ?? '',
      source: WrongQuestionSource.fromDb(json['source'] as String? ?? 'text'),
    );
  }
}

/// 计划入队载荷：考试内容与截止日期。
@immutable
class PendingPlanPayload {
  const PendingPlanPayload({required this.examContent, required this.ddl});

  final String examContent;
  final String ddl;

  Map<String, Object?> toJson() {
    return <String, Object?>{'examContent': examContent, 'ddl': ddl};
  }

  static PendingPlanPayload fromJson(Map<String, Object?> json) {
    return PendingPlanPayload(
      examContent: json['examContent'] as String? ?? '',
      ddl: json['ddl'] as String? ?? '',
    );
  }
}
