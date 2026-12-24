import 'package:material_ui/material_ui.dart';

import '../../../../core/network/ai_models.dart';
import '../../../../core/ui/design_tokens.dart';
import '../../../../core/utils/plain_text.dart';

/// DESIGN.md 6.17 方向回答卡：靠左整宽、白底、圆角左下 4，
/// 固定四段（一句话结论 / 准备路径 / 关键节点 / 常见误区）全部展开；
/// 卡底整宽次按钮「用它生成计划」只在最新一条显示（SPEC M9 2.2）。
class DirectionAnswerCard extends StatelessWidget {
  const DirectionAnswerCard({
    super.key,
    required this.answer,
    required this.showPlanButton,
    required this.onGeneratePlan,
  });

  final DirectionAnswer answer;

  /// 仅最新一条方向回答显示「用它生成计划」。
  final bool showPlanButton;
  final VoidCallback onGeneratePlan;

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
            '一句话结论',
            style: AppTextStyles.bodyMedium,
          ),
          const SizedBox(height: 6),
          Text(
            PlainText.stripMathDelimiters(answer.conclusion),
            style: AppTextStyles.body.copyWith(color: AppColors.textSecondary),
          ),
          _DirectionSection(
            title: '准备路径',
            text: _ordered(answer.path),
          ),
          _DirectionSection(
            title: '关键节点',
            text: _unordered(answer.milestones),
          ),
          _DirectionSection(
            title: '常见误区',
            text: _unordered(answer.pitfalls),
          ),
          if (showPlanButton) ...<Widget>[
            const SizedBox(height: 12),
            Container(height: 1, color: AppColors.divider),
            const SizedBox(height: 12),
            Semantics(
              button: true,
              child: GestureDetector(
                key: const ValueKey<String>('direction-plan-button'),
                behavior: HitTestBehavior.opaque,
                onTap: onGeneratePlan,
                child: Container(
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.bgSelected,
                    borderRadius: BorderRadius.circular(AppRadius.control),
                  ),
                  child: Text('用它生成计划', style: AppTextStyles.bodyMedium),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// 准备路径是有序要点。
  static String _ordered(List<String> items) {
    return <String>[
      for (int i = 0; i < items.length; i++)
        '${i + 1}. ${PlainText.stripMathDelimiters(items[i])}',
    ].join('\n');
  }

  /// 关键节点与常见误区是无序要点。
  static String _unordered(List<String> items) {
    return items
        .map((String item) => '· ${PlainText.stripMathDelimiters(item)}')
        .join('\n');
  }
}

/// 回答卡内分段：1px 分隔线 + 上间距 12、标题 15/500、正文 15 text-secondary。
class _DirectionSection extends StatelessWidget {
  const _DirectionSection({required this.title, required this.text});

  final String title;
  final String text;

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
            text,
            style: AppTextStyles.body.copyWith(color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}
