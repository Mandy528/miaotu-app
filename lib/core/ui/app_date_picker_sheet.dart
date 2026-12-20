import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../utils/date_format.dart';
import 'design_tokens.dart';

/// 打开底部日历弹层，返回选中的 `YYYY-MM-DD`；取消返回 null。
Future<String?> showAppDatePicker(
  BuildContext context, {
  required String initialDate,
  String title = '选择日期',
}) {
  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: Colors.transparent,
    // 小屏上日历也不截断：按内容撑高，超过可用高度时内部滚动。
    isScrollControlled: true,
    builder: (BuildContext context) {
      return _AppDatePickerSheet(initialDate: initialDate, title: title);
    },
  );
}

/// DESIGN.md 6.3 / 6.10 日期选择：底部弹层 + 白色圆角 20 + 顶部把手，
/// 选中日 primary 圆形底、今天 primary-deep 描边。不使用系统日期选择器。
class _AppDatePickerSheet extends StatefulWidget {
  const _AppDatePickerSheet({required this.initialDate, required this.title});

  final String initialDate;
  final String title;

  @override
  State<_AppDatePickerSheet> createState() => _AppDatePickerSheetState();
}

class _AppDatePickerSheetState extends State<_AppDatePickerSheet> {
  static const List<String> _weekdays = <String>[
    '一',
    '二',
    '三',
    '四',
    '五',
    '六',
    '日',
  ];

  late final String _today = AppDate.today();
  late DateTime _month;
  late String _selected;

  @override
  void initState() {
    super.initState();
    _selected = widget.initialDate;
    final DateTime parsed = AppDate.parse(widget.initialDate) ?? DateTime.now();
    _month = DateTime(parsed.year, parsed.month);
  }

  void _changeMonth(int delta) {
    setState(() {
      _month = DateTime(_month.year, _month.month + delta);
    });
  }

  @override
  Widget build(BuildContext context) {
    final double safeBottom = MediaQuery.paddingOf(context).bottom;
    final int daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    final int leadingBlanks =
        DateTime(_month.year, _month.month, 1).weekday - 1;
    final int cellCount = leadingBlanks + daysInMonth;
    final int rows = (cellCount / 7).ceil();

    return Container(
      padding: EdgeInsets.only(bottom: safeBottom),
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
                  key: const ValueKey<String>('date-picker-prev'),
                  icon: LucideIcons.chevronLeft,
                  semanticsLabel: '上个月',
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
                  key: const ValueKey<String>('date-picker-next'),
                  icon: LucideIcons.chevronRight,
                  semanticsLabel: '下个月',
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
            const SizedBox(height: 8),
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
    final bool selected = iso == _selected;
    final bool isToday = iso == _today;

    return SizedBox(
      height: 44,
      child: Center(
        child: Semantics(
          button: true,
          selected: selected,
          child: GestureDetector(
            key: ValueKey<String>('date-picker-day-$iso'),
            behavior: HitTestBehavior.opaque,
            onTap: () => Navigator.of(context).pop(iso),
            child: Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? AppColors.primary : null,
                shape: BoxShape.circle,
                border: isToday && !selected
                    ? Border.all(color: AppColors.primaryDeep)
                    : null,
              ),
              child: Text(
                '$index',
                style: AppTextStyles.body.copyWith(
                  fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
                ),
              ),
            ),
          ),
        ),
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
  });

  final IconData icon;
  final String semanticsLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticsLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: 48,
          height: 40,
          child: Center(
            child: Icon(icon, size: 20, color: AppColors.textSecondary),
          ),
        ),
      ),
    );
  }
}
