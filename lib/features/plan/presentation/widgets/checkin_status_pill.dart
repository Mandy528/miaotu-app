import 'package:material_ui/material_ui.dart';

import '../../../../core/ui/design_tokens.dart';
import '../../domain/checkin_status.dart';

/// P-12 打卡记录的状态胶囊：按已确认原型使用主色浅底蓝色系、全圆角。
class CheckinStatusPill extends StatelessWidget {
  const CheckinStatusPill({super.key, required this.status});

  final CheckinStatus status;

  @override
  Widget build(BuildContext context) {
    final bool noRecord = status == CheckinStatus.pending;
    final Color background = switch (status) {
      CheckinStatus.done => AppColors.primarySoft,
      CheckinStatus.partial => AppColors.bgGroup,
      CheckinStatus.pending => AppColors.bg,
    };
    final Color foreground = switch (status) {
      CheckinStatus.done => AppColors.primaryDeep,
      CheckinStatus.partial => AppColors.textSecondary,
      CheckinStatus.pending => AppColors.textTertiary,
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
        border: noRecord ? Border.all(color: AppColors.divider) : null,
      ),
      child: Text(
        status.label,
        style: AppTextStyles.auxiliary.copyWith(color: foreground),
      ),
    );
  }
}
