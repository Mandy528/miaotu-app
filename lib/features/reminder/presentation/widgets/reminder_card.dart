import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/ui/app_card.dart';
import '../../../../core/ui/app_switch.dart';
import '../../../../core/ui/app_time_picker_sheet.dart';
import '../../../../core/ui/design_tokens.dart';
import '../../application/reminder_controller.dart';
import '../../domain/reminder_rules.dart';
import 'reminder_permission_sheet.dart';

/// P-13 我的 · 学习提醒卡片（SPEC M5 2.1、DESIGN.md 6.18）：
/// 每日提醒开关 + 提醒时间行，系统通知被全局关闭时只用次要说明提示。
class ReminderCard extends ConsumerWidget {
  const ReminderCard({super.key});

  Future<void> _toggle(
    BuildContext context,
    WidgetRef ref,
    bool value,
  ) async {
    final ReminderController controller = ref.read(
      reminderControllerProvider.notifier,
    );
    final ReminderToggleOutcome outcome = await controller.setEnabled(value);
    if (!context.mounted) {
      return;
    }
    if (outcome == ReminderToggleOutcome.denied) {
      await showReminderPermissionSheet(
        context,
        onOpenSettings: controller.openSystemSettings,
      );
    }
  }

  Future<void> _pickTime(
    BuildContext context,
    WidgetRef ref,
    int currentMinutes,
  ) async {
    final int? minutes = await showAppTimePicker(
      context,
      initialMinutes: currentMinutes,
    );
    if (minutes == null || !context.mounted) {
      return;
    }
    await ref.read(reminderControllerProvider.notifier).setMinutes(minutes);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ReminderState state = ref.watch(reminderControllerProvider);

    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const Padding(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.page,
              AppSpacing.page,
              AppSpacing.page,
              0,
            ),
            child: Text('学习提醒', style: AppTextStyles.navEmphasis),
          ),
          SizedBox(
            height: 56,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
              child: Row(
                children: <Widget>[
                  const Expanded(
                    child: Text('每日提醒', style: AppTextStyles.body),
                  ),
                  AppSwitch(
                    key: const ValueKey<String>('reminder-switch'),
                    value: state.enabled,
                    semanticsLabel: '每日提醒',
                    onChanged: (bool value) => _toggle(context, ref, value),
                  ),
                ],
              ),
            ),
          ),
          if (state.systemNotificationsOff)
            const Padding(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.page,
                0,
                AppSpacing.page,
                12,
              ),
              child: Text(
                '系统通知已关闭',
                style: AppTextStyles.auxiliaryTertiary,
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(left: AppSpacing.page),
            child: Container(height: 1, color: AppColors.divider),
          ),
          Semantics(
            button: true,
            child: GestureDetector(
              key: const ValueKey<String>('reminder-time-row'),
              behavior: HitTestBehavior.opaque,
              onTap: () => _pickTime(context, ref, state.minutes),
              child: SizedBox(
                height: 56,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.page,
                  ),
                  child: Row(
                    children: <Widget>[
                      const Expanded(
                        child: Text('提醒时间', style: AppTextStyles.body),
                      ),
                      Text(
                        ReminderRules.formatMinutes(state.minutes),
                        key: const ValueKey<String>('reminder-time-value'),
                        style: AppTextStyles.body.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Icon(
                        LucideIcons.chevronRight,
                        size: 20,
                        color: AppColors.textTertiary,
                      ),
                    ],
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
