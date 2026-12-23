import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'app_motion.dart';
import 'design_tokens.dart';

/// 一条长按动作：普通动作浅灰底，[destructive] 为浅红底 + error 文字。
@immutable
class AppAction {
  const AppAction({
    required this.id,
    required this.label,
    required this.onTap,
    this.destructive = false,
    this.enabled = true,
  });

  /// 组件 key 后缀：`action-<id>`。
  final String id;
  final String label;
  final VoidCallback onTap;
  final bool destructive;

  /// 条件不满足时置灰不可点（例如计划已过期时的改日期）。
  final bool enabled;
}

/// DESIGN.md 6.20 长按操作条：笔记 / 错题 / 计划任务共用一套，只替换动作集。
/// 自底部上浮 220 ms，顶部一行说明「长按选中 N 项」，下方动作 + 最右 × 关闭。
class AppActionBar extends StatefulWidget {
  const AppActionBar({
    super.key,
    required this.title,
    required this.actions,
    required this.onClose,
    this.selectionCount = 1,
  });

  /// 当前选中条目的标题。
  final String title;
  final List<AppAction> actions;
  final VoidCallback onClose;
  final int selectionCount;

  @override
  State<AppActionBar> createState() => _AppActionBarState();
}

class _AppActionBarState extends State<AppActionBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: AppMotion.actionBar,
  );
  late final Animation<Offset> _offset = Tween<Offset>(
    begin: const Offset(0, 1),
    end: Offset.zero,
  ).animate(CurvedAnimation(parent: _controller, curve: AppMotion.enterCurve));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 减少动态时直接落位，不做上浮。
    _controller.duration = AppMotion.oneShot(context, AppMotion.actionBar);
    if (_controller.isAnimating || _controller.value > 0) {
      return;
    }
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SlideTransition(
      position: _offset,
      child: Semantics(
        container: true,
        label: '长按操作条',
        child: Container(
          key: const ValueKey<String>('action-bar'),
          padding: EdgeInsets.fromLTRB(
            12,
            10,
            12,
            12 + MediaQuery.paddingOf(context).bottom,
          ),
          decoration: const BoxDecoration(
            color: AppColors.bg,
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(AppRadius.sheetTop),
            ),
            boxShadow: AppShadows.selected,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 2, 4, 10),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        widget.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.auxiliaryTertiary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      '长按选中 ${widget.selectionCount} 项',
                      style: AppTextStyles.auxiliaryTertiary,
                    ),
                  ],
                ),
              ),
              Row(
                children: <Widget>[
                  for (final AppAction action in widget.actions)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: _ActionButton(action: action),
                      ),
                    ),
                  Semantics(
                    button: true,
                    label: '关闭操作条',
                    child: GestureDetector(
                      key: const ValueKey<String>('action-close'),
                      behavior: HitTestBehavior.opaque,
                      onTap: widget.onClose,
                      child: Container(
                        width: 44,
                        height: 44,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppColors.bgGroup,
                          borderRadius: BorderRadius.circular(AppRadius.control),
                        ),
                        child: const Icon(
                          LucideIcons.x,
                          size: 20,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({required this.action});

  final AppAction action;

  @override
  Widget build(BuildContext context) {
    final Color foreground = !action.enabled
        ? AppColors.textTertiary
        : action.destructive
        ? AppColors.error
        : AppColors.textPrimary;
    final Color background = action.destructive && action.enabled
        ? AppColors.errorSoft
        : AppColors.bgGroup;

    return Semantics(
      button: true,
      enabled: action.enabled,
      child: GestureDetector(
        key: ValueKey<String>('action-${action.id}'),
        behavior: HitTestBehavior.opaque,
        onTap: action.enabled ? action.onTap : null,
        child: Container(
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(AppRadius.control),
          ),
          child: Text(
            action.label,
            style: AppTextStyles.body.copyWith(color: foreground),
          ),
        ),
      ),
    );
  }
}
