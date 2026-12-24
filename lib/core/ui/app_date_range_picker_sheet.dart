import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../utils/date_format.dart';
import 'app_motion.dart';
import 'app_primary_button.dart';
import 'design_tokens.dart';

/// 一次选定的计划周期：只在输入层使用，落库仍只取 [end]（SPEC M10 2.1）。
@immutable
class AppDateRange {
  const AppDateRange({required this.start, required this.end});

  final String start;
  final String end;

  /// 已选天数：与「已选 N 天」同一口径，今天至 30 天后为 30 天。
  int get days => AppDate.daysBetween(start, end);

  /// 区间行展示：`2026/12/24 – 2027/01/23`（DESIGN.md 6.20）。
  String get label => '${_slash(start)} – ${_slash(end)}';

  static String _slash(String value) => value.replaceAll('-', '/');
}

/// 打开区间日历弹层，返回起点与终点；取消返回 null。
/// 默认今天至 30 天后，可选范围今天起 1–180 天（SPEC M10 2.1）。
Future<AppDateRange?> showAppDateRangePicker(
  BuildContext context, {
  required AppDateRange initial,
  String title = '计划周期',
}) {
  return showModalBottomSheet<AppDateRange>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (BuildContext sheetContext) =>
        _AppDateRangePickerSheet(initial: initial, title: title),
  );
}

/// DESIGN.md 6.20 区间日历：起点实心圆、终点描边圆、中间浅蓝带，
/// 底部「已选 N 天」+ 说明 + 主按钮「确定」。
class _AppDateRangePickerSheet extends StatefulWidget {
  const _AppDateRangePickerSheet({required this.initial, required this.title});

  final AppDateRange initial;
  final String title;

  @override
  State<_AppDateRangePickerSheet> createState() =>
      _AppDateRangePickerSheetState();
}

class _AppDateRangePickerSheetState extends State<_AppDateRangePickerSheet> {
  static const List<String> _weekdays = <String>[
    '一',
    '二',
    '三',
    '四',
    '五',
    '六',
    '日',
  ];

  /// 可选跨度上限（SPEC M10 2.1）。
  static const int _maxSpanDays = 180;

  late final String _today = AppDate.today();
  late final String _lastSelectable = AppDate.addDays(_today, _maxSpanDays);
  late DateTime _month;
  String? _start;
  String? _end;

  @override
  void initState() {
    super.initState();
    _start = widget.initial.start;
    _end = widget.initial.end;
    final DateTime parsed = AppDate.parse(_start!) ?? DateTime.now();
    _month = DateTime(parsed.year, parsed.month);
  }

  bool _selectable(String date) {
    return date.compareTo(_today) >= 0 && date.compareTo(_lastSelectable) <= 0;
  }

  bool _withinMonthRange(DateTime month) {
    final String monthStart = AppDate.iso(DateTime(month.year, month.month));
    final String monthEnd = AppDate.iso(DateTime(month.year, month.month + 1, 0));
    return monthEnd.compareTo(_today) >= 0 &&
        monthStart.compareTo(_lastSelectable) <= 0;
  }

  void _changeMonth(int delta) {
    final DateTime target = DateTime(_month.year, _month.month + delta);
    if (!_withinMonthRange(target)) {
      return;
    }
    setState(() => _month = target);
  }

  /// 先点的为起点，再点终点；起止都已选时下一次点击重新开始一段区间。
  void _selectDay(String date) {
    setState(() {
      final String? start = _start;
      if (start == null || _end != null) {
        _start = date;
        _end = null;
        return;
      }
      if (date.compareTo(start) < 0) {
        _start = date;
        return;
      }
      if (AppDate.daysBetween(start, date) > _maxSpanDays) {
        return;
      }
      _end = date;
    });
  }

  int? get _days {
    final String? start = _start;
    final String? end = _end;
    if (start == null || end == null) {
      return null;
    }
    final int days = AppDate.daysBetween(start, end);
    return days >= 1 && days <= _maxSpanDays ? days : null;
  }

