import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/ui/app_card.dart';
import '../../../core/ui/app_ip_image.dart';
import '../../../core/ui/app_motion.dart';
import '../../../core/ui/app_primary_button.dart';
import '../../../core/ui/app_progress_bar.dart';
import '../../../core/ui/design_tokens.dart';
import '../../../core/utils/date_format.dart';
import '../../plan/application/plan_controller.dart';
import '../../plan/domain/checkin_status.dart';
import '../../plan/domain/plan_models.dart';
import '../../plan/presentation/widgets/checkin_status_selector.dart';

/// P-01 首页（SPEC M2 2.2）：问候 → 今日进度卡（全站唯一流光）→
/// 今日任务三态打卡 → 悬浮答疑按钮（静态，不再呼吸）。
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
                  for (int index = 0;
                      index < state.todayTasks.length;
                      index++) ...<Widget>[
                    AppStaggeredEntrance(
                      index: index,
                      child: _TodayTaskCard(task: state.todayTasks[index]),
                    ),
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

/// 今日进度卡：全站唯一带流光边的卡（SPEC M10 2.5）。
/// 同一屏只允许一个持续动效，因此悬浮按钮不再呼吸。
class _TodayProgress extends StatelessWidget {
  const _TodayProgress({required this.state});

  final PlanState state;

  @override
  Widget build(BuildContext context) {
    return _GlowBorder(
      key: const ValueKey<String>('home-progress-glow'),
      child: AppCard(
        child: Column(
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
        ),
      ),
    );
  }
}

/// DESIGN.md 6.21 流光边：1 px 渐变描边 3.4 s 线性循环；
/// 开启「减少动态」时改为静态 1 px 描边。
class _GlowBorder extends StatefulWidget {
  const _GlowBorder({super.key, required this.child});

  final Widget child;

  @override
  State<_GlowBorder> createState() => _GlowBorderState();
}

class _GlowBorderState extends State<_GlowBorder>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: AppMotion.glowLoop,
  );
  bool _running = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final Duration? loop = AppMotion.loop(context, AppMotion.glowLoop);
    if (loop == null) {
      if (_running) {
        _controller.stop();
        _controller.value = 0;
        _running = false;
      }
      return;
    }
    if (!_running) {
      _controller.repeat();
      _running = true;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool reduceMotion = AppMotion.reduce(context);
    return AnimatedBuilder(
      animation: _controller,
      builder: (BuildContext context, Widget? child) {
        return CustomPaint(
          foregroundPainter: _GlowBorderPainter(
            progress: reduceMotion ? null : _controller.value,
            radius: AppRadius.card,
          ),
          child: child,
        );
      },
      child: widget.child,
    );
  }
}

class _GlowBorderPainter extends CustomPainter {
  const _GlowBorderPainter({required this.progress, required this.radius});

  /// null 表示「减少动态」：画静态描边。
  final double? progress;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final RRect border = RRect.fromRectAndRadius(
      Rect.fromLTWH(0.5, 0.5, size.width - 1, size.height - 1),
      Radius.circular(radius),
    );
    final Paint paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final double? value = progress;
    if (value == null) {
      paint.color = AppColors.primary;
    } else {
      paint.shader = SweepGradient(
        colors: const <Color>[
          AppColors.divider,
          AppColors.primary,
          AppColors.primaryDeep,
          AppColors.primary,
          AppColors.divider,
        ],
        stops: const <double>[0, 0.32, 0.5, 0.68, 1],
        transform: GradientRotation(value * 2 * math.pi),
      ).createShader(Offset.zero & size);
    }
    canvas.drawRRect(border, paint);
  }

  @override
  bool shouldRepaint(covariant _GlowBorderPainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.radius != radius;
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
/// SPEC M10 2.7 / 6.21：IP 不再额外呼吸，保持静态。
class _QaFloatingButton extends StatelessWidget {
  const _QaFloatingButton();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '进入答疑',
      button: true,
      child: GestureDetector(
        onTap: () => context.go('/qa'),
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
    );
  }
}
