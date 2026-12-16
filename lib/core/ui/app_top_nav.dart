import 'package:material_ui/material_ui.dart';

import 'design_tokens.dart';

/// DESIGN.md 6.9 顶部导航：高 56、白底、标题 17/500 居中、无分割线。
class AppTopNav extends StatelessWidget {
  const AppTopNav({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 56,
      alignment: Alignment.center,
      color: AppColors.bg,
      child: Text(title, style: AppTextStyles.navEmphasis),
    );
  }
}
