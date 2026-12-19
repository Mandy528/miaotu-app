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
      // 放在 Column 里时默认会收缩到标题宽度，导致左右按钮与标题重叠。
      width: double.infinity,
      color: AppColors.bg,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 88),
            child: Text(
              title,
              style: AppTextStyles.navEmphasis,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
          ),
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
