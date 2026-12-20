import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_dependencies.dart';
import '../../../app/providers.dart';
import '../../../core/media/temp_image_store.dart';
import '../../../core/network/ai_client.dart';
import '../../../core/network/ai_models.dart';
import '../../plan/application/plan_controller.dart';
import '../../plan/domain/plan_draft_model.dart';
import '../../qa/application/qa_controller.dart';
import '../../qa/domain/qa_message.dart';
import '../data/pending_submission_repository.dart';
import '../domain/pending_submission.dart';

/// 队列对外只暴露「还有几条、是否在处理」，页面据此展示排队状态。
@immutable
class SubmissionQueueState {
  const SubmissionQueueState({
    this.items = const <PendingSubmission>[],
    this.processing = false,
  });

  final List<PendingSubmission> items;
  final bool processing;

  int get count => items.length;

  int get pendingCount => items
      .where(
        (PendingSubmission item) =>
            item.status == PendingSubmissionStatus.pending,
      )
      .length;

  SubmissionQueueState copyWith({
    List<PendingSubmission>? items,
    bool? processing,
  }) {
    return SubmissionQueueState(
      items: items ?? this.items,
      processing: processing ?? this.processing,
    );
  }
}

/// 答疑与计划共用的唯一待提交队列（SPEC M4 4）：
/// 串行重试、同一请求最多自动重试 3 次、成功后立刻删除记录与临时图片。
class SubmissionQueueController extends Notifier<SubmissionQueueState> {
  late PendingSubmissionRepository _repository;
  late AiClient _aiClient;
  late TempImageStore _tempImages;
  StreamSubscription<bool>? _network;
  bool _draining = false;
  bool _disposed = false;

  @override
  SubmissionQueueState build() {
    final AppDependencies dependencies = ref.watch(appDependenciesProvider);
    _repository = PendingSubmissionRepository(dependencies.database);
    _aiClient = dependencies.aiClient;
    _tempImages = dependencies.tempImageStore;
    _disposed = false;
    // 网络恢复事件即续跑，不轮询网络状态（SPEC M4 4）。
    _network = dependencies.networkStatus.onChanged.listen((bool online) {
      if (online) {
        unawaited(drain());
      }
    });
    ref.onDispose(() {
      _disposed = true;
      _network?.cancel();
    });
    // 启动即恢复重启前的队列；已联网时直接续跑。
    Future<void>.microtask(() async {
      await _reload();
      if (dependencies.networkStatus.isOnline) {
        await drain();
      }
    });
    return const SubmissionQueueState();
  }

  Future<int> enqueueQa({required QaRequest request, String? imagePath}) async {
    final int id = await _repository.enqueue(
      type: PendingSubmissionType.qa,
      payload: PendingQaPayload(
        text: request.text,
        source: request.source,
      ).toJson(),
      imagePath: imagePath,
    );
    await _reload();
    return id;
  }

  Future<int> enqueuePlan(PlanRequest request) async {
    final int id = await _repository.enqueue(
      type: PendingSubmissionType.plan,
      payload: PendingPlanPayload(
        examContent: request.examContent,
        ddl: request.ddl,
      ).toJson(),
    );
    await _reload();
    return id;
  }

  /// 手动重试用原记录再试一次；成功后删除，失败保留在手动态。
  /// 返回 false 表示没有可重试的记录（页面据此恢复原状）。
  Future<bool> retryManually(int id) async {
    if (_draining) {
      return false;
    }
    final PendingSubmission? item = await _repository.findById(id);
    if (item == null) {
      return false;
    }
    _draining = true;
    state = state.copyWith(processing: true);
    try {
      await _attempt(item);
    } finally {
      _draining = false;
      if (!_disposed) {
        state = state.copyWith(processing: false);
      }
      await _reload();
    }
    return true;
  }

