import 'package:material_ui/material_ui.dart';

import 'app_text_button.dart';
import 'design_tokens.dart';

/// SPEC M11 2.3 演示模式标注条：13 号灰字 + 右侧「去配置」，
/// 答疑页与计划需求输入页固定置顶，不随消息滚动消失。
class AppDemoBanner extends StatelessWidget {
  const AppDemoBanner({super.key, required this.onConfigure});

  final VoidCallback onConfigure;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey<String>('demo-banner'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(AppSpacing.page, 6, 8, 6),
      decoration: const BoxDecoration(
        color: AppColors.bg,
        border: Border(bottom: BorderSide(color: AppColors.divider)),
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(
              color: AppColors.warning,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              '演示数据 · 未配置 API Key',
              style: AppTextStyles.auxiliaryTertiary,
            ),
          ),
          AppTextButton(
            label: '去配置',
            fontSize: 13,
            onPressed: onConfigure,
          ),
        ],
      ),
    );
  }
}
