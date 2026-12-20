import '../../plan/domain/checkin_status.dart';
import '../../plan/domain/plan_models.dart';

/// 提醒文案与触发时刻的唯一计算口径（SPEC M5 2.3、4）：
/// 任务来源与首页今日任务完全一致，不另建查询。
abstract final class ReminderRules {
  static const String title = '喵途';
  static const String emptyTodayBody = '今天还没有任务，去看看计划吧';

  static String pendingBody(int count) => '今天还有 $count 个任务没完成';

  /// 触发时的正文：当天全部完成返回 null，表示放弃本次通知。
  /// N 为 today done 以外的任务数（partial 与 pending 都算未完成）。
  static String? bodyFor(List<PlanTaskEntry> tasks) {
    if (tasks.isEmpty) {
      return emptyTodayBody;
    }
    final int unfinished = tasks
        .where((PlanTaskEntry task) => task.status != CheckinStatus.done)
        .length;
    return unfinished == 0 ? null : pendingBody(unfinished);
  }

  /// 下一次触发点：今天的时间点还没到就今天，否则明天；全按本地时间算，
  /// 不使用硬编码时区偏移（SPEC M5 4）。
  static DateTime nextOccurrence(DateTime now, int minutes) {
    final DateTime today = DateTime(
      now.year,
      now.month,
      now.day,
      minutes ~/ 60,
      minutes % 60,
    );
    if (today.isAfter(now)) {
      return today;
    }
    return DateTime(now.year, now.month, now.day + 1, minutes ~/ 60, minutes % 60);
  }

  /// 展示用 HH:mm。
  static String formatMinutes(int minutes) {
    final String hour = (minutes ~/ 60).toString().padLeft(2, '0');
    final String minute = (minutes % 60).toString().padLeft(2, '0');
    return '$hour:$minute';
  }
}
