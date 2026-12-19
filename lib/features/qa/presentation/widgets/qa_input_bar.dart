import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/ui/design_tokens.dart';

/// DESIGN.md 6.17 底部输入栏：高 64、白底、顶部 1px 分隔线、左右 12、元素间距 8；
/// 拍照与相册各 40×40；输入框高 40、圆角 12、底 bg-group；
/// 发送按钮 40 全圆，空输入或解答中置灰。
class QaInputBar extends StatelessWidget {
  const QaInputBar({
    super.key,
    required this.controller,
    required this.canSend,
    required this.onSend,
    required this.onPickCamera,
    required this.onPickAlbum,
  });

  final TextEditingController controller;
  final bool canSend;
  final VoidCallback onSend;
  final VoidCallback onPickCamera;
  final VoidCallback onPickAlbum;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: AppInputBar.height,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: const BoxDecoration(
        color: AppColors.bg,
        border: Border(top: BorderSide(color: AppColors.divider)),
      ),
      child: Row(
        children: <Widget>[
          _QaIconAction(
            key: const ValueKey<String>('qa-camera'),
            icon: LucideIcons.camera,
            label: '拍照',
            onTap: onPickCamera,
          ),
          const SizedBox(width: 8),
          _QaIconAction(
            key: const ValueKey<String>('qa-album'),
            icon: LucideIcons.image,
            label: '相册',
            onTap: onPickAlbum,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Container(
              height: AppInputBar.fieldHeight,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: AppColors.bgGroup,
                borderRadius: BorderRadius.circular(AppRadius.control),
              ),
              child: Center(
                child: TextField(
                  key: const ValueKey<String>('qa-input'),
                  controller: controller,
                  style: AppTextStyles.body,
                  cursorColor: AppColors.primaryDeep,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) {
                    if (canSend) {
                      onSend();
                    }
                  },
                  decoration: InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    hintText: '输入题目',
                    hintStyle: AppTextStyles.body.copyWith(
                      color: AppColors.textTertiary,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          _QaSendButton(enabled: canSend, onTap: onSend),
        ],
      ),
    );
  }
}

/// 拍照 / 相册图标按钮：40×40、22 号线性图标。
class _QaIconAction extends StatelessWidget {
  const _QaIconAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: AppInputBar.actionSize,
          height: AppInputBar.actionSize,
          child: Icon(icon, size: 22, color: AppColors.textSecondary),
        ),
      ),
    );
  }
}

/// 发送按钮：可用时 primary 底 + 深色图标，否则 primary-soft 底 + 三级图标。
class _QaSendButton extends StatelessWidget {
  const _QaSendButton({required this.enabled, required this.onTap});

  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: enabled,
      label: '发送',
      child: GestureDetector(
        key: const ValueKey<String>('qa-send'),
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? onTap : null,
        child: Container(
          width: AppInputBar.actionSize,
          height: AppInputBar.actionSize,
          decoration: BoxDecoration(
            color: enabled ? AppColors.primary : AppColors.primarySoft,
            shape: BoxShape.circle,
          ),
          child: Icon(
            LucideIcons.arrowUp,
            size: 20,
            color: enabled ? AppColors.textPrimary : AppColors.textTertiary,
          ),
        ),
      ),
    );
  }
}
