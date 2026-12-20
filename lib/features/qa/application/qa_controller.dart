import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/network/ai_client.dart';
import '../../../core/network/ai_models.dart';
import '../../../core/submission/submission_failure.dart';
import '../../profile/application/ai_config_controller.dart';
import '../../submission/application/submission_queue_controller.dart';
import '../../wrong_book/domain/wrong_question.dart';
import '../domain/qa_message.dart';

/// 发送结果：页面据此决定是否清空输入、是否跳去补配置。
enum QaSendResult {
  /// 已发出并等待回答。
  sent,

  /// 已入队，联网后自动重试。
  queued,

  /// 未配置 AI：不发请求、不入队，页面跳去「我的」。
  needsAiConfig,

  /// 空输入或解答中，忽略本次操作。
  ignored,
}

/// 单会话状态：消息只在内存，重建应用即清空（SPEC M3 2.1）。
@immutable
class QaState {
  const QaState({this.messages = const <QaMessage>[], this.answering = false});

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

  /// 文字提问：先过一次统一判定，再决定发请求、入队或引导配置。
  Future<QaSendResult> sendText(String text) async {
    final String trimmed = text.trim();
    if (trimmed.isEmpty || state.answering) {
      return QaSendResult.ignored;
    }
    return _submit(QaRequest(text: trimmed, source: WrongQuestionSource.text));
  }

  /// 图片提问：拍照 / 相册选图后立即以缩略图气泡发出，正文可为空。
  Future<QaSendResult> sendImage({
    required Uint8List bytes,
    required WrongQuestionSource source,
    String text = '',
  }) async {
    if (state.answering) {
      return QaSendResult.ignored;
    }
    return _submit(
      QaRequest(text: text.trim(), source: source, imageBytes: bytes),
    );
  }

  /// 重试：失败的那条原位重发，不新增使用者消息（SPEC M3 2.1、M4 2.1）。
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
    final QaErrorMessage error = messages[index] as QaErrorMessage;
    final int? queueId = error.queueId;
    if (queueId != null) {
      await _retryQueued(index, queueId, error);
      return;
    }
    final List<QaMessage> replaced = <QaMessage>[...messages];
    replaced[index] = const QaPendingMessage();
    state = state.copyWith(messages: replaced, answering: true);
    await _answer(error.request);
  }

  /// 队列记录的手动重试：气泡先回到排队态，由队列决定结果。
  Future<void> _retryQueued(
    int index,
    int queueId,
    QaErrorMessage error,
  ) async {
    final List<QaMessage> replaced = <QaMessage>[...state.messages];
    replaced[index] = QaQueuedMessage(queueId: queueId);
    state = state.copyWith(messages: replaced);
    final bool attempted = await ref
        .read(submissionQueueControllerProvider.notifier)
        .retryManually(queueId);
    if (!attempted && !_disposed) {
      final List<QaMessage> restored = <QaMessage>[...state.messages];
      if (index < restored.length) {
        restored[index] = error;
        state = state.copyWith(messages: restored);
      }
    }
  }

  Future<QaSendResult> _submit(QaRequest request) async {
    final SubmissionFailureKind? failure = SubmissionJudge.precheck(
      configured: ref.read(aiConfigReadyProvider),
      online: ref.read(networkOnlineProvider),
    );
    if (failure == SubmissionFailureKind.notConfigured) {
      return QaSendResult.needsAiConfig;
    }
    if (failure == SubmissionFailureKind.offline) {
      await _enqueue(request);
      return QaSendResult.queued;
    }
    await _send(request);
    return QaSendResult.sent;
  }

  /// 断网：写队列并记临时图片路径，会话内用排队气泡代替回答。
  Future<void> _enqueue(QaRequest request) async {
    final Uint8List? bytes = request.imageBytes;
    final String? imagePath = bytes == null
        ? null
        : await ref.read(appDependenciesProvider).tempImageStore.save(bytes);
    final int id = await ref
        .read(submissionQueueControllerProvider.notifier)
        .enqueueQa(request: request, imagePath: imagePath);
    if (_disposed) {
      return;
    }
    state = state.copyWith(
      messages: <QaMessage>[
        ...state.messages,
        _userMessage(request),
        QaQueuedMessage(queueId: id),
      ],
    );
  }

  Future<void> _send(QaRequest request) async {
    state = state.copyWith(
      messages: <QaMessage>[
        ...state.messages,
        _userMessage(request),
        const QaPendingMessage(),
      ],
      answering: true,
    );
    await _answer(request);
  }

  QaUserMessage _userMessage(QaRequest request) {
    return QaUserMessage(
      text: request.text,
      source: request.source,
      imageBytes: request.imageBytes,
      imageKey: request.imageBytes == null
          ? null
          : 'qa-image-${state.messages.length}',
    );
  }

  Future<void> _answer(QaRequest request) async {
    try {
      final QaAnswer answer = await _aiClient.answerQuestion(
        QaRequestInput(text: request.text, imageBytes: request.imageBytes),
      );
      if (_disposed) {
        return;
      }
      state = state.copyWith(
        messages: _replacePending(
          QaAnswerMessage(
            answer: answer,
            questionText: answer.questionText,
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
          QaErrorMessage(
            reason: SubmissionCopy.failureMessage(
              SubmissionFailureKind.callFailed,
              SubmissionTarget.qa,
            ),
            request: request,
          ),
        ),
        answering: false,
      );
    }
  }

  /// 队列里的提问成功了：有排队气泡就原位替换，重启后没有气泡则补回一问一答。
  void onQueuedAnswerCompleted({
    required int queueId,
    required QaRequest request,
    required QaAnswer answer,
  }) {
    final QaAnswerMessage message = QaAnswerMessage(
      answer: answer,
      questionText: answer.questionText,
      source: request.source,
    );
    final int index = state.messages.lastIndexWhere(
      (QaMessage item) =>
          (item is QaQueuedMessage && item.queueId == queueId) ||
          (item is QaErrorMessage && item.queueId == queueId),
    );
    if (index >= 0) {
      final List<QaMessage> messages = <QaMessage>[...state.messages];
      messages[index] = message;
      state = state.copyWith(messages: messages);
      return;
    }
    state = state.copyWith(
      messages: <QaMessage>[
        ...state.messages,
        if (!state.messages.any(
          (QaMessage item) =>
              item is QaUserMessage && item.text == request.text,
        ))
          _userMessage(request),
        message,
      ],
    );
  }

  /// 队列自动重试达上限：排队气泡改为可手动重试的失败气泡。
  void onQueuedAttemptFailed({
    required int queueId,
    required QaRequest request,
    required bool exhausted,
  }) {
    if (!exhausted) {
      return;
    }
    final int index = state.messages.lastIndexWhere(
      (QaMessage item) => item is QaQueuedMessage && item.queueId == queueId,
    );
    if (index < 0) {
      return;
    }
    final List<QaMessage> messages = <QaMessage>[...state.messages];
    messages[index] = QaErrorMessage(
      reason: SubmissionCopy.queueExhausted,
      request: request,
      queueId: queueId,
    );
    state = state.copyWith(messages: messages);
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
