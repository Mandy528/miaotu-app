import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/ui/app_primary_button.dart';
import '../../../../core/ui/app_text_field.dart';
import '../../../../core/ui/design_tokens.dart';

/// P-14 导入来源（SPEC M8 2.2）：拍照 / 相册 / 粘贴文字。
enum NoteImportAction { camera, album, text }

/// DESIGN.md 6.10 底部弹层：导入来源三选一，取消不改动任何数据。
Future<NoteImportAction?> showNoteImportSheet(BuildContext context) {
  return showModalBottomSheet<NoteImportAction>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (BuildContext sheetContext) => _NoteImportSheet(
      onSelected: (NoteImportAction action) =>
          Navigator.of(sheetContext).pop(action),
      onCancel: () => Navigator.of(sheetContext).pop(),
    ),
  );
}

/// 粘贴文字：多行输入后发起整理，取消返回 null。
Future<String?> showNoteTextSheet(BuildContext context) {
  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (BuildContext sheetContext) => const _NoteTextSheet(),
  );
}

/// 删除的二次确认（DESIGN.md 6.19）：文案写明不可恢复，主按钮 error 底。
Future<bool> showNoteDeleteSheet(BuildContext context) async {
  final bool? confirmed = await showModalBottomSheet<bool>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (BuildContext sheetContext) => _NoteSheetFrame(
      title: '删除这篇笔记',
      message: '删除后不可恢复，标题、分节与关键词都会一起消失。',
      actionKey: 'note-delete-confirm',
      actionLabel: '删除',
      actionBackground: AppColors.error,
      actionForeground: AppColors.bg,
      cancelKey: 'note-delete-cancel',
      onConfirm: () => Navigator.of(sheetContext).pop(true),
      onCancel: () => Navigator.of(sheetContext).pop(false),
    ),
  );
  return confirmed ?? false;
}

/// 未保存返回：放弃本次修改或继续编辑（SPEC M8 2.3）。
Future<bool> showNoteDiscardSheet(BuildContext context) async {
  final bool? discarded = await showModalBottomSheet<bool>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (BuildContext sheetContext) => _NoteSheetFrame(
      title: '放弃本次修改？',
      message: '离开后这次编辑不会保存。',
      actionKey: 'note-discard-confirm',
      actionLabel: '放弃',
      cancelKey: 'note-discard-cancel',
      cancelLabel: '继续编辑',
      onConfirm: () => Navigator.of(sheetContext).pop(true),
      onCancel: () => Navigator.of(sheetContext).pop(false),
    ),
  );
  return discarded ?? false;
}

class _NoteImportSheet extends StatelessWidget {
  const _NoteImportSheet({required this.onSelected, required this.onCancel});

  final ValueChanged<NoteImportAction> onSelected;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final double safeBottom = MediaQuery.paddingOf(context).bottom;

