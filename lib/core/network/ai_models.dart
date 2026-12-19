import 'package:flutter/foundation.dart';

/// 答疑契约（docs/facts/technical-solution.md）：解析后的唯一内部结构。
@immutable
class QaAnswer {
  const QaAnswer({
    required this.answer,
    required this.knowledgePoints,
    required this.similarExamples,
    required this.pitfalls,
    required this.shouldSave,
  });

  final String answer;
  final List<String> knowledgePoints;
  final List<String> similarExamples;
  final List<String> pitfalls;
  final bool shouldSave;
}

/// 计划契约：阶段 → 任务（日期 + 标题）。
@immutable
class PlanDraft {
  const PlanDraft({required this.phases, this.rawJson = ''});

  final List<PlanPhase> phases;

  /// 模型原始返回文本，采纳时原样写入 `plans.raw_plan_json`（SPEC M2 2.5）。
  final String rawJson;
}

@immutable
class PlanPhase {
  const PlanPhase({required this.name, required this.tasks});

  final String name;
  final List<PlanTask> tasks;
}

@immutable
class PlanTask {
  const PlanTask({required this.date, required this.title});

  /// 本地日期文本 `YYYY-MM-DD`。
  final String date;
  final String title;
}
