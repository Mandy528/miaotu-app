import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'design_tokens.dart';

/// DESIGN.md 6.5 列表项：高 56、左右 16、标题 15、右侧元信息 13 + 箭头 16。
/// 用于 P-07 的两个入口，以及 P-04 分类行（带题数）。
class AppListRow extends StatelessWidget {
  const AppListRow({
    super.key,
    required this.title,
    required this.onTap,
    this.meta,
    this.showDivider = true,
  });

  final String title;
  final String? meta;
  final VoidCallback onTap;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          children: <Widget>[
            SizedBox(
              height: 56,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.page,
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(child: Text(title, style: AppTextStyles.body)),
                    if (meta != null) ...<Widget>[
                      Text(meta!, style: AppTextStyles.auxiliaryTertiary),
                      const SizedBox(width: 12),
                    ],
                    const Icon(
                      LucideIcons.chevronRight,
                      size: 16,
                      color: AppColors.textTertiary,
                    ),
                  ],
                ),
              ),
            ),
            if (showDivider)
              Padding(
                padding: const EdgeInsets.only(left: AppSpacing.page),
                child: Container(height: 1, color: AppColors.divider),
              ),
          ],
        ),
      ),
    );
  }
}
