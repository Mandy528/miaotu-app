import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/network/ai_client.dart';
import '../../../core/network/ai_failure.dart';
import '../../../core/network/ai_models.dart';
import '../../../core/submission/submission_failure.dart';
import '../../profile/application/ai_config_controller.dart';
import '../../submission/application/submission_queue_controller.dart';
import '../../wrong_book/domain/wrong_question.dart';
import '../domain/qa_history.dart';
import '../domain/qa_message.dart';

/// 发送结果：页面据此决定是否清空输入、是否滚动到底部。
enum QaSendResult {
  /// 已发出并等待回答。
  sent,

  /// 已入队，联网后自动重试。
  queued,

  /// 空输入或解答中，忽略本次操作。
  ignored,
}

/// 单会话状态：消息只在内存，重建应用即清空（SPEC M3 2.1）。
/// 方向模式与普通答疑共用同一份会话，只由入口决定，不靠关键词识别（SPEC M9 2.1）。
@immutable
class QaState {
  const QaState({
    this.messages = const <QaMessage>[],
    this.answering = false,
    this.direction = false,
  });

  final List<QaMessage> messages;

  /// 解答进行中：输入栏发送按钮置灰，禁止重复提交。
  final bool answering;

  /// 是否处于方向对话：页头文案、回答卡类型与跳转入口随之切换。
  final bool direction;

  bool get isEmpty => messages.isEmpty;

  QaState copyWith({
    List<QaMessage>? messages,
    bool? answering,
    bool? direction,
  }) {
    return QaState(
      messages: messages ?? this.messages,
      answering: answering ?? this.answering,
      direction: direction ?? this.direction,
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

  /// 进入方向对话：新开一段会话，不带入普通答疑的历史消息（SPEC M9 2.1）。
  void enterDirection() {
    if (state.answering) {
      return;
    }
    state = const QaState(direction: true);
  }

  /// 退出方向对话：方向会话不保留，回到普通答疑空态（SPEC M9 2.1）。
  void exitDirection() {
    if (!state.direction) {
      return;
    }
    state = const QaState();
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
    await _answer(error.request, error.history);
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
    // 上下文在追加本轮消息之前取：带的是此前最近 6 条（SPEC M11 2.4）。
    final List<AiChatMessage> history = QaHistory.build(state.messages);
    final SubmissionFailureKind? failure = SubmissionJudge.precheck(
      demoMode: ref.read(aiDemoModeProvider),
      online: ref.read(networkOnlineProvider),
    );
    // 方向对话不入离线队列（SPEC M9 2.4）：断网时直接请求，失败留在会话里重试。
    if (state.direction) {
      await _send(request, history);
      return QaSendResult.sent;
    }
    if (failure == SubmissionFailureKind.offline) {
      await _enqueue(request);
      return QaSendResult.queued;
    }
    await _send(request, history);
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

  Future<void> _send(QaRequest request, List<AiChatMessage> history) async {
    state = state.copyWith(
      messages: <QaMessage>[
        ...state.messages,
        _userMessage(request),
        const QaPendingMessage(),
      ],
      answering: true,
    );
    await _answer(request, history);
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

  Future<void> _answer(QaRequest request, List<AiChatMessage> history) async {
    if (state.direction) {
      await _answerDirection(request, history);
      return;
    }
    try {
      final QaAnswer answer = await _aiClient.answerQuestion(
        QaRequestInput(
          text: request.text,
          imageBytes: request.imageBytes,
          history: history,
        ),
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
    } on AiRequestException catch (error) {
      _failAnswer(request, history: history, kind: error.kind);
    } catch (_) {
      _failAnswer(request, history: history);
    }
  }

  /// 方向回答：契约缺段或类型不符即按失败处理，不展示残缺结果（SPEC M9 2.2）。
  Future<void> _answerDirection(
    QaRequest request,
    List<AiChatMessage> history,
  ) async {
    try {
      final DirectionAnswer answer = await _aiClient.answerDirection(
        DirectionRequestInput(
          text: request.text,
          imageBytes: request.imageBytes,
          history: history,
        ),
      );
      if (_disposed) {
        return;
      }
      state = state.copyWith(
        messages: _replacePending(
          DirectionAnswerMessage(
            answer: answer,
            questionText: request.text,
          ),
        ),
        answering: false,
      );
    } on AiRequestException catch (error) {
      _failAnswer(request, history: history, kind: error.kind);
    } catch (_) {
      _failAnswer(request, history: history);
    }
  }

  void _failAnswer(
    QaRequest request, {
    List<AiChatMessage> history = const <AiChatMessage>[],
    AiFailureKind? kind,
  }) {
    if (_disposed) {
      return;
    }
    state = state.copyWith(
      messages: _replacePending(
        QaErrorMessage(
          reason: kind == null
              ? SubmissionCopy.failureMessage(
                  SubmissionFailureKind.callFailed,
                  SubmissionTarget.qa,
                )
              : SubmissionCopy.aiFailureMessage(kind, SubmissionTarget.qa),
          request: request,
          kind: kind,
          history: history,
        ),
      ),
      answering: false,
    );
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