    return Container(
      padding: EdgeInsets.only(bottom: safeBottom + 24),
      decoration: const BoxDecoration(
        color: AppColors.bg,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadius.sheetTop),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const SizedBox(height: 8),
          Container(
            width: 32,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.divider,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 12),
          const Text('导入资料', style: AppTextStyles.navEmphasis),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
            child: Column(
              children: <Widget>[
                _NoteActionRow(
                  actionKey: 'note-import-camera',
                  icon: LucideIcons.camera,
                  label: '拍照',
                  onTap: () => onSelected(NoteImportAction.camera),
                ),
                _NoteActionRow(
                  actionKey: 'note-import-album',
                  icon: LucideIcons.image,
                  label: '从相册选择',
                  onTap: () => onSelected(NoteImportAction.album),
                ),
                _NoteActionRow(
                  actionKey: 'note-import-text',
                  icon: LucideIcons.clipboardType,
                  label: '粘贴文字',
                  onTap: () => onSelected(NoteImportAction.text),
                ),
              ],
            ),
          ),
          Semantics(
            button: true,
            child: GestureDetector(
              key: const ValueKey<String>('note-import-cancel'),
              behavior: HitTestBehavior.opaque,
              onTap: onCancel,
              child: Container(
                height: 48,
                margin: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
                alignment: Alignment.center,
                child: Text(
                  '取消',
                  style: AppTextStyles.body.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NoteTextSheet extends StatefulWidget {
  const _NoteTextSheet();

  @override
  State<_NoteTextSheet> createState() => _NoteTextSheetState();
}

class _NoteTextSheetState extends State<_NoteTextSheet> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final String text = _controller.text.trim();
    if (text.isEmpty) {
      return;
    }
    Navigator.of(context).pop(text);
  }

  @override
  Widget build(BuildContext context) {
    final double safeBottom = MediaQuery.paddingOf(context).bottom;
    final double keyboard = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: Container(
        padding: EdgeInsets.only(bottom: safeBottom + 24),
        decoration: const BoxDecoration(
          color: AppColors.bg,
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadius.sheetTop),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const SizedBox(height: 8),
            Container(
              width: 32,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.divider,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 12),
            const Text('粘贴文字', style: AppTextStyles.navEmphasis),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
              child: AppTextField(
                key: const ValueKey<String>('note-text-input'),
                label: '资料内容',
                hint: '把课本或笔记里的一段文字粘贴进来',
                controller: _controller,
                minLines: 4,
                maxLines: 8,
              ),
            ),
            const SizedBox(height: AppSpacing.page),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
              child: AppPrimaryButton(
                key: const ValueKey<String>('note-text-submit'),
                label: '开始整理',
                expand: true,
                onPressed: _submit,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 二次确认弹层共用的骨架：标题 17、说明 15 text-secondary、主按钮 + 取消。
class _NoteSheetFrame extends StatelessWidget {
  const _NoteSheetFrame({
    required this.title,
    required this.message,
    required this.actionKey,
    required this.actionLabel,
    required this.cancelKey,
    required this.onConfirm,
    required this.onCancel,
    this.actionBackground,
    this.actionForeground,
    this.cancelLabel = '取消',
  });

  final String title;
  final String message;
  final String actionKey;
  final String actionLabel;
  final String cancelKey;
  final String cancelLabel;
  final Color? actionBackground;
  final Color? actionForeground;
  final VoidCallback onConfirm;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final double safeBottom = MediaQuery.paddingOf(context).bottom;

    return Container(
      padding: EdgeInsets.only(bottom: safeBottom + 24),
      decoration: const BoxDecoration(
        color: AppColors.bg,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadius.sheetTop),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const SizedBox(height: 8),
          Container(
            width: 32,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.divider,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 12),
          Text(title, style: AppTextStyles.navEmphasis),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: AppTextStyles.body.copyWith(color: AppColors.textSecondary),
            ),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
            child: AppPrimaryButton(
              key: ValueKey<String>(actionKey),
              label: actionLabel,
              expand: true,
              background: actionBackground,
              foreground: actionForeground,
              onPressed: onConfirm,
            ),
          ),
          Semantics(
            button: true,
            child: GestureDetector(
              key: ValueKey<String>(cancelKey),
              behavior: HitTestBehavior.opaque,
              onTap: onCancel,
              child: Container(
                height: 48,
                margin: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
                alignment: Alignment.center,
                child: Text(
                  cancelLabel,
                  style: AppTextStyles.body.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NoteActionRow extends StatelessWidget {
  const _NoteActionRow({
    required this.actionKey,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final String actionKey;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: GestureDetector(
        key: ValueKey<String>(actionKey),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          height: 56,
          child: Row(
            children: <Widget>[
              Icon(icon, size: 20, color: AppColors.textPrimary),
              const SizedBox(width: 12),
              Text(label, style: AppTextStyles.body),
            ],
          ),
        ),
      ),
    );
  }
}
