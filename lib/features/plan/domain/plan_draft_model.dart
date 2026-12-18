import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../core/network/ai_models.dart';

/// 生成后的可编辑草案：只存在于内存，退出预览即丢弃（SPEC M2 2.1）。
@immutable
class PlanDraftModel {
  const PlanDraftModel({required this.phases, required this.rawJson});

  final List<PlanDraftPhase> phases;

  /// 模型原始返回，采纳时原样写入 `plans.raw_plan_json`。
  final String rawJson;

  int get taskCount => phases.fold(
    0,
    (int sum, PlanDraftPhase phase) => sum + phase.tasks.length,
  );

  /// 就地编辑一条任务：改标题或日期，返回新的草案。
  PlanDraftModel updateTask({
    required int phaseIndex,
    required int taskIndex,
    String? date,
    String? title,
  }) {
    final List<PlanDraftPhase> updated = <PlanDraftPhase>[];
    for (int i = 0; i < phases.length; i++) {
      final PlanDraftPhase phase = phases[i];
      if (i != phaseIndex) {
        updated.add(phase);
        continue;
      }
      final List<PlanDraftTask> tasks = <PlanDraftTask>[];
      for (int j = 0; j < phase.tasks.length; j++) {
        final PlanDraftTask task = phase.tasks[j];
        tasks.add(
          j == taskIndex ? task.copyWith(date: date, title: title) : task,
        );
      }
      updated.add(PlanDraftPhase(name: phase.name, tasks: tasks));
    }
    return PlanDraftModel(phases: updated, rawJson: rawJson);
  }

  static PlanDraftModel fromAi(PlanDraft draft) {
    return PlanDraftModel(
      phases: <PlanDraftPhase>[
        for (final PlanPhase phase in draft.phases)
          PlanDraftPhase(
            name: phase.name,
            tasks: <PlanDraftTask>[
              for (final PlanTask task in phase.tasks)
                PlanDraftTask(date: task.date, title: task.title),
            ],
          ),
      ],
      rawJson: draft.rawJson.isNotEmpty ? draft.rawJson : _encode(draft),
    );
  }

  static String _encode(PlanDraft draft) {
    return jsonEncode(<String, Object?>{
      'phases': <Object?>[
        for (final PlanPhase phase in draft.phases)
          <String, Object?>{
            'name': phase.name,
            'tasks': <Object?>[
              for (final PlanTask task in phase.tasks)
                <String, Object?>{'date': task.date, 'title': task.title},
            ],
          },
      ],
    });
  }
}

@immutable
class PlanDraftPhase {
  const PlanDraftPhase({required this.name, required this.tasks});

  final String name;
  final List<PlanDraftTask> tasks;
}

@immutable
class PlanDraftTask {
  const PlanDraftTask({required this.date, required this.title});

  final String date;
  final String title;

  PlanDraftTask copyWith({String? date, String? title}) {
    return PlanDraftTask(date: date ?? this.date, title: title ?? this.title);
  }
}
