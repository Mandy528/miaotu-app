import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/ui/app_card.dart';
import '../../../core/ui/app_ip_image.dart';
import '../../../core/ui/app_primary_button.dart';
import '../../../core/ui/app_progress_bar.dart';
import '../../../core/ui/design_tokens.dart';
import '../../../core/utils/date_format.dart';
import '../../plan/application/plan_controller.dart';
import '../../plan/domain/checkin_status.dart';
import '../../plan/domain/plan_models.dart';
import '../../plan/presentation/widgets/checkin_status_selector.dart';

/// P-01 首页（SPEC M2 2.2）：问候 → 今日进度 → 今日任务三态打卡 → 悬浮答疑按钮。
class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final PlanState state = ref.watch(planControllerProvider);

    return Stack(
      children: <Widget>[
        SafeArea(
          bottom: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.page,
              24,
              AppSpacing.page,
              88,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const Text('你好', style: AppTextStyles.pageTitle),
                const SizedBox(height: 4),
                Text(
                  formatHomeDate(DateTime.now()),
                  style: AppTextStyles.auxiliaryTertiary,
                ),
                const SizedBox(height: 24),
                _TodayProgress(state: state),
                const SizedBox(height: 32),
                const Text('今日任务', style: AppTextStyles.sectionTitle),
                const SizedBox(height: 12),
                if (state.loading)
                  const SizedBox.shrink()
                else if (!state.hasPlan)
                  const _TodayTasksEmptyCard()
                else if (state.todayTasks.isEmpty)
                  const _NoTodayTasksCard()
                else
                  for (final PlanTaskEntry task
                      in state.todayTasks) ...<Widget>[
                    _TodayTaskCard(task: task),
                    const SizedBox(height: 12),
                  ],
              ],
            ),
          ),
        ),
        const Positioned(
          right: AppSpacing.page,
          bottom: AppSpacing.page,
          child: _QaFloatingButton(),
        ),
      ],
    );
  }
}

class _TodayProgress extends StatelessWidget {
  const _TodayProgress({required this.state});

  final PlanState state;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Text('今日进度', style: AppTextStyles.bodyMedium),
            Text(
              '${state.todayDone} / ${state.todayTotal}',
              style: AppTextStyles.auxiliary,
            ),
          ],
        ),
        const SizedBox(height: 12),
        AppProgressBar(value: state.todayProgress),
      ],
    );
  }
}

class _TodayTaskCard extends ConsumerWidget {
  const _TodayTaskCard({required this.task});

  final PlanTaskEntry task;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(task.title, style: AppTextStyles.bodyMedium),
          const SizedBox(height: 12),
          CheckinStatusSelector(
            taskId: task.id,
            status: task.status,
            onChanged: (CheckinStatus status) {
              ref
                  .read(planControllerProvider.notifier)
                  .setCheckin(task: task, status: status);
            },
          ),
        ],
      ),
    );
  }
}

class _TodayTasksEmptyCard extends StatelessWidget {
  const _TodayTasksEmptyCard();

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.card),
      child: Column(
        children: <Widget>[
          const AppIpImage(variant: AppIpVariant.shoulder, size: 120),
          const SizedBox(height: 16),
          const Text('今天还没有任务', style: AppTextStyles.bodyMedium),
          const SizedBox(height: 8),
          const Text('生成计划后，任务会出现在这里', style: AppTextStyles.auxiliaryTertiary),
          const SizedBox(height: 20),
          AppPrimaryButton(label: '生成计划', onPressed: () => context.go('/plan')),
        ],
      ),
    );
  }
}

class _NoTodayTasksCard extends StatelessWidget {
  const _NoTodayTasksCard();

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Center(child: Text('今天还没有任务', style: AppTextStyles.bodyMedium)),
    );
  }
}

/// DESIGN.md 6.16 首页悬浮答疑按钮：56 全圆、紧凑头像切图、shadow-fab。
class _QaFloatingButton extends StatefulWidget {
  const _QaFloatingButton();

  @override
  State<_QaFloatingButton> createState() => _QaFloatingButtonState();
}

class _QaFloatingButtonState extends State<_QaFloatingButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _breath = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4000),
  );
  late final Animation<double> _scale = Tween<double>(
    begin: 1,
    end: 1.025,
  ).animate(CurvedAnimation(parent: _breath, curve: Curves.easeInOut));
  bool _breathing = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bool reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion && _breathing) {
      _breath.stop();
      _breath.value = 0;
      _breathing = false;
    } else if (!reduceMotion && !_breathing) {
      _breath.repeat(reverse: true);
      _breathing = true;
    }
  }

  @override
  void dispose() {
    _breath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '进入答疑',
      button: true,
      child: GestureDetector(
        onTap: () => context.go('/qa'),
        child: ScaleTransition(
          scale: _scale,
          child: Container(
            width: 56,
            height: 56,
            decoration: const BoxDecoration(
              color: AppColors.primary,
              shape: BoxShape.circle,
              boxShadow: AppShadows.fab,
            ),
            child: ClipOval(
              child: const AppIpImage(
                variant: AppIpVariant.avatar,
                size: 56,
                fit: BoxFit.cover,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
