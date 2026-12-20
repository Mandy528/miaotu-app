import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/ui/app_card.dart';
import '../../../core/ui/app_text_button.dart';
import '../../../core/ui/app_top_nav.dart';
import '../../../core/ui/design_tokens.dart';
import '../../../core/utils/date_format.dart';
import '../application/wrong_book_controller.dart';
import '../domain/wrong_question.dart';

/// P-05 题目列表（SPEC M6 2.1 / 2.2）：顶部掌握筛选胶囊 +「开始复习」，
/// 下面是题干摘要（最多两行、超出省略）+ 收录日期。
class QuestionListPage extends ConsumerStatefulWidget {
  const QuestionListPage({super.key, required this.categoryId});

  final int categoryId;

  @override
  ConsumerState<QuestionListPage> createState() => _QuestionListPageState();
}

class _QuestionListPageState extends ConsumerState<QuestionListPage> {
  /// 默认「未掌握」；只影响当前页面，不写偏好，重进回到默认（SPEC M6 2.1）。
  bool _showMastered = false;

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
                          16,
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
                                  _QuestionRow(
                                    question: rows[index],
                                    showDivider: index < rows.length - 1,
                                  ),
                              ],
                            ),
                          ),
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
class _QuestionRow extends StatelessWidget {
  const _QuestionRow({required this.question, required this.showDivider});

  final WrongQuestion question;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: GestureDetector(
        key: ValueKey<String>('question-row-${question.id}'),
        behavior: HitTestBehavior.opaque,
        onTap: () => context.push('/wrong-book/question/${question.id}'),
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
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
            if (showDivider)
              Container(height: 1, color: AppColors.divider),
          ],
        ),
      ),
    );
  }
}
