import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/ui/app_action_bar.dart';
import '../../../core/ui/app_card.dart';
import '../../../core/ui/app_motion.dart';
import '../../../core/ui/app_text_button.dart';
import '../../../core/ui/app_toast.dart';
import '../../../core/ui/app_top_nav.dart';
import '../../../core/ui/design_tokens.dart';
import '../../../core/utils/date_format.dart';
import '../application/wrong_book_controller.dart';
import '../domain/wrong_question.dart';
import 'widgets/move_category_sheet.dart';
import 'widgets/question_actions_sheet.dart';

/// P-05 题目列表（SPEC M6 2.1 / 2.2）：顶部掌握筛选胶囊 +「开始复习」。
/// SPEC M10 2.2：点击看详情，长按浮出操作条（移动 / 标记掌握 / 删除）。
class QuestionListPage extends ConsumerStatefulWidget {
  const QuestionListPage({super.key, required this.categoryId});

  final int categoryId;

  @override
  ConsumerState<QuestionListPage> createState() => _QuestionListPageState();
}

class _QuestionListPageState extends ConsumerState<QuestionListPage> {
  /// 默认「未掌握」；只影响当前页面，不写偏好，重进回到默认（SPEC M6 2.1）。
  bool _showMastered = false;

  /// 长按选中的题目：单选，点 × 或滑动列表即取消。
  WrongQuestion? _selected;

  void _select(WrongQuestion question) {
    setState(() => _selected = question);
  }

  void _clearSelection() {
    if (_selected != null) {
      setState(() => _selected = null);
    }
  }

  Future<void> _move() async {
    final WrongQuestion? question = _selected;
    if (question == null) {
      return;
    }
    final int? targetId = await showMoveCategorySheet(
      context,
      currentCategoryId: question.categoryId,
    );
    if (targetId == null || !mounted) {
      return;
    }
    final bool ok = await ref
        .read(wrongBookControllerProvider.notifier)
        .moveQuestion(
          id: question.id,
          fromCategoryId: question.categoryId,
          toCategoryId: targetId,
        );
    if (!mounted) {
      return;
    }
    setState(() => _selected = null);
    ref
        .read(toastControllerProvider.notifier)
        .show(ok ? '已移动到其他分类' : '移动失败，请重试');
  }

  Future<void> _toggleMastered() async {
    final WrongQuestion? question = _selected;
    if (question == null) {
      return;
    }
    final bool next = !question.mastered;
    final bool ok = await ref
        .read(wrongBookControllerProvider.notifier)
        .setMastered(
          id: question.id,
          categoryId: question.categoryId,
          mastered: next,
        );
    if (!mounted) {
      return;
    }
    setState(() => _selected = null);
    ref
        .read(toastControllerProvider.notifier)
        .show(
          ok
              ? (next ? '已标记为已掌握' : '已取消掌握')
              : '保存失败，请重试',
        );
  }

