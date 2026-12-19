import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_dependencies.dart';
import '../../../app/providers.dart';
import '../../../core/network/ai_client.dart';
import '../../../core/network/ai_models.dart';
import '../../../core/submission/submission_failure.dart';
import '../../../core/utils/date_format.dart';
import '../../profile/application/ai_config_controller.dart';
import '../../submission/application/submission_queue_controller.dart';
import '../data/plan_repository.dart';
import '../domain/checkin_status.dart';
import '../domain/plan_draft_model.dart';
import '../domain/plan_models.dart';

/// 生成流程阶段（SPEC M2 2.1、M4 2.2）：无计划/输入 → 生成中或已排队 →
/// 预览，失败同页重试。
enum PlanFlowStage { idle, generating, queued, preview, failed }

/// 提交结果：未配置时页面只做引导，不发请求也不入队。
enum PlanSubmitResult { started, queued, needsAiConfig }

/// 采纳结果：过期截止日期被拦截时不写库。
enum AdoptResult { adopted, expired, failed }

@immutable
class PlanRequest {
  const PlanRequest({required this.examContent, required this.ddl});

  final String examContent;
  final String ddl;
}

/// 计划生命周期的唯一状态：页面只读它、只发事件，不各自缓存当前计划。
@immutable
class PlanState {
  const PlanState({
    required this.today,
    this.loading = true,
    this.plan,
    this.stage = PlanFlowStage.idle,
    this.draft,
    this.request,
    this.failureMessage,
    this.queuedSubmissionId,
    this.readyNotice = false,
  });

  /// 当前本地日期 `YYYY-MM-DD`，跨零点后由 [PlanController.syncToday] 重算。
  final String today;
  final bool loading;
  final ActivePlan? plan;
  final PlanFlowStage stage;
  final PlanDraftModel? draft;
  final PlanRequest? request;
  final String? failureMessage;

  /// 当前计划请求对应的队列记录：手动重试走队列，不重复入队。
  final int? queuedSubmissionId;

  /// 计划页顶部的一次性提示「计划已生成，去查看」（SPEC M4 2.2）。
  final bool readyNotice;

  bool get hasPlan => plan != null;

  List<PlanTaskEntry> get todayTasks =>
      plan?.tasksOn(today) ?? const <PlanTaskEntry>[];

  int get todayTotal => todayTasks.length;

  /// 今日完成数：只统计 done，partial 与 pending 都不计入（SPEC M2 2.3）。
  int get todayDone => todayTasks
      .where((PlanTaskEntry task) => task.status == CheckinStatus.done)
      .length;

  double get todayProgress => todayTotal == 0 ? 0 : todayDone / todayTotal;

  PlanState copyWith({
    String? today,
    bool? loading,
    ActivePlan? plan,
    bool clearPlan = false,
    PlanFlowStage? stage,
    PlanDraftModel? draft,
    bool clearDraft = false,
    PlanRequest? request,
    bool clearRequest = false,
    String? failureMessage,
    bool clearFailure = false,
    int? queuedSubmissionId,
    bool clearQueuedSubmission = false,
    bool? readyNotice,
  }) {
    return PlanState(
      today: today ?? this.today,
      loading: loading ?? this.loading,
      plan: clearPlan ? null : (plan ?? this.plan),
      stage: stage ?? this.stage,
      draft: clearDraft ? null : (draft ?? this.draft),
      request: clearRequest ? null : (request ?? this.request),
      failureMessage: clearFailure
          ? null
          : (failureMessage ?? this.failureMessage),
      queuedSubmissionId: clearQueuedSubmission
          ? null
          : (queuedSubmissionId ?? this.queuedSubmissionId),
      readyNotice: readyNotice ?? this.readyNotice,
    );
  }
}

class PlanController extends Notifier<PlanState> {
  late PlanRepository _repository;
  late AiClient _aiClient;
  bool _disposed = false;

  @override
  PlanState build() {
    final AppDependencies dependencies = ref.watch(appDependenciesProvider);
    _repository = PlanRepository(dependencies.database);
    _aiClient = dependencies.aiClient;
    _disposed = false;
    ref.onDispose(() => _disposed = true);
    Future<void>.microtask(reload);
    return PlanState(today: AppDate.today());
  }

  /// 从数据库重新读取当前计划；首页、计划页、详情页、记录页共用这一份数据。
  Future<void> reload() async {
    try {
      final ActivePlan? plan = await _repository.loadActivePlan();
      if (_disposed) {
        return;
      }
      state = state.copyWith(
        plan: plan,
        clearPlan: plan == null,
        loading: false,
      );
    } catch (_) {
      if (_disposed) {
        return;
      }
      state = state.copyWith(loading: false);
    }
  }

  /// 跨零点重算「今天」；日期变化时重新加载今日任务。
  Future<void> syncToday() async {
    final String today = AppDate.today();
    if (today == state.today) {
      return;
    }
    state = state.copyWith(today: today);
    await reload();
  }

