import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/ui/app_card.dart';
import '../../../core/ui/app_text_button.dart';
import '../../../core/ui/app_top_nav.dart';
import '../../../core/ui/design_tokens.dart';
import '../../../core/utils/date_format.dart';
import '../application/plan_controller.dart';
import '../domain/checkin_status.dart';
import '../domain/plan_models.dart';

/// P-11 计划详情：只读阶段列表 + 右上「重新生成」。
class PlanDetailPage extends ConsumerWidget {
  const PlanDetailPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final PlanState state = ref.watch(planControllerProvider);
    final ActivePlan? plan = state.plan;
    final List<PlanPhaseGroup> phases =
        plan?.phaseGroups() ?? <PlanPhaseGroup>[];

    return Scaffold(
      backgroundColor: AppColors.bgGroup,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: <Widget>[
            AppTopNav(
              title: '计划详情',
              onBack: () =>
                  context.canPop() ? context.pop() : context.go('/plan'),
              trailing: AppTextButton(
                label: '重新生成',
                fontSize: 13,
                onPressed: () => context.go('/plan/new'),
              ),
            ),
            Expanded(
              child: plan == null
                  ? const SizedBox.shrink()
                  : ListView(
                      padding: const EdgeInsets.all(AppSpacing.page),
                      children: <Widget>[
                        Text(plan.examContent, style: AppTextStyles.cardTitle),
                        const SizedBox(height: 4),
                        Text(
                          '${AppDate.monthDay(plan.ddl)} 截止 · '
                          '${plan.totalCount} 项任务',
                          style: AppTextStyles.auxiliary,
                        ),
                        const SizedBox(height: AppSpacing.page),
                        for (
                          int index = 0;
                          index < phases.length;
                          index++
                        ) ...<Widget>[
                          _DetailPhaseCard(
                            group: phases[index],
                            phaseNumber: index + 1,
                          ),
                          const SizedBox(height: 12),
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

class _DetailPhaseCard extends StatelessWidget {
  const _DetailPhaseCard({required this.group, required this.phaseNumber});

  final PlanPhaseGroup group;
  final int phaseNumber;

  @override
  Widget build(BuildContext context) {
    final String title = group.name.isEmpty
        ? '第 $phaseNumber 阶段'
        : '第 $phaseNumber 阶段 · ${group.name}';

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(title, style: AppTextStyles.navEmphasis),
          const SizedBox(height: 4),
          Text(group.rangeLabel, style: AppTextStyles.auxiliaryTertiary),
          const SizedBox(height: 12),
          for (int index = 0; index < group.tasks.length; index++)
            _ReadonlyTaskRow(task: group.tasks[index], showDivider: true),
        ],
      ),
    );
  }
}

class _ReadonlyTaskRow extends StatelessWidget {
  const _ReadonlyTaskRow({required this.task, required this.showDivider});

  final PlanTaskEntry task;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        if (showDivider) Container(height: 1, color: AppColors.divider),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: <Widget>[
              Text(
                AppDate.short(task.date),
                style: AppTextStyles.auxiliaryTertiary,
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(task.title, style: AppTextStyles.body)),
              if (task.hasRecord) ...<Widget>[
                const SizedBox(width: 12),
                Text(
                  task.status.label,
                  style: AppTextStyles.auxiliary.copyWith(
                    color: _statusColor(task.status),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  static Color _statusColor(CheckinStatus status) {
    return switch (status) {
      CheckinStatus.done => AppColors.primaryDeep,
      CheckinStatus.partial => AppColors.textSecondary,
      CheckinStatus.pending => AppColors.textTertiary,
    };
  }
}
