/// 一次提交的归属：答疑与计划共用同一套失败语义（SPEC M4 4）。
enum SubmissionTarget { qa, plan }

/// 三种失败（SPEC M4 2.1）：未配置、无网络、调用失败。
enum SubmissionFailureKind { notConfigured, offline, callFailed }

/// 失败与排队状态的唯一文案表：页面只展示这里的文字。
abstract final class SubmissionCopy {
  static const String notConfigured = '请先完成 AI 配置';
  static const String queuedTitle = '已排队，联网后自动重试';
  static const String queuedHint = '不用重发，恢复网络后自动提交';
  static const String queueExhausted = '多次自动重试未成功，可手动重试';
  static const String planReady = '计划已生成，去查看';

  static const String qaCallFailed = '解答失败，请重试';
  static const String planCallFailed = '计划生成失败，请重试';

  static String failureMessage(
    SubmissionFailureKind kind,
    SubmissionTarget target,
  ) {
    return switch (kind) {
      SubmissionFailureKind.notConfigured => notConfigured,
      SubmissionFailureKind.offline => queuedTitle,
      SubmissionFailureKind.callFailed =>
        target == SubmissionTarget.qa ? qaCallFailed : planCallFailed,
    };
  }
}

/// 唯一判定处：先看配置，再看网络，最后才是调用结果（SPEC M4 4）。
abstract final class SubmissionJudge {
  /// 发请求前的判定：返回 null 表示可以真正发出请求。
  static SubmissionFailureKind? precheck({
    required bool configured,
    required bool online,
  }) {
    if (!configured) {
      return SubmissionFailureKind.notConfigured;
    }
    if (!online) {
      return SubmissionFailureKind.offline;
    }
    return null;
  }
}
