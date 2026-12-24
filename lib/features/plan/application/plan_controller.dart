import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_dependencies.dart';
import '../../../app/providers.dart';
import '../../../core/network/ai_client.dart';
import '../../../core/network/ai_failure.dart';
import '../../../core/network/ai_models.dart';
import '../../../core/notifications/reminder_platform.dart';
import '../../../core/storage/plan_adjust_store.dart';
import '../../../core/submission/submission_failure.dart';
import '../../../core/ui/app_toast.dart';
import '../../../core/utils/date_format.dart';
import '../../profile/application/ai_config_controller.dart';
import '../../submission/application/submission_queue_controller.dart';
import '../data/plan_repository.dart';
import '../domain/checkin_status.dart';
import '../domain/plan_adjust.dart';
import '../domain/plan_draft_model.dart';
import '../domain/plan_models.dart';

/// 生成流程阶段（SPEC M2 2.1、M4 2.2）：无计划/输入 → 生成中或已排队 →
/// 预览，失败同页重试。
enum PlanFlowStage { idle, generating, queued, preview, failed }

/// 提交结果：演示模式与联网时都直接生成，断网则入队。
enum PlanSubmitResult { started, queued }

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
    this.failureKind,
    this.queuedSubmissionId,
    this.readyNotice = false,
    this.rescheduledToday = false,
    this.clampedCount = 0,
  });

  /// 当前本地日期 `YYYY-MM-DD`，跨零点后由 [PlanController.syncToday] 重算。
  final String today;
  final bool loading;
  final ActivePlan? plan;
  final PlanFlowStage stage;
  final PlanDraftModel? draft;
  final PlanRequest? request;
  final String? failureMessage;

  /// 归一后的失败类型：决定失败页是否给「去换模型」「去配置」（SPEC M11 2.6）。
  final AiFailureKind? failureKind;

  /// 当前计划请求对应的队列记录：手动重试走队列，不重复入队。
  final int? queuedSubmissionId;

  /// 计划页顶部的一次性提示「计划已生成，去查看」（SPEC M4 2.2）。
  final bool readyNotice;

  /// 今天是否真的发生过自动/手动重排：只有日期实际变化才为真（SPEC M7 2.1）。
  final bool rescheduledToday;

  /// 本次越界修复中被夹到截止日的任务数（SPEC M7 2.7）。
  final int clampedCount;

  bool get hasPlan => plan != null;

  /// 截止日已过：不重排，详情显示「计划已过期，请重新生成」。
  bool get planExpired {
    final ActivePlan? current = plan;
    return current != null && current.ddl.compareTo(today) < 0;
  }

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
    AiFailureKind? failureKind,
    bool clearFailureKind = false,
    bool clearFailure = false,
    int? queuedSubmissionId,
    bool clearQueuedSubmission = false,
    bool? readyNotice,
    bool? rescheduledToday,
    int? clampedCount,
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
      failureKind: (clearFailure || clearFailureKind)
          ? null
          : (failureKind ?? this.failureKind),
      queuedSubmissionId: clearQueuedSubmission
          ? null
          : (queuedSubmissionId ?? this.queuedSubmissionId),
      readyNotice: readyNotice ?? this.readyNotice,
      rescheduledToday: rescheduledToday ?? this.rescheduledToday,
      clampedCount: clampedCount ?? this.clampedCount,
    );
  }
}

class PlanController extends Notifier<PlanState> {
  /// 任务标题上限：超长截断输入，不报错（SPEC M7 2.4）。
  static const int titleMaxLength = 60;

  late PlanRepository _repository;
  late AiClient _aiClient;
  late ReminderClock _clock;
  late PlanAdjustStore _adjustStore;
  bool _disposed = false;

  String _today() => AppDate.iso(_clock.now());

  @override
  PlanState build() {
    final AppDependencies dependencies = ref.watch(appDependenciesProvider);
    _repository = PlanRepository(dependencies.database);
    _aiClient = dependencies.aiClient;
    _clock = dependencies.clock;
    _adjustStore = dependencies.planAdjustStore;
    _disposed = false;
    ref.onDispose(() => _disposed = true);
    Future<void>.microtask(_initialize);
    return PlanState(today: _today());
  }

