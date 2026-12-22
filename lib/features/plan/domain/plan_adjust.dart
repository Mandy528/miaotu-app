import 'package:flutter/foundation.dart';

import '../../../core/utils/date_format.dart';
import 'checkin_status.dart';
import 'plan_models.dart';

/// 一次调整（改期 / 编辑 / 新增 / 删除 / 重排）的结果。
/// 失败原因由服务层给出，页面只负责提示，不能靠隐藏入口绕过（SPEC M7 4）。
enum PlanAdjustOutcome {
  done,

  /// 已打卡任务被锁定：必须先在当天取消打卡。
  locked,

  /// 计划截止日已过，不再重排。
  expired,

  /// 输入不合法（标题为空、日期超出今天~截止日）。
  invalid,

  failed,
}

/// 调整相关文案：页面与服务层共用一套，避免两处各写一句。
abstract final class PlanAdjustCopy {
  static const String locked = '请先取消当天打卡';
  static const String expired = '计划已过期，请重新生成';
  static const String invalidTitle = '请输入任务标题';
  static const String invalidDate = '只能选今天到截止日之间的日期';
  static const String failed = '调整失败，请重试';
  static const String reordered = '已按完成情况重排';
  static const String noChange = '没有需要调整的任务';
  static const String added = '任务已添加';
  static const String saved = '已保存';

  /// 详情页顶部状态行。
  static const String reorderedNotice = '今天已按完成情况重排';
  static const String expiredNotice = '计划已过期，请重新生成';

  /// 越界任务被夹到截止日的提示（SPEC M7 2.7）。
  static String clampedNotice(int count) => '$count 项任务已移到截止日';
}

/// 一条需要写回的日期变更（只包含日期真的变了的任务）。
@immutable
class PlanTaskDateChange {
  const PlanTaskDateChange({
    required this.id,
    required this.date,
    required this.phase,
  });

  final int id;
  final String date;
  final String? phase;
}

/// 自动重排的纯计算结果：不改数据，只算出「哪些任务要落到哪天」。
@immutable
class PlanReorderResult {
  const PlanReorderResult({
    required this.changes,
    this.expired = false,
    this.poolSize = 0,
    this.clampedCount = 0,
  });

  final List<PlanTaskDateChange> changes;
  final bool expired;
  final int poolSize;

  /// 日期晚于截止日、被夹到截止日的任务数（SPEC M7 2.7）。
  final int clampedCount;

  bool get changed => changes.isNotEmpty;

  static const PlanReorderResult none = PlanReorderResult(
    changes: <PlanTaskDateChange>[],
  );
}

/// 自动重排（SPEC M7 2.1）：
/// - 待排池 = 今天及以前未完成（pending / partial）的任务，已打卡不参与；
/// - 按原日期升序、同日按任务 id 升序，保持相对顺序；
/// - 在「今天 ~ 截止日」之间均摊，除不尽时靠前日期多一条；
/// - 日期晚于截止日的未打卡任务夹到截止日、任务保留（SPEC M7 2.7）；
/// - 日期没变的任务不写库。
PlanReorderResult computeReorder({
  required ActivePlan plan,
  required String today,
}) {
  if (plan.ddl.compareTo(today) < 0) {
    return const PlanReorderResult(
      changes: <PlanTaskDateChange>[],
      expired: true,
    );
  }
  // 阶段区间取调整前的快照：阶段归属只由日期推导，不保留「原阶段」。
  final List<PlanPhaseRange> ranges = plan.phaseRanges();

  // 越界修复优先：已打卡任务不动，避免打卡记录与任务日期脱钩。
  final List<PlanTaskEntry> beyond = plan.tasks
      .where(
        (PlanTaskEntry task) =>
            task.date.compareTo(plan.ddl) > 0 &&
            task.status != CheckinStatus.done,
      )
      .toList()
    ..sort((PlanTaskEntry a, PlanTaskEntry b) {
      final int byDate = a.date.compareTo(b.date);
      return byDate != 0 ? byDate : a.id.compareTo(b.id);
    });
  final List<PlanTaskDateChange> changes = <PlanTaskDateChange>[
    for (final PlanTaskEntry task in beyond)
      PlanTaskDateChange(
        id: task.id,
        date: plan.ddl,
        phase: phaseNameForDate(ranges, plan.ddl),
      ),
  ];

  final List<PlanTaskEntry> pool = plan.tasks
      .where(
        (PlanTaskEntry task) =>
            task.date.compareTo(today) <= 0 &&
            task.status != CheckinStatus.done,
      )
      .toList()
    ..sort((PlanTaskEntry a, PlanTaskEntry b) {
      final int byDate = a.date.compareTo(b.date);
      return byDate != 0 ? byDate : a.id.compareTo(b.id);
    });
  if (pool.isEmpty) {
    return PlanReorderResult(
      changes: changes,
      clampedCount: beyond.length,
    );
  }

  final int days = AppDate.daysBetween(today, plan.ddl) + 1;
  final int base = pool.length ~/ days;
  final int extra = pool.length % days;

  int cursor = 0;
  for (int day = 0; day < days && cursor < pool.length; day++) {
    final String date = AppDate.addDays(today, day);
    final int count = base + (day < extra ? 1 : 0);
    for (int index = 0; index < count && cursor < pool.length; index++) {
      final PlanTaskEntry task = pool[cursor];
      cursor += 1;
      if (task.date == date) {
        continue;
      }
      changes.add(
        PlanTaskDateChange(
          id: task.id,
          date: date,
          phase: phaseNameForDate(ranges, date),
        ),
      );
    }
  }
  return PlanReorderResult(
    changes: changes,
    poolSize: pool.length,
    clampedCount: beyond.length,
  );
}

/// 按日期推导阶段名：日期不在任何区间内时归入日期最接近的阶段，
/// 完全晚于全部阶段时归最后一个阶段（SPEC M7 2.7）。
String? phaseNameForDate(List<PlanPhaseRange> ranges, String date) {
  if (ranges.isEmpty) {
    return null;
  }
  PlanPhaseRange nearest = ranges.first;
  int nearestDistance = _distanceTo(nearest, date);
  for (final PlanPhaseRange range in ranges.skip(1)) {
    final int distance = _distanceTo(range, date);
    if (distance < nearestDistance) {
      nearest = range;
      nearestDistance = distance;
    }
  }
  return nearest.name;
}

int _distanceTo(PlanPhaseRange range, String date) {
  if (date.compareTo(range.start) < 0) {
    return AppDate.daysBetween(date, range.start);
  }
  if (date.compareTo(range.end) > 0) {
    return AppDate.daysBetween(range.end, date);
  }
  return 0;
}
