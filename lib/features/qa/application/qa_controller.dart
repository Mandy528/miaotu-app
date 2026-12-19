import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/network/ai_client.dart';
import '../../../core/network/ai_models.dart';
import '../../wrong_book/domain/wrong_question.dart';
import '../domain/qa_message.dart';

/// 单会话状态：消息只在内存，重建应用即清空（SPEC M3 2.1）。
@immutable
class QaState {
  const QaState({
    this.messages = const <QaMessage>[],
    this.answering = false,
  });

  final List<QaMessage> messages;

  /// 解答进行中：输入栏发送按钮置灰，禁止重复提交。
  final bool answering;

  bool get isEmpty => messages.isEmpty;

  QaState copyWith({List<QaMessage>? messages, bool? answering}) {
    return QaState(
      messages: messages ?? this.messages,
      answering: answering ?? this.answering,
    );
  }
}

/// 会话的唯一持有者：页面只渲染状态、只发事件（SPEC M3 4）。
class QaController extends Notifier<QaState> {
  late AiClient _aiClient;
  bool _disposed = false;

  @override
  QaState build() {
    _aiClient = ref.watch(aiClientProvider);
    _disposed = false;
    ref.onDispose(() => _disposed = true);
    return const QaState();
  }

  /// 文字提问：追加使用者消息与占位回答后调用 AI。
  Future<void> sendText(String text) async {
    final String trimmed = text.trim();
    if (trimmed.isEmpty || state.answering) {
      return;
    }
    await _send(QaRequest(text: trimmed, source: WrongQuestionSource.text));
  }

  /// 图片提问：拍照 / 相册选图后立即以缩略图气泡发出，正文可为空。
  Future<void> sendImage({
    required Uint8List bytes,
    required WrongQuestionSource source,
    String text = '',
  }) async {
    if (state.answering) {
      return;
    }
    await _send(
      QaRequest(text: text.trim(), source: source, imageBytes: bytes),
    );
  }

  /// 重试：只重发失败的那条请求，不新增使用者消息（SPEC M3 2.1）。
  Future<void> retry() async {
    if (state.answering) {
      return;
    }
    final List<QaMessage> messages = state.messages;
    final int index = messages.lastIndexWhere(
      (QaMessage message) => message is QaErrorMessage,
    );
    if (index < 0) {
      return;
    }
    final QaRequest request = (messages[index] as QaErrorMessage).request;
    final List<QaMessage> replaced = <QaMessage>[...messages];
    replaced[index] = const QaPendingMessage();
    state = state.copyWith(messages: replaced, answering: true);
    await _answer(request);
  }

  Future<void> _send(QaRequest request) async {
    state = state.copyWith(
      messages: <QaMessage>[
        ...state.messages,
        QaUserMessage(
          text: request.text,
          source: request.source,
          imageBytes: request.imageBytes,
          imageKey: request.imageBytes == null
              ? null
              : 'qa-image-${state.messages.length}',
        ),
        const QaPendingMessage(),
      ],
      answering: true,
    );
    await _answer(request);
  }

  Future<void> _answer(QaRequest request) async {
    try {
      final QaAnswer answer = await _aiClient.answerQuestion(
        QaRequestInput(text: request.text, imageBytes: request.imageBytes),
      );
      if (_disposed) {
        return;
      }
      final String questionText = request.text.trim().isNotEmpty
          ? request.text.trim()
          : answer.questionText;
      state = state.copyWith(
        messages: _replacePending(
          QaAnswerMessage(
            answer: answer,
            questionText: questionText,
            source: request.source,
          ),
        ),
        answering: false,
      );
    } catch (_) {
      if (_disposed) {
        return;
      }
      state = state.copyWith(
        messages: _replacePending(
          QaErrorMessage(reason: '解答失败，请重试', request: request),
        ),
        answering: false,
      );
    }
  }

  /// 占位回答永远在末尾；成功或失败都在原位替换，不改变消息顺序。
  List<QaMessage> _replacePending(QaMessage message) {
    final List<QaMessage> messages = <QaMessage>[...state.messages];
    final int index = messages.lastIndexWhere(
      (QaMessage element) => element is QaPendingMessage,
    );
    if (index >= 0) {
      messages[index] = message;
    }
    return messages;
  }
}

final NotifierProvider<QaController, QaState> qaControllerProvider =
    NotifierProvider<QaController, QaState>(QaController.new);