  /// 启动顺序：先做当天首次自动重排（静默、不阻塞），再读计划。
  Future<void> _initialize() async {
    await _reorderIfNeeded();
    if (_disposed) {
      return;
    }
    await reload();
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

  /// 跨零点重算「今天」；日期变化时先按新日期重排，再重新加载今日任务。
  Future<void> syncToday() async {
    final String today = _today();
    if (today == state.today) {
      return;
    }
    state = state.copyWith(
      today: today,
      rescheduledToday: false,
      clampedCount: 0,
    );
    await _reorderIfNeeded();
    if (_disposed) {
      return;
    }
    await reload();
  }

  /// 每天首次进入 App 的静默重排：同一天不重复执行，失败不阻塞页面（SPEC M7 2.1）。
  Future<void> _reorderIfNeeded() async {
    try {
      final ActivePlan? plan = await _repository.loadActivePlan();
      if (plan == null || _disposed) {
        return;
      }
      final String? lastDate = await _adjustStore.readLastReorderDate(plan.id);
      if (lastDate == state.today) {
        return;
      }
      await _applyReorder(plan);
    } catch (_) {
      // 静默失败：不弹窗、不打断首页渲染。
    }
  }

  /// 重排并落库：只写日期实际变化的条目，幂等标记写进偏好存储。
  Future<PlanReorderResult?> _applyReorder(ActivePlan plan) async {
    final PlanReorderResult result = computeReorder(
      plan: plan,
      today: state.today,
    );
    if (result.expired) {
      return result;
    }
    await _repository.applyTaskDates(result.changes);
    await _adjustStore.writeLastReorderDate(plan.id, state.today);
    if (_disposed) {
      return result;
    }
    if (result.changed) {
      state = state.copyWith(
        rescheduledToday: true,
        clampedCount: result.clampedCount,
      );
    }
    return result;
  }

  /// 详情页「更多 → 按进度重排」：用户主动触发，不受当天幂等限制。
  Future<PlanAdjustOutcome> reorderByProgress() async {
    final ActivePlan? plan = state.plan;
    if (plan == null) {
      return PlanAdjustOutcome.failed;
    }
    PlanReorderResult? result;
    try {
      result = await _applyReorder(plan);
    } catch (_) {
      result = null;
    }
    if (!_disposed) {
      await reload();
    }
    if (result == null) {
      _toast(PlanAdjustCopy.failed);
      return PlanAdjustOutcome.failed;
    }
    if (result.expired) {
      _toast(PlanAdjustCopy.expired);
      return PlanAdjustOutcome.expired;
    }
    _toast(result.changed ? PlanAdjustCopy.reordered : PlanAdjustCopy.noChange);
    return PlanAdjustOutcome.done;
  }

  /// 手动改期：范围限「今天 ~ 截止日」，阶段归属随日期重新推导。
  Future<PlanAdjustOutcome> moveTask({
    required int taskId,
    required String date,
  }) async {
    final ActivePlan? plan = state.plan;
    if (plan == null) {
      return PlanAdjustOutcome.failed;
    }
    final String target = date.trim();
    if (target.compareTo(state.today) < 0 || target.compareTo(plan.ddl) > 0) {
      _toast(PlanAdjustCopy.invalidDate);
      return PlanAdjustOutcome.invalid;
    }
    try {
      await _repository.moveTask(
        taskId: taskId,
        date: target,
        phase: phaseNameForDate(plan.phaseRanges(), target),
        today: state.today,
      );
    } on PlanTaskLockedException {
      _toast(PlanAdjustCopy.locked);
      return PlanAdjustOutcome.locked;
    } on PlanTaskOutOfRangeException {
      _toast(PlanAdjustCopy.invalidDate);
      return PlanAdjustOutcome.invalid;
    } catch (_) {
      _toast(PlanAdjustCopy.failed);
      return PlanAdjustOutcome.failed;
    }
    if (!_disposed) {
      await reload();
    }
    return PlanAdjustOutcome.done;
  }

  /// 编辑标题：去首尾空格后不可为空，最长 60 字。
  Future<PlanAdjustOutcome> renameTask({
    required int taskId,
    required String title,
  }) async {
    final String normalized = normalizeTitle(title);
    if (normalized.isEmpty) {
      _toast(PlanAdjustCopy.invalidTitle);
      return PlanAdjustOutcome.invalid;
    }
    try {
      await _repository.renameTask(taskId: taskId, title: normalized);
    } catch (_) {
      _toast(PlanAdjustCopy.failed);
      return PlanAdjustOutcome.failed;
    }
    if (!_disposed) {
      await reload();
    }
    _toast(PlanAdjustCopy.saved);
    return PlanAdjustOutcome.done;
  }

  /// 新增任务：只填标题与日期，阶段由日期推断。
  Future<PlanAdjustOutcome> addTask({
    required String title,
    required String date,
  }) async {
    final ActivePlan? plan = state.plan;
    if (plan == null) {
      return PlanAdjustOutcome.failed;
    }
    final String normalized = normalizeTitle(title);
    if (normalized.isEmpty) {
      _toast(PlanAdjustCopy.invalidTitle);
      return PlanAdjustOutcome.invalid;
    }
    final String target = date.trim();
    if (state.planExpired) {
      _toast(PlanAdjustCopy.expired);
      return PlanAdjustOutcome.expired;
    }
    if (target.compareTo(state.today) < 0 || target.compareTo(plan.ddl) > 0) {
      _toast(PlanAdjustCopy.invalidDate);
      return PlanAdjustOutcome.invalid;
    }
    try {
      await _repository.insertTask(
        planId: plan.id,
        date: target,
        phase: phaseNameForDate(plan.phaseRanges(), target),
        title: normalized,
        today: state.today,
      );
    } on PlanTaskOutOfRangeException {
      _toast(PlanAdjustCopy.invalidDate);
      return PlanAdjustOutcome.invalid;
    } catch (_) {
      _toast(PlanAdjustCopy.failed);
      return PlanAdjustOutcome.failed;
    }
    if (!_disposed) {
      await reload();
    }
    _toast(PlanAdjustCopy.added);
    return PlanAdjustOutcome.done;
  }

  /// 删除任务：已打卡任务在数据层拒绝，删完从详情与首页一起消失。
  Future<PlanAdjustOutcome> deleteTask({required int taskId}) async {
    try {
      await _repository.deleteTask(taskId);
    } on PlanTaskLockedException {
      _toast(PlanAdjustCopy.locked);
      return PlanAdjustOutcome.locked;
    } catch (_) {
      _toast(PlanAdjustCopy.failed);
      return PlanAdjustOutcome.failed;
    }
    if (!_disposed) {
      await reload();
    }
    return PlanAdjustOutcome.done;
  }

  /// 标题统一口径：去首尾空格 + 超长截断（输入与提交都走这里）。
  static String normalizeTitle(String value) {
    final String trimmed = value.trim();
    if (trimmed.length <= titleMaxLength) {
      return trimmed;
    }
    return trimmed.substring(0, titleMaxLength);
  }

  void _toast(String message) {
    if (_disposed) {
      return;
    }
    ref.read(toastControllerProvider.notifier).show(message);
  }

  /// 需求输入提交后按统一判定分流：断网入队，其余直接生成。
  Future<PlanSubmitResult> startGeneration(PlanRequest request) async {
    final SubmissionFailureKind? failure = SubmissionJudge.precheck(
      demoMode: ref.read(aiDemoModeProvider),
      online: ref.read(networkOnlineProvider),
    );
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
    } on AiRequestException catch (error) {
      _failGeneration(
        SubmissionCopy.aiFailureMessage(error.kind, SubmissionTarget.plan),
        kind: error.kind,
      );
    } catch (_) {
      _failGeneration(
        SubmissionCopy.failureMessage(
          SubmissionFailureKind.callFailed,
          SubmissionTarget.plan,
        ),
      );
    }
  }

  void _failGeneration(String message, {AiFailureKind? kind}) {
    if (_disposed) {
      return;
    }
    state = state.copyWith(
      stage: PlanFlowStage.failed,
      failureMessage: message,
      failureKind: kind,
      clearFailureKind: kind == null,
    );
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
