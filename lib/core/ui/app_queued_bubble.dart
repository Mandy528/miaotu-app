import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../submission/submission_failure.dart';
import 'design_tokens.dart';

/// DESIGN.md 6.17 排队气泡：AI 侧小卡，白底、卡片阴影、圆角「左下 4」、
/// 内边距 16、最大宽 300；左侧时钟图标 18 primary-deep，首行 15、次行 13。
/// 答疑会话与计划生成页共用同一个组件，不各写一套。
class AppQueuedBubble extends StatelessWidget {
  const AppQueuedBubble({
    super.key,
    this.title,
    this.hint,
    this.maxWidth = 300,
  });

  final String? title;
  final String? hint;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(maxWidth: maxWidth),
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
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(
              LucideIcons.clock,
              size: 18,
              color: AppColors.primaryDeep,
            ),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title ?? SubmissionCopy.queuedTitle,
                  style: AppTextStyles.body,
                ),
                const SizedBox(height: 4),
                Text(
                  hint ?? SubmissionCopy.queuedHint,
                  style: AppTextStyles.auxiliaryTertiary,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
