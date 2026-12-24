import 'package:flutter/foundation.dart';

import '../../../core/network/ai_failure.dart';
import '../../../core/network/ai_models.dart';
import '../../wrong_book/domain/wrong_question.dart';

/// 会话中的一条消息（SPEC M3 2.1）：使用者消息、解答中、回答、失败。
sealed class QaMessage {
  const QaMessage();
}

/// 使用者消息：文字提问，或图片缩略图（正文可为空）。
final class QaUserMessage extends QaMessage {
  const QaUserMessage({
    required this.text,
    required this.source,
    this.imageBytes,
    this.imageKey,
  });

  final String text;
  final WrongQuestionSource source;

  /// 仅用于会话内展示缩略图，不写库、不落盘。
  final Uint8List? imageBytes;
  final String? imageKey;
}

/// 解答中占位回答。
final class QaPendingMessage extends QaMessage {
  const QaPendingMessage();
}

/// 完整回答：答案 + 知识点 + 相似例题 + 容易踩的坑。
final class QaAnswerMessage extends QaMessage {
  const QaAnswerMessage({
    required this.answer,
    required this.questionText,
    required this.source,
  });

  final QaAnswer answer;

  /// 落库题干：一律取 AI 契约的 questionText（文字与图片同一口径），
  /// 该字段缺失时整条回答按失败处理，不用使用者输入兜底（SPEC M3 2.6）。
  final String questionText;
  final WrongQuestionSource source;

  /// 录入错题库时的落库内容：列表字段以「 · 」连接，与回答卡展示一致。
  WrongQuestionDraft toDraft() {
    return WrongQuestionDraft(
      questionText: questionText,
      answer: answer.answer,
      knowledgePoints: answer.knowledgePoints.join(_separator),
      similarExamples: answer.similarExamples.join(_separator),
      pitfalls: answer.pitfalls.join(_separator),
      shouldSave: answer.shouldSave,
      source: source,
    );
  }

  static const String _separator = ' · ';
}

/// 方向回答：固定四段结构化内容，卡底可转成计划（SPEC M9 2.2）。
final class DirectionAnswerMessage extends QaMessage {
  const DirectionAnswerMessage({
    required this.answer,
    required this.questionText,
  });

  final DirectionAnswer answer;

  /// 本次方向提问原文：转计划时作为计划的「考试内容」预填。
  final String questionText;

  /// 预填「考试内容」：使用者问的方向原话；只发了图片时退回用结论。
  String get planExamContent {
    final String trimmed = questionText.trim();
    return trimmed.isEmpty ? answer.conclusion : trimmed;
  }

  /// 预填「补充说明」：一句话结论 + 准备路径（有序要点）。
  String get planNote {
    final StringBuffer buffer = StringBuffer(answer.conclusion);
    buffer.write('\n\n准备路径：');
    for (int i = 0; i < answer.path.length; i++) {
      buffer.write('\n${i + 1}. ${answer.path[i]}');
    }
    return buffer.toString();
  }
}

/// 已入队的提问：断网时写入待提交队列，联网后自动重试并原位替换（SPEC M4 2.2）。
final class QaQueuedMessage extends QaMessage {
  const QaQueuedMessage({required this.queueId});

  final int queueId;
}

/// 失败回答：携带原请求，重试时复用，不重复追加使用者消息。
final class QaErrorMessage extends QaMessage {
  const QaErrorMessage({
    required this.reason,
    required this.request,
    this.queueId,
    this.kind,
    this.history = const <AiChatMessage>[],
  });

  final String reason;
  final QaRequest request;

  /// 来自队列的记录：重试交给队列手动重试，不直接重发请求。
  final int? queueId;

  /// 归一后的失败类型：决定错误卡是否给「去配置」「去换模型」（SPEC M11 2.6）。
  final AiFailureKind? kind;

  /// 本轮请求的上下文快照：重试时原样带上，保证追问接得上。
  final List<AiChatMessage> history;
}

/// 一次提问的原始内容，失败后按原样重发。
@immutable
class QaRequest {
  const QaRequest({required this.text, required this.source, this.imageBytes});

  final String text;
  final WrongQuestionSource source;
  final Uint8List? imageBytes;
}
