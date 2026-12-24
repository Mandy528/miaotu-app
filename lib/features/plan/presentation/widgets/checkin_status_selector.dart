import 'package:material_ui/material_ui.dart';

import '../../../../core/ui/app_motion.dart';
import '../../../../core/ui/design_tokens.dart';
import '../../domain/checkin_status.dart';

/// P-01 首页任务卡的三态按钮：当前态高亮，点击即写库。
class CheckinStatusSelector extends StatelessWidget {
  const CheckinStatusSelector({
    super.key,
    required this.taskId,
    required this.status,
    required this.onChanged,
  });

  final int taskId;
  final CheckinStatus status;
  final ValueChanged<CheckinStatus> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        for (final CheckinStatus value in CheckinStatus.values)
          Padding(
            padding: EdgeInsets.only(
              right: value == CheckinStatus.done ? 0 : 8,
            ),
            child: _StatusButton(
              taskId: taskId,
              value: value,
              selected: value == status,
              onTap: () => onChanged(value),
            ),
          ),
      ],
    );
  }
}

class _StatusButton extends StatelessWidget {
  const _StatusButton({
    required this.taskId,
    required this.value,
    required this.selected,
    required this.onTap,
  });

  final int taskId;
  final CheckinStatus value;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (
      Color background,
      Color foreground,
      Color border,
      FontWeight weight,
    ) = _colors();

    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        key: ValueKey<String>('checkin-$taskId-${value.dbValue}'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          height: 32,
          duration: AppMotion.oneShot(context, AppMotion.checkinFill),
          curve: AppMotion.enterCurve,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(AppRadius.control),
            border: Border.all(color: border),
          ),
          child: AnimatedDefaultTextStyle(
            duration: AppMotion.oneShot(context, AppMotion.checkinFill),
            style: AppTextStyles.auxiliary.copyWith(
              color: foreground,
              fontWeight: weight,
            ),
            child: Text(value.label),
          ),
        ),
      ),
    );
  }

  (Color, Color, Color, FontWeight) _colors() {
    if (!selected) {
      return (
        AppColors.bg,
        AppColors.textSecondary,
        AppColors.divider,
        FontWeight.w400,
      );
    }
    return switch (value) {
      CheckinStatus.pending => (
        AppColors.bgGroup,
        AppColors.textTertiary,
        AppColors.divider,
        FontWeight.w400,
      ),
      CheckinStatus.partial => (
        AppColors.primarySoft,
        AppColors.primaryDeep,
        AppColors.primary,
        FontWeight.w500,
      ),
      CheckinStatus.done => (
        AppColors.primary,
        AppColors.textPrimary,
        AppColors.primary,
        FontWeight.w500,
      ),
    };
  }
}
