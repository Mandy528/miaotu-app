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

  bool get hasRecord => recordStatus != null;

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
  });

  final int id;
  final String examContent;
  final String ddl;
  final int createdAt;
  final List<PlanTaskEntry> tasks;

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

  /// 按阶段分组（保持任务写入顺序），阶段名为空时按序号展示。
  List<PlanPhaseGroup> phaseGroups() {
    final List<PlanPhaseGroup> groups = <PlanPhaseGroup>[];
    for (final PlanTaskEntry task in tasks) {
      final String name = task.phase ?? '';
      if (groups.isEmpty || groups.last.name != name) {
        groups.add(PlanPhaseGroup(name: name, tasks: <PlanTaskEntry>[task]));
      } else {
        groups.last.tasks.add(task);
      }
    }
    return groups;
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
  PlanPhaseGroup({required this.name, required this.tasks});

  final String name;
  final List<PlanTaskEntry> tasks;

  String get startDate {
    final List<String> dates =
        tasks.map((PlanTaskEntry task) => task.date).toList()..sort();
    return dates.first;
  }

  String get endDate {
    final List<String> dates =
        tasks.map((PlanTaskEntry task) => task.date).toList()..sort();
    return dates.last;
  }

  String get rangeLabel => AppDate.rangeLabel(startDate, endDate);
}
