import '../network/ai_failure.dart';

/// 一次提交的归属：答疑与计划共用同一套失败语义（SPEC M4 4）。
enum SubmissionTarget { qa, plan }

/// 发请求前的两种拦截：无网络、调用失败（SPEC M4 2.1、M11 2.6）。
/// 「未配置」不再是一种拦截：Key 为空走演示模式，不拦截使用者提问（SPEC M11 2.3）。
enum SubmissionFailureKind { offline, callFailed }

/// 失败与排队状态的唯一文案表：页面只展示这里的文字。
abstract final class SubmissionCopy {
  static const String queuedTitle = '已排队，联网后自动重试';
  static const String queuedHint = '不用重发，恢复网络后自动提交';
  static const String queueExhausted = '多次自动重试未成功，可手动重试';
  static const String planReady = '计划已生成，去查看';

  static const String qaCallFailed = '解答失败，请重试';
  static const String planCallFailed = '计划生成失败，请重试';

  /// 七类失败的用户文案（SPEC M11 2.6）：每条都说清「谁的错、下一步做什么」。
  static const String invalidKey = 'API Key 无效或已过期';
  static const String modelNotFound = '模型名不存在';
  static const String rateLimited = '当前模型拥挤，稍后再试';
  static const String unreachable = '服务不可达，可稍后重试';
  static const String qaParseFailed = '回答格式不对，请重试';
  static const String planParseFailed = '计划格式不对，请重试';

  static String failureMessage(
    SubmissionFailureKind kind,
    SubmissionTarget target,
  ) {
    return switch (kind) {
      SubmissionFailureKind.offline => queuedTitle,
      SubmissionFailureKind.callFailed =>
        target == SubmissionTarget.qa ? qaCallFailed : planCallFailed,
    };
  }

  static String aiFailureMessage(AiFailureKind kind, SubmissionTarget target) {
    return switch (kind) {
      AiFailureKind.invalidKey => invalidKey,
      AiFailureKind.modelNotFound => modelNotFound,
      AiFailureKind.rateLimited => rateLimited,
      AiFailureKind.serverError ||
      AiFailureKind.timeout ||
      AiFailureKind.offline => unreachable,
      AiFailureKind.parseFailure => target == SubmissionTarget.qa
          ? qaParseFailed
          : planParseFailed,
    };
  }
}

/// 错误卡上的可点动作：Key / 模型名问题先去配置，限流先去换模型。
enum AiFailureAction { configure, changeModel }

abstract final class AiFailureActions {
  /// 需要「去配置」的确定性失败：改 Key 或改模型名才能继续（后两类还能顺手重试）。
  static bool needsConfigure(AiFailureKind kind) {
    return kind == AiFailureKind.invalidKey ||
        kind == AiFailureKind.modelNotFound;
  }

  /// 限流时给出换模型入口，与「重试」并列（SPEC M11 2.6）。
  static bool needsChangeModel(AiFailureKind kind) {
    return kind == AiFailureKind.rateLimited;
  }

  static String label(AiFailureAction action) {
    return switch (action) {
      AiFailureAction.configure => '去配置',
      AiFailureAction.changeModel => '去换模型',
    };
  }
}

/// 唯一判定处：先看是否演示模式，再看网络，最后才是调用结果（SPEC M4 4、M11 2.3）。
abstract final class SubmissionJudge {
  /// 发请求前的判定：返回 null 表示可以真正发出请求。
  static SubmissionFailureKind? precheck({
    required bool demoMode,
    required bool online,
  }) {
    // 演示模式不联网也不入队：Mock 的返回不需要网络（SPEC M11 2.3）。
    if (demoMode) {
      return null;
    }
    if (!online) {
      return SubmissionFailureKind.offline;
    }
    return null;
  }
}
