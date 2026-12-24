import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/network/ai_models.dart';
import '../../../../core/ui/design_tokens.dart';
import '../../../../core/utils/plain_text.dart';

/// DESIGN.md 6.17 AI 回答卡：靠左整宽、白底、圆角左下 4，
/// 依次为答案 → 知识点 → 相似例题 → 容易踩的坑，全部展开；
/// 卡底右对齐「录入错题库」文字按钮（SPEC M3 2.2）。
class QaAnswerCard extends StatelessWidget {
  const QaAnswerCard({
    super.key,
    required this.answer,
    required this.onCollect,
  });

  final QaAnswer answer;
  final VoidCallback onCollect;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.card),
      decoration: BoxDecoration(
        color: AppColors.bg,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(AppRadius.bubble),
          topRight: Radius.circular(AppRadius.bubble),
          bottomRight: Radius.circular(AppRadius.bubble),
          bottomLeft: Radius.circular(AppRadius.bubbleTail),
        ),
        boxShadow: AppShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            PlainText.stripMathDelimiters(answer.answer),
            style: AppTextStyles.body.copyWith(color: AppColors.textSecondary),
          ),
          _QaAnswerSection(title: '知识点', items: answer.knowledgePoints),
          _QaAnswerSection(title: '相似例题', items: answer.similarExamples),
          _QaAnswerSection(title: '容易踩的坑', items: answer.pitfalls),
          const SizedBox(height: 12),
          Container(height: 1, color: AppColors.divider),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: Semantics(
              button: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onCollect,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      const Icon(
                        LucideIcons.bookOpen,
                        size: 18,
                        color: AppColors.primaryDeep,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '录入错题库',
                        style: AppTextStyles.bodyMedium.copyWith(
                          color: AppColors.primaryDeep,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 回答卡内分段：1px 分隔线 + 上间距 12、标题 15/500、正文 15 text-secondary。
class _QaAnswerSection extends StatelessWidget {
  const _QaAnswerSection({required this.title, required this.items});

  final String title;
  final List<String> items;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Container(height: 1, color: AppColors.divider),
          const SizedBox(height: 12),
          Text(title, style: AppTextStyles.bodyMedium),
          const SizedBox(height: 6),
          Text(
            items.map(PlainText.stripMathDelimiters).join(' · '),
            style: AppTextStyles.body.copyWith(color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}
