import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'design_tokens.dart';

class AppTabItem {
  const AppTabItem({required this.label, required this.icon});

  final String label;
  final IconData icon;
}

const List<AppTabItem> appTabs = <AppTabItem>[
  AppTabItem(label: '首页', icon: LucideIcons.house),
  AppTabItem(label: '答疑', icon: LucideIcons.messageCircleQuestion),
  AppTabItem(label: '错题库', icon: LucideIcons.bookOpen),
  AppTabItem(label: '计划', icon: LucideIcons.calendarCheck),
  AppTabItem(label: '我的', icon: LucideIcons.user),
];

/// DESIGN.md 6.8 底部 Tab：高 56 + 安全区、白底、顶部 1px divider、
/// 图标 24、文字 11；未选中 text-tertiary，选中 primary-deep。
class AppBottomNav extends StatelessWidget {
  const AppBottomNav({
    super.key,
    required this.currentIndex,
    required this.onTap,
  });

  /// DESIGN.md 6.8：Tab 高度（不含安全区），Toast 定位也以此为准。
  static const double height = 56;

  final int currentIndex;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final double safeBottom = MediaQuery.paddingOf(context).bottom;

    return Container(
      height: height + safeBottom,
      padding: EdgeInsets.only(bottom: safeBottom),
      decoration: const BoxDecoration(
        color: AppColors.bg,
        border: Border(top: BorderSide(color: AppColors.divider)),
      ),
      child: Row(
        children: <Widget>[
          for (int index = 0; index < appTabs.length; index++)
            Expanded(
              child: _AppTabButton(
                item: appTabs[index],
                selected: index == currentIndex,
                onTap: () => onTap(index),
              ),
            ),
        ],
      ),
    );
  }
}

class _AppTabButton extends StatelessWidget {
  const _AppTabButton({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final AppTabItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Color color = selected
        ? AppColors.primaryDeep
        : AppColors.textTertiary;

    return Semantics(
      selected: selected,
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(item.icon, size: 24, color: color),
            const SizedBox(height: 4),
            Text(
              item.label,
              style: AppTextStyles.caption.copyWith(color: color),
            ),
          ],
        ),
      ),
    );
  }
}
