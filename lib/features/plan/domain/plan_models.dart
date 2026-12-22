import 'package:flutter/foundation.dart';

import '../../../core/utils/date_format.dart';
import 'checkin_status.dart';

/// 已采纳计划中的一条任务（含当天打卡状态；无记录时 [recordStatus] 为 null）。
@immutable
class PlanTaskEntry {
  const PlanTaskEntry({
    required this.id,
    required this.date,
    required this.phase,
    required this.title,
    required this.sortOrder,
    required this.recordStatus,
  });

  final int id;
  final String date;
  final String? phase;
  final String title;
  final int sortOrder;

  /// 数据库里真实的打卡记录；null 表示从未打卡（不预写记录）。
  final CheckinStatus? recordStatus;

  /// 展示用状态：无记录时视为未完成。
  CheckinStatus get status => recordStatus ?? CheckinStatus.pending;
}

/// 当前唯一有效计划（首版只保留一份）。
@immutable
class ActivePlan {
  const ActivePlan({
    required this.id,
    required this.examContent,
    required this.ddl,
    required this.createdAt,
    required this.tasks,
    this.declaredPhases = const <PlanDeclaredPhase>[],
  });

  final int id;
  final String examContent;
  final String ddl;
  final int createdAt;
  final List<PlanTaskEntry> tasks;

  /// 采纳时的阶段声明（来自 `plans.raw_plan_json`）：任务被删空后仍能保留
  /// 阶段标题与原始日期范围（SPEC M7 2.6）。
  final List<PlanDeclaredPhase> declaredPhases;

  int get totalCount => tasks.length;

  /// 累计完成数：全部任务中状态为 done 的记录数（SPEC M2 2.3）。
  int get doneCount => tasks
      .where((PlanTaskEntry task) => task.status == CheckinStatus.done)
      .length;

  double get progress => totalCount == 0 ? 0 : doneCount / totalCount;

  /// 某人本地日期的任务，按同日排序值升序。
  List<PlanTaskEntry> tasksOn(String date) {
    final List<PlanTaskEntry> result = tasks
        .where((PlanTaskEntry task) => task.date == date)
        .toList();
    result.sort(_bySortOrder);
    return result;
  }

  /// 今天及以前的记录，按日期倒序分组；同一天内按排序值升序。
  List<PlanDateGroup> recordGroups({required String today}) {
    final Map<String, List<PlanTaskEntry>> grouped =
        <String, List<PlanTaskEntry>>{};
    for (final PlanTaskEntry task in tasks) {
      if (task.date.compareTo(today) > 0) {
        continue;
      }
      grouped.putIfAbsent(task.date, () => <PlanTaskEntry>[]).add(task);
    }
    final List<String> dates = grouped.keys.toList()
      ..sort((String a, String b) => b.compareTo(a));
    return <PlanDateGroup>[
      for (final String date in dates)
        PlanDateGroup(date: date, tasks: grouped[date]!..sort(_bySortOrder)),
    ];
  }

  /// 按阶段分组：优先按采纳时的阶段声明顺序分组（含被删空的阶段）；
  /// 历史数据没有阶段声明时，退化为按任务写入顺序连续分组。
  List<PlanPhaseGroup> phaseGroups() {
    if (declaredPhases.isEmpty) {
      final List<PlanPhaseGroup> fallback = <PlanPhaseGroup>[];
      for (final PlanTaskEntry task in tasks) {
        final String name = task.phase ?? '';
        if (fallback.isEmpty || fallback.last.name != name) {
          fallback.add(PlanPhaseGroup(name: name, tasks: <PlanTaskEntry>[task]));
        } else {
          fallback.last.tasks.add(task);
        }
      }
      return fallback;
    }

    final Map<String, List<PlanTaskEntry>> byName =
        <String, List<PlanTaskEntry>>{};
    for (final PlanTaskEntry task in tasks) {
      byName.putIfAbsent(task.phase ?? '', () => <PlanTaskEntry>[]).add(task);
    }
    final List<PlanPhaseGroup> groups = <PlanPhaseGroup>[];
    for (final PlanDeclaredPhase declared in declaredPhases) {
      final String key = declared.name ?? '';
      groups.add(
        PlanPhaseGroup(
          name: key,
          tasks: byName.remove(key) ?? <PlanTaskEntry>[],
          declaredStart: declared.start,
          declaredEnd: declared.end,
        ),
      );
    }
    // 声明之外的任务（例如旧数据或阶段名为空）追加在末尾，不丢任务。
    for (final MapEntry<String, List<PlanTaskEntry>> entry in byName.entries) {
      groups.add(PlanPhaseGroup(name: entry.key, tasks: entry.value));
    }
    return groups;
  }

  /// 阶段的日期区间快照：阶段归属一律由日期推导（SPEC M7 4），
  /// 改期与重排前取一次，避免边改边算导致区间漂移。
  List<PlanPhaseRange> phaseRanges() {
    final List<PlanPhaseRange> ranges = <PlanPhaseRange>[];
    for (final PlanPhaseGroup group in phaseGroups()) {
      ranges.add(
        PlanPhaseRange(
          name: group.name.isEmpty ? null : group.name,
          start: group.startDate,
          end: group.endDate,
        ),
      );
    }
    return ranges;
  }

  static int _bySortOrder(PlanTaskEntry a, PlanTaskEntry b) {
    final int order = a.sortOrder.compareTo(b.sortOrder);
    return order != 0 ? order : a.id.compareTo(b.id);
  }
}

/// 打卡记录页的一个日期分组。
class PlanDateGroup {
  PlanDateGroup({required this.date, required this.tasks});

  final String date;
  final List<PlanTaskEntry> tasks;

  int get doneCount => tasks
      .where((PlanTaskEntry task) => task.status == CheckinStatus.done)
      .length;
}

/// 计划详情页的一个阶段分组。
class PlanPhaseGroup {
  PlanPhaseGroup({
    required this.name,
    required this.tasks,
    this.declaredStart,
    this.declaredEnd,
  });

  final String name;
  final List<PlanTaskEntry> tasks;

  /// 采纳时的阶段区间：任务被删空后仍用它展示标题与日期范围。
  final String? declaredStart;
  final String? declaredEnd;

  String get startDate {
    if (tasks.isEmpty) {
      return declaredStart ?? '';
    }
    final List<String> dates =
        tasks.map((PlanTaskEntry task) => task.date).toList()..sort();
    return dates.first;
  }

  String get endDate {
    if (tasks.isEmpty) {
      return declaredEnd ?? '';
    }
    final List<String> dates =
        tasks.map((PlanTaskEntry task) => task.date).toList()..sort();
    return dates.last;
  }

  String get rangeLabel {
    if (startDate.isEmpty || endDate.isEmpty) {
      return '';
    }
    return AppDate.rangeLabel(startDate, endDate);
  }
}

/// 采纳时的阶段声明：名称 + 原始日期区间（不含任务本身）。
@immutable
class PlanDeclaredPhase {
  const PlanDeclaredPhase({
    required this.name,
    required this.start,
    required this.end,
  });

  final String? name;
  final String start;
  final String end;
}

/// 一个阶段的日期区间快照，用于「按日期推导阶段归属」。
@immutable
class PlanPhaseRange {
  const PlanPhaseRange({
    required this.name,
    required this.start,
    required this.end,
  });

  /// 阶段名；null 表示无阶段名（沿用「第 N 阶段」展示）。
  final String? name;
  final String start;
  final String end;

  /// 日期不晚于本阶段区间结束即归本阶段；更早的日期归第一个阶段。
  bool covers(String date) => date.compareTo(end) <= 0;
}
