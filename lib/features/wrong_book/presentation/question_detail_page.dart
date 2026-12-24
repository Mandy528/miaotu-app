import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/ui/app_card.dart';
import '../../../core/ui/app_top_nav.dart';
import '../../../core/ui/design_tokens.dart';
import '../../../core/utils/date_format.dart';
import '../application/wrong_book_controller.dart';
import '../domain/wrong_question.dart';

/// P-06 题目详情（SPEC M3 2.2 / M6 2.4）：题目卡（右上收录日期）+ 答案、知识点、
/// 相似例题、容易踩的坑四张只读卡片。
/// SPEC M10 2.2：不再有「更多」入口，移动 / 标记掌握 / 删除统一走列表长按。
class QuestionDetailPage extends ConsumerWidget {
  const QuestionDetailPage({super.key, required this.questionId});

  final int questionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<WrongQuestion?> question = ref.watch(
      wrongQuestionProvider(questionId),
    );

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: <Widget>[
            AppTopNav(
              title: '题目详情',
              onBack: () => context.canPop()
                  ? context.pop()
                  : context.go('/wrong-book'),
            ),
            Expanded(
              child: question.when(
                loading: () => const SizedBox.shrink(),
                error: (Object error, StackTrace stack) => const Center(
                  child: Text('加载失败，请重试', style: AppTextStyles.auxiliary),
                ),
                data: (WrongQuestion? value) => value == null
                    ? const SizedBox.shrink()
                    : _QuestionDetailBody(question: value),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuestionDetailBody extends StatelessWidget {
  const _QuestionDetailBody({required this.question});

  final WrongQuestion question;

  @override
  Widget build(BuildContext context) {
    final String collectedOn = AppDate.monthDay(
      AppDate.iso(DateTime.fromMillisecondsSinceEpoch(question.createdAt)),
    );

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.page),
      children: <Widget>[
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  const Text('题目', style: AppTextStyles.auxiliaryTertiary),
                  const Spacer(),
                  Text(collectedOn, style: AppTextStyles.auxiliaryTertiary),
                ],
              ),
              const SizedBox(height: 8),
              Text(question.questionText, style: AppTextStyles.body),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _DetailSection(title: '答案', body: question.answer),
        const SizedBox(height: 12),
        _DetailSection(title: '知识点', body: question.knowledgePoints),
        const SizedBox(height: 12),
        _DetailSection(title: '相似例题', body: question.similarExamples),
        const SizedBox(height: 12),
        _DetailSection(title: '容易踩的坑', body: question.pitfalls),
      ],
    );
  }
}

/// 分段卡片：标题 17/500，正文 15 text-secondary，段内容原样展示。
class _DetailSection extends StatelessWidget {
  const _DetailSection({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(title, style: AppTextStyles.navEmphasis),
          const SizedBox(height: 8),
          Text(
            body,
            style: AppTextStyles.body.copyWith(color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}
