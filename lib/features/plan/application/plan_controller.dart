import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_dependencies.dart';
import '../../../app/providers.dart';
import '../../../core/network/ai_client.dart';
import '../../../core/network/ai_models.dart';
import '../../../core/utils/date_format.dart';
import '../data/plan_repository.dart';
import '../domain/checkin_status.dart';
import '../domain/plan_draft_model.dart';
import '../domain/plan_models.dart';

/// 生成流程阶段（SPEC M2 2.1）：无计划/输入 → 生成中 → 预览，失败同页重试。
enum PlanFlowStage { idle, generating, preview, failed }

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
  });

  /// 当前本地日期 `YYYY-MM-DD`，跨零点后由 [PlanController.syncToday] 重算。
  final String today;
  final bool loading;
  final ActivePlan? plan;
  final PlanFlowStage stage;
  final PlanDraftModel? draft;
  final PlanRequest? request;
  final String? failureMessage;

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

  /// 需求输入提交后进入生成中；失败只回退到失败态，已填内容保留在请求里。
  Future<void> startGeneration(PlanRequest request) async {
    state = state.copyWith(
      stage: PlanFlowStage.generating,
      clearDraft: true,
      request: request,
      clearFailure: true,
    );
    await _generate(request);
  }

  Future<void> retry() async {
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
        failureMessage: '计划生成失败，请重试',
      );
    }
  }

  /// 退出预览：丢弃草案，不做任何落库。
  void discardDraft() {
    state = state.copyWith(
      stage: PlanFlowStage.idle,
      clearDraft: true,
      clearRequest: true,
      clearFailure: true,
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