  Future<void> _delete() async {
    final WrongQuestion? question = _selected;
    if (question == null) {
      return;
    }
    final bool confirmed = await showDeleteQuestionSheet(context);
    if (!confirmed || !mounted) {
      return;
    }
    final bool ok = await ref
        .read(wrongBookControllerProvider.notifier)
        .deleteQuestion(id: question.id, categoryId: question.categoryId);
    if (!mounted) {
      return;
    }
    setState(() => _selected = null);
    ref
        .read(toastControllerProvider.notifier)
        .show(ok ? '已删除这道题' : '删除失败，请重试');
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<WrongCategory?> category = ref.watch(
      wrongCategoryProvider(widget.categoryId),
    );
    final AsyncValue<WrongQuestionCounts> counts = ref.watch(
      wrongQuestionCountsProvider(widget.categoryId),
    );
    final WrongQuestionCounts current = counts.value ?? WrongQuestionCounts.empty;
    final AsyncValue<List<WrongQuestion>> questions = ref.watch(
      wrongBookQuestionsProvider((
        categoryId: widget.categoryId,
        mastered: _showMastered,
      )),
    );

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: <Widget>[
            AppTopNav(
              title: category.value?.name ?? '题目列表',
              onBack: () => context.canPop()
                  ? context.pop()
                  : context.go('/wrong-book'),
              trailing: AppTextButton(
                key: const ValueKey<String>('review-entry'),
                label: '开始复习',
                enabled: current.unmastered > 0,
                onPressed: () =>
                    context.push('/wrong-book/review/${widget.categoryId}'),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.page,
                8,
                AppSpacing.page,
                8,
              ),
              child: Row(
                children: <Widget>[
                  _FilterPill(
                    key: const ValueKey<String>('filter-unmastered'),
                    label: '未掌握 ${current.unmastered}',
                    selected: !_showMastered,
                    onTap: () => setState(() => _showMastered = false),
                  ),
                  const SizedBox(width: 8),
                  _FilterPill(
                    key: const ValueKey<String>('filter-mastered'),
                    label: '已掌握 ${current.mastered}',
                    selected: _showMastered,
                    onTap: () => setState(() => _showMastered = true),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Stack(
                children: <Widget>[
                  NotificationListener<ScrollStartNotification>(
                    onNotification: (ScrollStartNotification notification) {
                      _clearSelection();
                      return false;
                    },
                    child: questions.when(
                      loading: () => const SizedBox.shrink(),
                      error: (Object error, StackTrace stack) =>
                          const _ListMessage(text: '加载失败，请重试'),
                      data: (List<WrongQuestion> rows) => rows.isEmpty
                          ? _ListMessage(
                              text: _showMastered
                                  ? '还没有标记为已掌握的题目'
                                  : '这个分类暂时没有未掌握的题目',
                            )
                          : ListView(
                              padding: const EdgeInsets.fromLTRB(
                                AppSpacing.page,
                                4,
                                AppSpacing.page,
                                104,
                              ),
                              children: <Widget>[
                                AppCard(
                                  padding: EdgeInsets.zero,
                                  child: Column(
                                    children: <Widget>[
                                      for (
                                        int index = 0;
                                        index < rows.length;
                                        index++
                                      )
                                        AppStaggeredEntrance(
                                          index: index,
                                          child: _QuestionRow(
                                            question: rows[index],
                                            selected:
                                                rows[index].id == _selected?.id,
                                            showDivider:
                                                index < rows.length - 1,
                                            onTap: () => context.push(
                                              '/wrong-book/question/${rows[index].id}',
                                            ),
                                            onLongPress: () =>
                                                _select(rows[index]),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ),
                  if (_selected != null)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: AppActionBar(
                        title: _selected!.questionText,
                        actions: <AppAction>[
                          AppAction(
                            id: 'move',
                            label: '移动',
                            onTap: _move,
                          ),
                          AppAction(
                            id: 'toggle-mastered',
                            label: _selected!.mastered ? '取消掌握' : '标记掌握',
                            onTap: _toggleMastered,
                          ),
                          AppAction(
                            id: 'delete',
                            label: '删除',
                            destructive: true,
                            onTap: _delete,
                          ),
                        ],
                        onClose: _clearSelection,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// DESIGN.md 6.19 筛选胶囊：高 36、全圆、内边距 8×14。
class _FilterPill extends StatelessWidget {
  const _FilterPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? AppColors.surfaceTint : Colors.transparent,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Text(
            label,
            style: AppTextStyles.body.copyWith(
              color: selected ? AppColors.primaryDeep : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

/// 空态与加载失败共用的一句话提示。
class _ListMessage extends StatelessWidget {
  const _ListMessage({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        24,
        AppSpacing.page,
        16,
      ),
      child: Text(text, style: AppTextStyles.auxiliaryTertiary),
    );
  }
}

/// 列表行：题干 15 号最多两行，超出省略；下方收录日期 13 号。
/// 长按进入选中态（2 px primary-deep 描边 + 抬高阴影）。
class _QuestionRow extends StatelessWidget {
  const _QuestionRow({
    required this.question,
    required this.showDivider,
    required this.onTap,
    required this.onLongPress,
    this.selected = false,
  });

  final WrongQuestion question;
  final bool showDivider;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        key: ValueKey<String>('question-row-${question.id}'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        onLongPress: onLongPress,
        child: Container(
          decoration: BoxDecoration(
            color: selected ? AppColors.bg : null,
            borderRadius: BorderRadius.circular(AppRadius.control),
            border: selected
                ? Border.all(color: AppColors.primaryDeep, width: 2)
                : null,
            boxShadow: selected ? AppShadows.selected : null,
          ),
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      question.questionText,
                      style: AppTextStyles.body,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      AppDate.monthDay(
                        AppDate.iso(
                          DateTime.fromMillisecondsSinceEpoch(
                            question.createdAt,
                          ),
                        ),
                      ),
                      style: AppTextStyles.auxiliaryTertiary,
                    ),
                  ],
                ),
              ),
              if (showDivider && !selected)
                Container(height: 1, color: AppColors.divider),
            ],
          ),
        ),
      ),
    );
  }
}
