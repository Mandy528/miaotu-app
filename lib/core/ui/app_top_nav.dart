import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'design_tokens.dart';

/// DESIGN.md 6.9 顶部导航：高 56、白底、标题 17/500 居中、无分割线。
/// 首页不显示返回；流程页与二级页传入 [onBack]，右侧可放文字按钮（P-11）。
class AppTopNav extends StatelessWidget {
  const AppTopNav({super.key, required this.title, this.onBack, this.trailing});

  final String title;
  final VoidCallback? onBack;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 56,
      color: AppColors.bg,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          Text(title, style: AppTextStyles.navEmphasis),
          if (onBack != null)
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              child: Semantics(
                button: true,
                label: '返回',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onBack,
                  child: const SizedBox(
                    width: 56,
                    child: Center(
                      child: Icon(
                        LucideIcons.arrowLeft,
                        size: 24,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          if (trailing != null)
            Positioned(
              right: AppSpacing.page,
              top: 0,
              bottom: 0,
              child: Center(child: trailing!),
            ),
        ],
      ),
    );
  }
}