  @override
  Widget build(BuildContext context) {
    final double safeBottom = MediaQuery.paddingOf(context).bottom;
    final int daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    final int leadingBlanks = DateTime(_month.year, _month.month, 1).weekday - 1;
    final int rows = ((leadingBlanks + daysInMonth) / 7).ceil();
    final int? days = _days;

    return Container(
      padding: EdgeInsets.only(bottom: safeBottom + 16),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.9,
      ),
      decoration: const BoxDecoration(
        color: AppColors.bg,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadius.sheetTop),
        ),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const SizedBox(height: 8),
            Container(
              width: 32,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.divider,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 12),
            Text(widget.title, style: AppTextStyles.navEmphasis),
            const SizedBox(height: 4),
            Row(
              children: <Widget>[
                _MonthChevron(
                  key: const ValueKey<String>('range-picker-prev'),
                  icon: LucideIcons.chevronLeft,
                  semanticsLabel: '上个月',
                  enabled: _withinMonthRange(
                    DateTime(_month.year, _month.month - 1),
                  ),
                  onTap: () => _changeMonth(-1),
                ),
                Expanded(
                  child: Center(
                    child: Text(
                      '${_month.year}年${_month.month}月',
                      style: AppTextStyles.bodyMedium,
                    ),
                  ),
                ),
                _MonthChevron(
                  key: const ValueKey<String>('range-picker-next'),
                  icon: LucideIcons.chevronRight,
                  semanticsLabel: '下个月',
                  enabled: _withinMonthRange(
                    DateTime(_month.year, _month.month + 1),
                  ),
                  onTap: () => _changeMonth(1),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
              child: Row(
                children: <Widget>[
                  for (final String weekday in _weekdays)
                    Expanded(
                      child: Center(
                        child: Text(
                          weekday,
                          style: AppTextStyles.caption.copyWith(
                            color: AppColors.textTertiary,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            for (int row = 0; row < rows; row++)
              Row(
                children: <Widget>[
                  for (int column = 0; column < 7; column++)
                    Expanded(
                      child: _dayCell(
                        index: row * 7 + column - leadingBlanks + 1,
                        daysInMonth: daysInMonth,
                      ),
                    ),
                ],
              ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
              child: Row(
                children: <Widget>[
                  Container(
                    key: const ValueKey<String>('range-picker-days'),
                    height: 32,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.surfaceTint,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Text(
                      days == null ? '已选 0 天' : '已选 $days 天',
                      style: AppTextStyles.auxiliary.copyWith(
                        color: days == null
                            ? AppColors.textTertiary
                            : AppColors.primaryDeep,
                      ),
                    ),
                  ),
                  const Spacer(),
                  const Text('起止可分别点选', style: AppTextStyles.auxiliaryTertiary),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
              child: AppPrimaryButton(
                key: const ValueKey<String>('range-picker-confirm'),
                label: '确定',
                expand: true,
                enabled: days != null,
                onPressed: () => Navigator.of(context).pop(
                  AppDateRange(start: _start!, end: _end!),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dayCell({required int index, required int daysInMonth}) {
    if (index < 1 || index > daysInMonth) {
      return const SizedBox(height: 44);
    }
    final String iso = AppDate.iso(DateTime(_month.year, _month.month, index));
    final bool selectable = _selectable(iso);
    final bool isStart = iso == _start;
    final bool isEnd = iso == _end;
    final String? start = _start;
    final String? end = _end;
    final bool inRange =
        start != null &&
        end != null &&
        iso.compareTo(start) > 0 &&
        iso.compareTo(end) < 0;
    final bool bandStart = start != null && end != null && iso == start;
    final bool bandEnd = start != null && end != null && iso == end;

    final BorderRadius bandRadius = BorderRadius.horizontal(
      left: Radius.circular(bandStart ? 20 : 0),
      right: Radius.circular(bandEnd ? 20 : 0),
    );

    return SizedBox(
      height: 44,
      child: Stack(
        children: <Widget>[
          if (inRange || bandStart || bandEnd)
            Positioned.fill(
              child: AnimatedContainer(
                duration: AppMotion.oneShot(context, AppMotion.rangeBand),
                curve: AppMotion.enterCurve,
                decoration: BoxDecoration(
                  color: AppColors.bgSelected,
                  borderRadius: bandRadius,
                ),
              ),
            ),
          Center(
            child: Semantics(
              button: true,
              enabled: selectable,
              selected: isStart || isEnd,
              child: GestureDetector(
                key: ValueKey<String>('range-picker-day-$iso'),
                behavior: HitTestBehavior.opaque,
                onTap: selectable ? () => _selectDay(iso) : null,
                child: Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: isStart || isEnd ? AppColors.primaryDeep : null,
                    shape: BoxShape.circle,
                    border: isEnd && !isStart
                        ? Border.all(color: AppColors.primaryDeep, width: 2)
                        : null,
                  ),
                  child: Text(
                    '$index',
                    style: selectable
                        ? AppTextStyles.body.copyWith(
                            color: isStart
                                ? AppColors.bg
                                : AppColors.textPrimary,
                            fontWeight: isStart || isEnd
                                ? FontWeight.w500
                                : FontWeight.w400,
                          )
                        : AppTextStyles.auxiliary.copyWith(
                            color: AppColors.textTertiary,
                          ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MonthChevron extends StatelessWidget {
  const _MonthChevron({
    super.key,
    required this.icon,
    required this.semanticsLabel,
    required this.onTap,
    this.enabled = true,
  });

  final IconData icon;
  final String semanticsLabel;
  final VoidCallback onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: enabled,
      label: semanticsLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? onTap : null,
        child: SizedBox(
          width: 48,
          height: 40,
          child: Center(
            child: Icon(
              icon,
              size: 20,
              color: enabled ? AppColors.textSecondary : AppColors.textTertiary,
            ),
          ),
        ),
      ),
    );
  }
}
