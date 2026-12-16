import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../core/ui/app_card.dart';
import '../../../core/ui/app_ip_image.dart';
import '../../../core/ui/app_primary_button.dart';
import '../../../core/ui/app_progress_bar.dart';
import '../../../core/ui/design_tokens.dart';
import '../../../core/utils/date_format.dart';

/// P-01 首页（SPEC 5）：问候 → 今日进度 → 今日任务空状态 → 悬浮答疑按钮。
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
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
                const _TodayProgress(),
                const SizedBox(height: 32),
                const Text('今日任务', style: AppTextStyles.sectionTitle),
                const SizedBox(height: 12),
                const _TodayTasksEmptyCard(),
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
  const _TodayProgress();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Text('今日进度', style: AppTextStyles.bodyMedium),
            Text('0 / 0', style: AppTextStyles.auxiliary),
          ],
        ),
        const SizedBox(height: 12),
        const AppProgressBar(value: 0),
      ],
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

/// DESIGN.md 6.16 首页悬浮答疑按钮：56 全圆、IP 肩部头像、shadow-fab。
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
                variant: AppIpVariant.shoulder,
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
