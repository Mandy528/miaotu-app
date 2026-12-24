import 'dart:convert';

import '../../../core/network/ai_models.dart';
import 'qa_message.dart';

/// 多轮上下文（SPEC M11 2.4）：答疑与方向请求带当前会话最近 6 条消息（3 轮问答）。
/// 会话只在内存里，重启即清空，因此上下文也随之清空。
abstract final class QaHistory {
  /// 最多携带的消息条数。
  static const int maxMessages = 6;

  static List<AiChatMessage> build(List<QaMessage> messages) {
    final List<AiChatMessage> collected = <AiChatMessage>[];
    for (final QaMessage message in messages) {
      switch (message) {
        case QaUserMessage(:final String text):
          // 纯图片提问不带正文：题干在紧接着的回答里（questionText），不重复占位。
          if (text.trim().isNotEmpty) {
            collected.add(
              AiChatMessage(role: 'user', content: text.trim()),
            );
          }
        case QaAnswerMessage(:final QaAnswer answer):
          // 回答按契约形状回填：既复述了上一题的题干，也让模型沿用同一份字段。
          collected.add(
            AiChatMessage(
              role: 'assistant',
              content: jsonEncode(<String, Object?>{
                'questionText': answer.questionText,
                'answer': answer.answer,
                'knowledgePoints': answer.knowledgePoints,
                'similarExamples': answer.similarExamples,
                'pitfalls': answer.pitfalls,
                'shouldSave': answer.shouldSave,
              }),
            ),
          );
        case DirectionAnswerMessage(:final DirectionAnswer answer):
          collected.add(
            AiChatMessage(
              role: 'assistant',
              content: jsonEncode(<String, Object?>{
                'conclusion': answer.conclusion,
                'path': answer.path,
                'milestones': answer.milestones,
                'pitfalls': answer.pitfalls,
              }),
            ),
          );
        case QaPendingMessage():
        case QaQueuedMessage():
        case QaErrorMessage():
          // 排队、失败与占位消息不进入上下文。
          break;
      }
    }
    if (collected.length <= maxMessages) {
      return collected;
    }
    return collected.sublist(collected.length - maxMessages);
  }
}
