/// 日期口径：全链路使用本地 `YYYY-MM-DD` 字符串，不用时间戳参与日期比较（SPEC M2 2.4）。
abstract final class AppDate {
  static const List<String> _weekdays = <String>[
    '星期一',
    '星期二',
    '星期三',
    '星期四',
    '星期五',
    '星期六',
    '星期日',
  ];

  /// 本地日期 → `YYYY-MM-DD`。
  static String iso(DateTime date) {
    final String month = date.month.toString().padLeft(2, '0');
    final String day = date.day.toString().padLeft(2, '0');
    return '${date.year.toString().padLeft(4, '0')}-$month-$day';
  }

  /// 今天的本地日期字符串。
  static String today() => iso(DateTime.now());

  static DateTime? parse(String value) {
    final DateTime? parsed = DateTime.tryParse(value);
    if (parsed == null) {
      return null;
    }
    return DateTime(parsed.year, parsed.month, parsed.day);
  }

  /// `YYYY-MM-DD` → `M月D日`。
  static String monthDay(String value) {
    final DateTime? date = parse(value);
    if (date == null) {
      return value;
    }
    return '${date.month}月${date.day}日';
  }

  /// `YYYY-MM-DD` → `MM/DD`（列表内的短日期）。
  static String short(String value) {
    final DateTime? date = parse(value);
    if (date == null) {
      return value;
    }
    return '${date.month.toString().padLeft(2, '0')}/'
        '${date.day.toString().padLeft(2, '0')}';
  }

  /// 日期加减自然日：用日历字段推算，不受夏令时影响（SPEC M7 2.1）。
  static String addDays(String value, int days) {
    final DateTime? date = parse(value);
    if (date == null) {
      return value;
    }
    return iso(DateTime(date.year, date.month, date.day + days));
  }

  /// 截止日期与今天的自然日差，使用 UTC 日期计算避免时区偏移。
  static int daysBetween(String from, String to) {
    final DateTime? start = parse(from);
    final DateTime? end = parse(to);
    if (start == null || end == null) {
      return 0;
    }
    final DateTime startUtc = DateTime.utc(start.year, start.month, start.day);
    final DateTime endUtc = DateTime.utc(end.year, end.month, end.day);
    return endUtc.difference(startUtc).inDays;
  }

  /// 剩余天数文案：`还剩 N 天`，已过期显示 `已截止`。
  static String remainingLabel(String ddl, String today) {
    final int days = daysBetween(today, ddl);
    if (days < 0) {
      return '已截止';
    }
    return '还剩 $days 天';
  }

  /// 阶段日期区间：`12月18日 – 12月24日`，同一天只显示一个日期。
  static String rangeLabel(String start, String end) {
    if (start == end) {
      return monthDay(start);
    }
    return '${monthDay(start)} – ${monthDay(end)}';
  }

  /// 打卡记录分组标题：`12月17日 · 昨天`。
  static String recordGroupLabel(String date, String today) {
    if (date == today) {
      return '${monthDay(date)} · 今天';
    }
    final String? yesterday = _previousDay(today);
    if (date == yesterday) {
      return '${monthDay(date)} · 昨天';
    }
    final DateTime? parsed = parse(date);
    if (parsed == null) {
      return monthDay(date);
    }
    return '${monthDay(date)} · ${_weekdays[parsed.weekday - 1]}';
  }

  static String? _previousDay(String date) {
    final DateTime? parsed = parse(date);
    if (parsed == null) {
      return null;
    }
    return iso(parsed.subtract(const Duration(days: 1)));
  }
}

/// 本地日期文案：`M月D日 · 星期X`（兼容 M1 首页调用）。
String formatHomeDate(DateTime date) {
  const List<String> weekdays = <String>[
    '星期一',
    '星期二',
    '星期三',
    '星期四',
    '星期五',
    '星期六',
    '星期日',
  ];
  return '${date.month}月${date.day}日 · ${weekdays[date.weekday - 1]}';
}
