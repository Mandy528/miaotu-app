import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/ui/app_card.dart';
import '../../../core/ui/app_top_nav.dart';
import '../../../core/ui/design_tokens.dart';
import '../../../core/utils/date_format.dart';
import '../application/wrong_book_controller.dart';
import '../domain/wrong_question.dart';

/// P-05 题目列表（SPEC M3 2.2）：每行题干摘要（最多两行、超出省略）+ 收录日期。
class QuestionListPage extends ConsumerWidget {
  const QuestionListPage({super.key, required this.categoryId});

  final int categoryId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<WrongCategory?> category = ref.watch(
      wrongCategoryProvider(categoryId),
    );
    final AsyncValue<List<WrongQuestion>> questions = ref.watch(
      wrongBookQuestionsProvider(categoryId),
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
            ),
            Expanded(
              child: questions.when(
                loading: () => const SizedBox.shrink(),
                error: (Object error, StackTrace stack) =>
                    const SizedBox.shrink(),
                data: (List<WrongQuestion> rows) => ListView(
                  padding: const EdgeInsets.all(AppSpacing.page),
                  children: <Widget>[
                    if (rows.isNotEmpty)
                      AppCard(
                        padding: EdgeInsets.zero,
                        child: Column(
                          children: <Widget>[
                            for (int index = 0; index < rows.length; index++)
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
        onTap: () =>
            context.push('/wrong-book/question/${question.id}'),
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
