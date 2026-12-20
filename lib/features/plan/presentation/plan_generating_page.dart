import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/ui/app_queued_bubble.dart';
import '../../../core/ui/app_text_button.dart';
import '../../../core/ui/app_top_nav.dart';
import '../../../core/ui/design_tokens.dart';
import '../application/plan_controller.dart';

/// P-09 生成中：居中加载 + 文案；失败在同一位置改为错误文案与「重试」。
class PlanGeneratingPage extends ConsumerStatefulWidget {
  const PlanGeneratingPage({super.key});

  @override
  ConsumerState<PlanGeneratingPage> createState() => _PlanGeneratingPageState();
}

class _PlanGeneratingPageState extends ConsumerState<PlanGeneratingPage> {
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncNavigation());
  }

  void _syncNavigation() {
    if (!mounted || _leaving) {
      return;
    }
    final PlanFlowStage stage = ref.read(planControllerProvider).stage;
    if (stage == PlanFlowStage.preview) {
      _leaving = true;
      context.pushReplacement('/plan/preview');
    }
  }

  void _back() {
    ref.read(planControllerProvider.notifier).discardDraft();
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/plan');
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<PlanFlowStage>(
      planControllerProvider.select((PlanState state) => state.stage),
      (PlanFlowStage? previous, PlanFlowStage next) {
        if (next == PlanFlowStage.preview) {
          _syncNavigation();
        }
      },
    );

    final PlanState state = ref.watch(planControllerProvider);

    return PopScope<void>(
      onPopInvokedWithResult: (bool didPop, void result) {
        if (didPop) {
          Future<void>.microtask(
            () => ref.read(planControllerProvider.notifier).discardDraft(),
          );
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.bg,
        body: SafeArea(
          child: Column(
            children: <Widget>[
              AppTopNav(title: '生成学习计划', onBack: _back),
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: state.stage == PlanFlowStage.failed
                        ? _FailureView(
                            message: state.failureMessage ?? '计划生成失败，请重试',
                            onRetry: () => ref
                                .read(planControllerProvider.notifier)
                                .retry(),
                          )
                        : state.stage == PlanFlowStage.queued
                        ? const Align(
                            alignment: Alignment.centerLeft,
                            child: AppQueuedBubble(),
                          )
                        : const _GeneratingView(),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GeneratingView extends StatelessWidget {
  const _GeneratingView();

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        const SizedBox(
          width: 48,
          height: 48,
          child: CircularProgressIndicator(
            strokeWidth: 3,
            color: AppColors.primary,
            backgroundColor: AppColors.divider,
          ),
        ),
        const SizedBox(height: 24),
        const Text('正在生成你的计划', style: AppTextStyles.bodyMedium),
        const SizedBox(height: 8),
        Text(
          '按考试内容和剩余天数排期',
          style: AppTextStyles.auxiliaryTertiary,
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

class _FailureView extends StatelessWidget {
  const _FailureView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          message,
          style: AppTextStyles.bodyMedium,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Text(
          '检查网络后再试一次',
          style: AppTextStyles.auxiliaryTertiary,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        AppTextButton(label: '重试', onPressed: onRetry),
      ],
    );
  }
}
