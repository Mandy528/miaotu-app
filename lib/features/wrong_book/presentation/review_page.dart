import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/ui/app_card.dart';
import '../../../core/ui/app_primary_button.dart';
import '../../../core/ui/app_toast.dart';
import '../../../core/ui/design_tokens.dart';
import '../application/review_controller.dart';
import '../domain/wrong_question.dart';

/// P-07 复习（SPEC M6 2.3，DESIGN.md 6.19）：一屏一题、无底部 Tab，
/// 顶栏「退出」+「第 n / 总数」，底部先「看答案」，展开后并排两键自评。
class ReviewPage extends ConsumerStatefulWidget {
  const ReviewPage({super.key, required this.categoryId});

  final int categoryId;

  @override
  ConsumerState<ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends ConsumerState<ReviewPage> {
  @override
  void initState() {
    super.initState();
    Future<void>.microtask(
      () => ref
          .read(reviewControllerProvider.notifier)
          .start(widget.categoryId),
    );
  }

  void _exit() {
    if (context.canPop()) {
      context.pop();
      return;
    }
    context.go('/wrong-book');
  }

  @override
  Widget build(BuildContext context) {
    final ReviewState state = ref.watch(reviewControllerProvider);

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: <Widget>[
            _ReviewTopBar(
              state: state,
              onExit: _exit,
            ),
            Expanded(child: _buildBody(state)),
            if (_showsBottomBar(state)) _ReviewBottomBar(state: state),
          ],
        ),
      ),
    );
  }

  bool _showsBottomBar(ReviewState state) {
    return !state.loading && !state.failed && state.current != null;
  }

  Widget _buildBody(ReviewState state) {
    if (state.failed) {
      return _ReviewNote(
        text: '复习内容加载失败',
        actionLabel: '重试',
        onAction: () => ref
            .read(reviewControllerProvider.notifier)
            .start(widget.categoryId),
      );
    }
    if (state.loading) {
      return const SizedBox.shrink();
    }
    if (state.total == 0) {
      return _ReviewNote(text: '没有需要复习的题目', onAction: _exit);
    }
    if (state.finished) {
      return _ReviewSummary(state: state, onDone: _exit);
    }
    return _ReviewQuestionCard(
      question: state.current!,
      revealed: state.revealed,
    );
  }
}

/// 顶栏：左「退出」15 text-secondary，中间进度 13 text-tertiary。
class _ReviewTopBar extends StatelessWidget {
  const _ReviewTopBar({required this.state, required this.onExit});

