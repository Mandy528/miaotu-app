import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/ui/app_motion.dart';
import '../../../../core/ui/design_tokens.dart';

/// DESIGN.md 6.20 / SPEC M10 2.4 输入框改版：单容器双行。
/// 上行输入 + 36 圆形发送；下行「拍照 / 相册」胶囊 + 右侧「回车发送」提示。
/// 获焦时容器上浮 4 px 并出现 primary-deep 细边框；空输入或解答中发送不可点。
class QaInputBar extends StatefulWidget {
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
  State<QaInputBar> createState() => _QaInputBarState();
}

class _QaInputBarState extends State<QaInputBar> {
  final FocusNode _focus = FocusNode();
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocusChanged);
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocusChanged);
    _focus.dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    if (_focused == _focus.hasFocus) {
      return;
    }
    setState(() => _focused = _focus.hasFocus);
  }

  @override
  Widget build(BuildContext context) {
    final Duration duration = AppMotion.oneShot(context, AppMotion.focus);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: AnimatedContainer(
        key: const ValueKey<String>('qa-input-container'),
        duration: duration,
        curve: AppMotion.enterCurve,
        transform: Matrix4.translationValues(
          0,
          _focused ? -AppMotion.focusLift : 0,
          0,
        ),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
        decoration: BoxDecoration(
          color: AppColors.bg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: _focused ? AppColors.primaryDeep : AppColors.divider,
          ),
          boxShadow: AppShadows.card,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: TextField(
                    key: const ValueKey<String>('qa-input'),
                    controller: widget.controller,
                    focusNode: _focus,
                    style: AppTextStyles.body,
                    cursorColor: AppColors.primaryDeep,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) {
                      if (widget.canSend) {
                        widget.onSend();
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
                const SizedBox(width: 8),
                _QaSendButton(enabled: widget.canSend, onTap: widget.onSend),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                _QaPill(
                  key: const ValueKey<String>('qa-camera'),
                  icon: LucideIcons.camera,
                  label: '拍照',
                  onTap: widget.onPickCamera,
                ),
                const SizedBox(width: 8),
                _QaPill(
                  key: const ValueKey<String>('qa-album'),
                  icon: LucideIcons.image,
                  label: '相册',
                  onTap: widget.onPickAlbum,
                ),
                const Spacer(),
                const Text('回车发送', style: AppTextStyles.auxiliaryTertiary),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 下行胶囊：高 28、圆角 999、1 px divider 边框。
class _QaPill extends StatelessWidget {
  const _QaPill({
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
        child: Container(
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: AppColors.bg,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(color: AppColors.divider),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(icon, size: 14, color: AppColors.textSecondary),
              const SizedBox(width: 4),
              Text(
                label,
                style: AppTextStyles.auxiliary.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 发送按钮：可用时 primary-deep 底 + 白色箭头，否则 primary-soft 底 + 三级图标。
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
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: enabled ? AppColors.primaryDeep : AppColors.primarySoft,
            shape: BoxShape.circle,
          ),
          child: Icon(
            LucideIcons.arrowUp,
            size: 18,
            color: enabled ? AppColors.bg : AppColors.textTertiary,
          ),
        ),
      ),
    );
  }
}
