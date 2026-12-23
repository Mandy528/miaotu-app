import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/submission/submission_failure.dart';
import '../../../core/ui/app_card.dart';
import '../../../core/ui/app_ip_image.dart';
import '../../../core/ui/app_list_row.dart';
import '../../../core/ui/app_primary_button.dart';
import '../../../core/ui/app_progress_bar.dart';
import '../../../core/ui/app_text_button.dart';
import '../../../core/ui/app_top_nav.dart';
import '../../../core/ui/design_tokens.dart';
import '../../../core/utils/date_format.dart';
import '../../qa/application/qa_controller.dart';
import '../application/plan_controller.dart';
import '../domain/plan_models.dart';

/// P-07 计划首页：无计划态（空状态 + 生成计划）与有计划态（概览 + 两个入口）。
class PlanPage extends ConsumerWidget {
  const PlanPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final PlanState state = ref.watch(planControllerProvider);
    final ActivePlan? plan = state.plan;

    return SafeArea(
      bottom: false,
      child: Column(
        children: <Widget>[
          const AppTopNav(title: '计划'),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.page,
                8,
                AppSpacing.page,
                AppSpacing.section,
              ),
              children: <Widget>[
                if (state.readyNotice) ...<Widget>[
                  _PlanReadyBanner(
                    onTap: () {
                      ref
                          .read(planControllerProvider.notifier)
                          .consumeReadyNotice();
                      context.push('/plan/preview');
                    },
                  ),
                  const SizedBox(height: AppSpacing.page),
                ],
                if (plan != null) ...<Widget>[
                  _PlanOverviewCard(plan: plan, today: state.today),
                  const SizedBox(height: AppSpacing.page),
                  AppCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: <Widget>[
                        AppListRow(
                          title: '查看计划详情',
                          onTap: () => context.push('/plan/detail'),
                        ),
                        AppListRow(
                          title: '打卡记录',
                          showDivider: false,
                          onTap: () => context.push('/plan/records'),
                        ),
                      ],
                    ),
                  ),
                ] else if (!state.loading)
                  _PlanEmptyCard(
                    // 计划空态的文字入口：跳到答疑并直接开启方向对话（SPEC M9 2.1）。
                    onDirection: () => _openDirection(context, ref),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _openDirection(BuildContext context, WidgetRef ref) {
    ref.read(qaControllerProvider.notifier).enterDirection();
    context.go('/qa');
  }
}

/// 计划页顶部一次性提示：恢复网络后队列生成成功、且用户已不在生成流程内时出现。
/// 样式沿用 P-08 的浅底提示条，不新造卡片或按钮（SPEC M4 4）。
class _PlanReadyBanner extends StatelessWidget {
  const _PlanReadyBanner({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: GestureDetector(
        key: const ValueKey<String>('plan-ready-banner'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.primarySoft,
            borderRadius: BorderRadius.circular(AppRadius.control),
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  SubmissionCopy.planReady,
                  style: AppTextStyles.auxiliary.copyWith(
                    color: AppColors.primaryDeep,
                  ),
                ),
              ),
              const Icon(
                LucideIcons.chevronRight,
                size: 16,
                color: AppColors.primaryDeep,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlanEmptyCard extends StatelessWidget {
  const _PlanEmptyCard({required this.onDirection});

  final VoidCallback onDirection;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.card,
        vertical: 32,
      ),
      child: Column(
        children: <Widget>[
          const AppIpImage(variant: AppIpVariant.shoulder, size: 96),
          const SizedBox(height: AppSpacing.page),
          const Text('还没有学习计划', style: AppTextStyles.bodyMedium),
          const SizedBox(height: 8),
          const Text(
            '告诉我考什么、什么时候考，我来排计划',
            style: AppTextStyles.auxiliaryTertiary,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          AppPrimaryButton(
            label: '生成计划',
            onPressed: () => context.push('/plan/new'),
          ),
          const SizedBox(height: 8),
          AppTextButton(
            key: const ValueKey<String>('plan-direction-entry'),
            label: '不确定方向？先看看建议',
            onPressed: onDirection,
          ),
        ],
      ),
    );
  }
}

class _PlanOverviewCard extends StatelessWidget {
  const _PlanOverviewCard({required this.plan, required this.today});

  final ActivePlan plan;
  final String today;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            plan.examContent,
            style: AppTextStyles.cardTitle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          Text(
            '${AppDate.monthDay(plan.ddl)} 截止 · '
            '${AppDate.remainingLabel(plan.ddl, today)}',
            style: AppTextStyles.auxiliary,
          ),
          const SizedBox(height: AppSpacing.page),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: <Widget>[
              Text('${plan.doneCount}', style: AppTextStyles.metric),
              const SizedBox(width: 4),
              Text('/ ${plan.totalCount} 项已完成', style: AppTextStyles.auxiliary),
            ],
          ),
          const SizedBox(height: 8),
          AppProgressBar(value: plan.progress),
        ],
      ),
    );
  }
}
