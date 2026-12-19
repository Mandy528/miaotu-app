import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/ui/app_card.dart';
import '../../../core/ui/app_progress_bar.dart';
import '../../../core/ui/app_top_nav.dart';
import '../../../core/ui/design_tokens.dart';
import '../../../core/utils/date_format.dart';
import '../application/plan_controller.dart';
import '../domain/checkin_status.dart';
import '../domain/plan_models.dart';
import 'widgets/checkin_status_pill.dart';

/// P-12 打卡记录：累计完成 + 按日期倒序分组；整行可点改三态（含补卡）。
class CheckinRecordsPage extends ConsumerWidget {
  const CheckinRecordsPage({super.key});

  Future<void> _pickStatus(
    BuildContext context,
    WidgetRef ref,
    PlanTaskEntry task,
  ) async {
    final CheckinStatus? selected = await showModalBottomSheet<CheckinStatus>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (BuildContext context) => _StatusSheet(task: task),
    );
    if (selected == null || !context.mounted) {
      return;
    }
    await ref
        .read(planControllerProvider.notifier)
        .setCheckin(task: task, status: selected);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final PlanState state = ref.watch(planControllerProvider);
    final ActivePlan? plan = state.plan;
    final List<PlanDateGroup> groups =
        plan?.recordGroups(today: state.today) ?? <PlanDateGroup>[];

    return Scaffold(
      backgroundColor: AppColors.bgGroup,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: <Widget>[
            AppTopNav(
              title: '打卡记录',
              onBack: () =>
                  context.canPop() ? context.pop() : context.go('/plan'),
            ),
            Expanded(
              child: plan == null
                  ? const SizedBox.shrink()
                  : ListView(
                      padding: const EdgeInsets.all(AppSpacing.page),
                      children: <Widget>[
                        _CumulativeCard(plan: plan),
                        const SizedBox(height: 20),
                        for (final PlanDateGroup group in groups) ...<Widget>[
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Text(
                              AppDate.recordGroupLabel(group.date, state.today),
                              style: AppTextStyles.auxiliaryTertiary,
                            ),
                          ),
                          AppCard(
                            padding: EdgeInsets.zero,
                            child: Column(
                              children: <Widget>[
                                for (
                                  int index = 0;
                                  index < group.tasks.length;
                                  index++
                                )
                                  _RecordRow(
                                    task: group.tasks[index],
                                    showDivider: index > 0,
                                    onTap: () => _pickStatus(
                                      context,
                                      ref,
                                      group.tasks[index],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 20),
                        ],
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CumulativeCard extends StatelessWidget {
  const _CumulativeCard({required this.plan});

  final ActivePlan plan;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('累计完成', style: AppTextStyles.auxiliary),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: <Widget>[
              Text('${plan.doneCount}', style: AppTextStyles.metric),
              const SizedBox(width: 4),
              Text('/ ${plan.totalCount} 项', style: AppTextStyles.auxiliary),
            ],
          ),
          const SizedBox(height: 8),
          AppProgressBar(value: plan.progress),
        ],
      ),
    );
  }
}

class _RecordRow extends StatelessWidget {
  const _RecordRow({
    required this.task,
    required this.showDivider,
    required this.onTap,
  });

  final PlanTaskEntry task;
  final bool showDivider;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: GestureDetector(
        key: ValueKey<String>('record-row-${task.id}'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          children: <Widget>[
            if (showDivider)
              Padding(
                padding: const EdgeInsets.only(left: AppSpacing.page),
                child: Container(height: 1, color: AppColors.divider),
              ),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.page,
                  vertical: 12,
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(task.title, style: AppTextStyles.body),
                    ),
                    const SizedBox(width: 12),
                    CheckinStatusPill(status: task.status),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusSheet extends StatelessWidget {
  const _StatusSheet({required this.task});

  final PlanTaskEntry task;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
      decoration: const BoxDecoration(
        color: AppColors.bg,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadius.sheetTop),
        ),
      ),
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
          Text('打卡状态', style: AppTextStyles.navEmphasis),
          const SizedBox(height: 8),
          for (int index = 0; index < CheckinStatus.values.length; index++)
            Semantics(
              button: true,
              selected: task.status == CheckinStatus.values[index],
              child: GestureDetector(
                key: ValueKey<String>(
                  'status-option-${task.id}-'
                  '${CheckinStatus.values[index].dbValue}',
                ),
                behavior: HitTestBehavior.opaque,
                onTap: () =>
                    Navigator.of(context).pop(CheckinStatus.values[index]),
                child: Column(
                  children: <Widget>[
                    if (index > 0)
                      Padding(
                        padding: const EdgeInsets.only(left: AppSpacing.page),
                        child: Container(height: 1, color: AppColors.divider),
                      ),
                    SizedBox(
                      height: 56,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.page,
                        ),
                        child: Row(
                          children: <Widget>[
                            Expanded(
                              child: Text(
                                CheckinStatus.values[index].label,
                                style: AppTextStyles.body,
                              ),
                            ),
                            if (task.status == CheckinStatus.values[index])
                              const Icon(
                                LucideIcons.check,
                                size: 18,
                                color: AppColors.primaryDeep,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}