  /// 按入队顺序串行处理：一次只写一条，避免并发写库。
  Future<void> drain() async {
    if (_draining || _disposed) {
      return;
    }
    _draining = true;
    state = state.copyWith(processing: true);
    try {
      while (!_disposed) {
        final List<PendingSubmission> pending = await _repository.loadPending();
        if (pending.isEmpty) {
          break;
        }
        final PendingSubmission item = pending.first;
        await _attempt(item);
        final PendingSubmission? after = await _repository.findById(item.id);
        if (after == null) {
          continue;
        }
        // 防御：次数没有推进说明本次未能记录失败，直接退出避免空转。
        if (after.retryCount <= item.retryCount) {
          break;
        }
      }
    } finally {
      _draining = false;
      if (!_disposed) {
        state = state.copyWith(processing: false);
      }
      await _reload();
    }
  }

  Future<void> _attempt(PendingSubmission item) async {
    final Uint8List? imageBytes = item.imagePath == null
        ? null
        : await _tempImages.read(item.imagePath!);
    try {
      if (item.type == PendingSubmissionType.qa) {
        final PendingQaPayload payload = PendingQaPayload.fromJson(
          item.payload,
        );
        final QaAnswer answer = await _aiClient.answerQuestion(
          QaRequestInput(text: payload.text, imageBytes: imageBytes),
        );
        await _deleteWithImage(item);
        _deliverQa(item, payload, answer, imageBytes);
      } else {
        final PendingPlanPayload payload = PendingPlanPayload.fromJson(
          item.payload,
        );
        final PlanDraft draft = await _aiClient.generatePlan(
          examContent: payload.examContent,
          ddl: payload.ddl,
        );
        await _repository.delete(item.id);
        _deliverPlan(item, payload, draft);
      }
    } catch (_) {
      await _onAttemptFailed(item);
    }
  }

  /// 成功：先清空路径再删文件，最后删除记录，不留历史（SPEC M4 2.2）。
  Future<void> _deleteWithImage(PendingSubmission item) async {
    final String? imagePath = item.imagePath;
    if (imagePath != null) {
      await _repository.clearImagePath(item.id);
      await _tempImages.delete(imagePath);
    }
    await _repository.delete(item.id);
  }

  void _deliverQa(
    PendingSubmission item,
    PendingQaPayload payload,
    QaAnswer answer,
    Uint8List? imageBytes,
  ) {
    ref
        .read(qaControllerProvider.notifier)
        .onQueuedAnswerCompleted(
          queueId: item.id,
          request: QaRequest(
            text: payload.text,
            source: payload.source,
            imageBytes: imageBytes,
          ),
          answer: answer,
        );
  }

  void _deliverPlan(
    PendingSubmission item,
    PendingPlanPayload payload,
    PlanDraft draft,
  ) {
    ref
        .read(planControllerProvider.notifier)
        .onQueuedPlanCompleted(
          draft: PlanDraftModel.fromAi(draft),
          request: PlanRequest(
            examContent: payload.examContent,
            ddl: payload.ddl,
          ),
        );
  }

  Future<void> _onAttemptFailed(PendingSubmission item) async {
    final PendingSubmission? updated = await _repository.recordFailure(item.id);
    final int retryCount = updated?.retryCount ?? item.retryCount + 1;
    // 首次 + 2 次自动重试（合计 3 次）后不再自动发起（SPEC M4 4）。
    final bool exhausted = retryCount >= PendingSubmission.maxAttempts;
    if (item.type == PendingSubmissionType.qa) {
      final PendingQaPayload payload = PendingQaPayload.fromJson(item.payload);
      ref
          .read(qaControllerProvider.notifier)
          .onQueuedAttemptFailed(
            queueId: item.id,
            request: QaRequest(text: payload.text, source: payload.source),
            exhausted: exhausted,
          );
    } else {
      ref
          .read(planControllerProvider.notifier)
          .onQueuedPlanAttemptFailed(exhausted: exhausted);
    }
  }

  Future<void> _reload() async {
    final List<PendingSubmission> items = await _repository.loadAll();
    if (_disposed) {
      return;
    }
    state = state.copyWith(items: items);
  }
}

final NotifierProvider<SubmissionQueueController, SubmissionQueueState>
submissionQueueControllerProvider =
    NotifierProvider<SubmissionQueueController, SubmissionQueueState>(
      SubmissionQueueController.new,
    );