  /// 需求输入提交后按统一判定分流：未配置交给页面引导，断网入队，其余直接生成。
  Future<PlanSubmitResult> startGeneration(PlanRequest request) async {
    final SubmissionFailureKind? failure = SubmissionJudge.precheck(
      configured: ref.read(aiConfigReadyProvider),
      online: ref.read(networkOnlineProvider),
    );
    if (failure == SubmissionFailureKind.notConfigured) {
      return PlanSubmitResult.needsAiConfig;
    }
    if (failure == SubmissionFailureKind.offline) {
      final int id = await ref
          .read(submissionQueueControllerProvider.notifier)
          .enqueuePlan(request);
      if (_disposed) {
        return PlanSubmitResult.queued;
      }
      state = state.copyWith(
        stage: PlanFlowStage.queued,
        clearDraft: true,
        request: request,
        clearFailure: true,
        queuedSubmissionId: id,
        readyNotice: false,
      );
      return PlanSubmitResult.queued;
    }
    state = state.copyWith(
      stage: PlanFlowStage.generating,
      clearDraft: true,
      request: request,
      clearFailure: true,
      clearQueuedSubmission: true,
      readyNotice: false,
    );
    // 生成过程不阻塞页面跳转：生成中页负责展示与失败重试。
    unawaited(_generate(request));
    return PlanSubmitResult.started;
  }

  /// 失败后重试：来自队列的记录交给队列手动重试，原请求直接重发。
  Future<void> retry() async {
    final int? queuedId = state.queuedSubmissionId;
    if (queuedId != null) {
      state = state.copyWith(
        stage: PlanFlowStage.generating,
        clearFailure: true,
      );
      final bool attempted = await ref
          .read(submissionQueueControllerProvider.notifier)
          .retryManually(queuedId);
      if (!attempted && !_disposed) {
        state = state.copyWith(
          stage: PlanFlowStage.failed,
          failureMessage: SubmissionCopy.queueExhausted,
        );
      }
      return;
    }
    final PlanRequest? request = state.request;
    if (request == null) {
      return;
    }
    state = state.copyWith(stage: PlanFlowStage.generating, clearFailure: true);
    await _generate(request);
  }

  Future<void> _generate(PlanRequest request) async {
    try {
      final PlanDraft draft = await _aiClient.generatePlan(
        examContent: request.examContent,
        ddl: request.ddl,
      );
      if (_disposed) {
        return;
      }
      state = state.copyWith(
        stage: PlanFlowStage.preview,
        draft: PlanDraftModel.fromAi(draft),
        clearFailure: true,
      );
    } catch (_) {
      if (_disposed) {
        return;
      }
      state = state.copyWith(
        stage: PlanFlowStage.failed,
        failureMessage: SubmissionCopy.failureMessage(
          SubmissionFailureKind.callFailed,
          SubmissionTarget.plan,
        ),
      );
    }
  }

  /// 队列里的计划完成：仍在流程内直接进预览，否则顶部留一次性「去查看」提示。
  void onQueuedPlanCompleted({
    required PlanDraftModel draft,
    required PlanRequest request,
  }) {
    final bool inFlow =
        state.stage == PlanFlowStage.queued ||
        state.stage == PlanFlowStage.generating;
    state = state.copyWith(
      stage: PlanFlowStage.preview,
      draft: draft,
      request: request,
      clearFailure: true,
      clearQueuedSubmission: true,
      readyNotice: !inFlow,
    );
  }

  /// 队列自动重试达上限：停在失败态，记录保留并可手动重试。
  void onQueuedPlanAttemptFailed({required bool exhausted}) {
    if (!exhausted) {
      return;
    }
    state = state.copyWith(
      stage: PlanFlowStage.failed,
      failureMessage: SubmissionCopy.queueExhausted,
    );
  }

  /// 计划页「计划已生成，去查看」只提示一次。
  void consumeReadyNotice() {
    if (state.readyNotice) {
      state = state.copyWith(readyNotice: false);
    }
  }

  /// 退出预览：丢弃草案，不做任何落库。
  void discardDraft() {
    state = state.copyWith(
      stage: PlanFlowStage.idle,
      clearDraft: true,
      clearRequest: true,
      clearFailure: true,
      clearQueuedSubmission: true,
      readyNotice: false,
    );
  }

  /// 预览就地编辑：改标题或日期，写回草案。
  void updateDraftTask({
    required int phaseIndex,
    required int taskIndex,
    String? date,
    String? title,
  }) {
    final PlanDraftModel? draft = state.draft;
    if (draft == null) {
      return;
    }
    state = state.copyWith(
      draft: draft.updateTask(
        phaseIndex: phaseIndex,
        taskIndex: taskIndex,
        date: date,
        title: title,
      ),
    );
  }

  /// 采纳：截止日期早于今天时不写库；成功后重新加载并与所有页面共享。
  Future<AdoptResult> adopt() async {
    final PlanDraftModel? draft = state.draft;
    final PlanRequest? request = state.request;
    if (draft == null || request == null) {
      return AdoptResult.failed;
    }
    if (request.ddl.compareTo(state.today) < 0) {
      return AdoptResult.expired;
    }
    try {
      await _repository.adoptPlan(
        examContent: request.examContent,
        ddl: request.ddl,
        draft: draft,
      );
    } catch (_) {
      return AdoptResult.failed;
    }
    if (_disposed) {
      return AdoptResult.failed;
    }
    await reload();
    state = state.copyWith(
      stage: PlanFlowStage.idle,
      clearDraft: true,
      clearRequest: true,
      clearFailure: true,
      clearQueuedSubmission: true,
      readyNotice: false,
    );
    return AdoptResult.adopted;
  }

  /// 打卡：写入（或覆盖）当天记录后重新加载，进度随状态回退。
  Future<void> setCheckin({
    required PlanTaskEntry task,
    required CheckinStatus status,
  }) async {
    await _repository.saveCheckin(
      taskId: task.id,
      date: task.date,
      status: status,
    );
    if (_disposed) {
      return;
    }
    await reload();
  }
}

final NotifierProvider<PlanController, PlanState> planControllerProvider =
    NotifierProvider<PlanController, PlanState>(PlanController.new);
