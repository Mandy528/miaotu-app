/// 本地日期文案：`M月D日 · 星期X`（SPEC 5.2）。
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
