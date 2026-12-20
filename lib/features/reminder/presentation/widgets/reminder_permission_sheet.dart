import 'package:material_ui/material_ui.dart';

import '../../../../core/ui/app_primary_button.dart';
import '../../../../core/ui/design_tokens.dart';

/// 权限被拒时的引导层（DESIGN.md 6.18、SPEC M5 2.4）：
/// 一句说明 +「去系统设置」主按钮 +「暂不开启」文字按钮。
Future<void> showReminderPermissionSheet(
  BuildContext context, {
  required Future<void> Function() onOpenSettings,
}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (BuildContext sheetContext) {
      return _ReminderPermissionSheet(
        onOpenSettings: () async {
          Navigator.of(sheetContext).pop();
          await onOpenSettings();
        },
        onDismiss: () => Navigator.of(sheetContext).pop(),
      );
    },
  );
}

class _ReminderPermissionSheet extends StatelessWidget {
  const _ReminderPermissionSheet({
    required this.onOpenSettings,
    required this.onDismiss,
  });

  final Future<void> Function() onOpenSettings;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final double safeBottom = MediaQuery.paddingOf(context).bottom;

    return Container(
      padding: EdgeInsets.only(bottom: safeBottom + 24),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.7,
      ),
      decoration: const BoxDecoration(
        color: AppColors.bg,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadius.sheetTop),
        ),
      ),
      child: SingleChildScrollView(
        child: Column(
          key: const ValueKey<String>('reminder-permission-sheet'),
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
            const Text('需要通知权限', style: AppTextStyles.navEmphasis),
            const SizedBox(height: 8),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: AppSpacing.page),
              child: Text(
                '系统尚未允许喵途发送通知；若已允许仍收不到提醒，可能是系统限制了喵途的后台活动，可在系统设置中放开。',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w400,
                  height: 1.5,
                  letterSpacing: 0,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
              child: AppPrimaryButton(
                key: const ValueKey<String>('reminder-permission-settings'),
                label: '去系统设置',
                expand: true,
                onPressed: onOpenSettings,
              ),
            ),
            const SizedBox(height: 8),
            Semantics(
              button: true,
              child: GestureDetector(
                key: const ValueKey<String>('reminder-permission-dismiss'),
                behavior: HitTestBehavior.opaque,
                onTap: onDismiss,
                child: SizedBox(
                  height: 48,
                  child: Center(
                    child: Text(
                      '暂不开启',
                      style: AppTextStyles.bodyMedium.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