  final ReviewState state;
  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) {
    final bool reviewing =
        !state.loading && !state.failed && state.current != null;

    // 三段布局：左固定宽、中弹性居中、右同宽占位。
    // 不能用 Stack + Positioned：「退出」所在层会收缩到进度文字宽度，两者压在一起。
    const double sideWidth = 56;
    return SizedBox(
      height: 56,
      width: double.infinity,
      child: Row(
        children: <Widget>[
          SizedBox(
            width: sideWidth,
            child: Semantics(
              button: true,
              child: GestureDetector(
                key: const ValueKey<String>('review-exit'),
                behavior: HitTestBehavior.opaque,
                onTap: onExit,
                child: Padding(
                  padding: const EdgeInsets.only(left: AppSpacing.page),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '退出',
                      style: AppTextStyles.body.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: Center(
              child: reviewing
                  ? Text(
                      '第 ${state.index + 1} / ${state.total}',
                      key: const ValueKey<String>('review-progress'),
                      style: AppTextStyles.auxiliaryTertiary,
                      maxLines: 1,
                    )
                  : const SizedBox.shrink(),
            ),
          ),
          const SizedBox(width: sideWidth),
        ],
      ),
    );
  }
}

/// 题干卡：17/1.6；看答案后题干降为 15 text-secondary，答案与知识点同卡展开。
class _ReviewQuestionCard extends StatelessWidget {
  const _ReviewQuestionCard({required this.question, required this.revealed});

  final WrongQuestion question;
  final bool revealed;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        8,
        AppSpacing.page,
        16,
      ),
      children: <Widget>[
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                question.questionText,
                style: revealed
                    ? AppTextStyles.body.copyWith(
                        color: AppColors.textSecondary,
                      )
                    : const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w400,
                        height: 1.6,
                        letterSpacing: 0,
                        color: AppColors.textPrimary,
                      ),
              ),
              if (revealed) ...<Widget>[
                const SizedBox(height: 16),
                Container(height: 1, color: AppColors.divider),
                const SizedBox(height: 12),
                Text(
                  '答案',
                  key: const ValueKey<String>('review-answer'),
                  style: AppTextStyles.bodyMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  question.answer,
                  style: AppTextStyles.body.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                if (question.knowledgePoints.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 12),
                  Container(height: 1, color: AppColors.divider),
                  const SizedBox(height: 12),
                  Text(
                    '知识点',
                    key: const ValueKey<String>('review-knowledge'),
                    style: AppTextStyles.bodyMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    question.knowledgePoints,
                    style: AppTextStyles.body.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// 底部：「看答案」单按钮；展开后「还没记住」｜「记住了」各占一半、间距 12。
class _ReviewBottomBar extends ConsumerWidget {
  const _ReviewBottomBar({required this.state});

  final ReviewState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ReviewController controller = ref.read(
      reviewControllerProvider.notifier,
    );

    Future<void> rate(bool remembered) async {
      final bool ok = await controller.rate(remembered: remembered);
      if (!ok && context.mounted) {
        ref.read(toastControllerProvider.notifier).show('保存失败，请重试');
      }
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.page,
        8,
        AppSpacing.page,
        MediaQuery.paddingOf(context).bottom + 16,
      ),
      child: state.revealed
          ? Row(
              children: <Widget>[
                Expanded(
                  child: _OutlineButton(
                    key: const ValueKey<String>('review-forgot'),
                    label: '还没记住',
                    onPressed: state.saving ? null : () => rate(false),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: AppPrimaryButton(
                    key: const ValueKey<String>('review-remember'),
                    label: '记住了',
                    expand: true,
                    onPressed: () {
                      if (!state.saving) {
                        rate(true);
                      }
                    },
                  ),
                ),
              ],
            )
          : AppPrimaryButton(
              key: const ValueKey<String>('review-reveal'),
              label: '看答案',
              expand: true,
              onPressed: controller.reveal,
            ),
    );
  }
}

/// DESIGN.md 6.1 次按钮：白底、1px divider-dark、高 48、圆角 12、文字 15。
class _OutlineButton extends StatelessWidget {
  const _OutlineButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        child: Container(
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.bg,
            borderRadius: BorderRadius.circular(AppRadius.control),
            border: Border.all(color: AppColors.dividerDark),
          ),
          child: Text(
            label,
            style: AppTextStyles.body.copyWith(
              color: onPressed == null
                  ? AppColors.textTertiary
                  : AppColors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

/// 完成页：本次共 n 题、记住 x、没记住 y + 主按钮「返回错题库」。
class _ReviewSummary extends StatelessWidget {
  const _ReviewSummary({required this.state, required this.onDone});

  final ReviewState state;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.page),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          const Text('复习完成', style: AppTextStyles.sectionTitle),
          const SizedBox(height: 12),
          Text(
            '本次共 ${state.total} 题',
            key: const ValueKey<String>('review-summary-total'),
            style: AppTextStyles.body.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 4),
          Text(
            '记住 ${state.remembered} · 没记住 ${state.forgotten}',
            key: const ValueKey<String>('review-summary-result'),
            style: AppTextStyles.body.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 32),
          AppPrimaryButton(
            key: const ValueKey<String>('review-done'),
            label: '返回错题库',
            expand: true,
            onPressed: onDone,
          ),
        ],
      ),
    );
  }
}

/// 加载失败与无题目时的一句话提示（带可选动作）。
class _ReviewNote extends StatelessWidget {
  const _ReviewNote({
    required this.text,
    this.actionLabel,
    this.onAction,
  });

  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.page),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Text(text, style: AppTextStyles.auxiliaryTertiary),
          if (actionLabel != null && onAction != null) ...<Widget>[
            const SizedBox(height: 16),
            AppPrimaryButton(label: actionLabel!, onPressed: onAction!),
          ],
        ],
      ),
    );
  }
}
