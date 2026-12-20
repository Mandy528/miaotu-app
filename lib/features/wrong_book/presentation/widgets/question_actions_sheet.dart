import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/ui/app_primary_button.dart';
import '../../../../core/ui/design_tokens.dart';

/// P-06 整理动作（DESIGN.md 6.19 更多操作弹层）。
enum QuestionAction {
  move('移动到其他分类'),
  toggleMastered('标记为已掌握'),
  delete('删除这道题');

  const QuestionAction(this.label);

  final String label;
}

/// 更多操作弹层：行高 56、图标 20 + 文字 15，删除行文字与图标 error，底部「取消」。
Future<QuestionAction?> showQuestionActionsSheet(
  BuildContext context, {
  required bool mastered,
}) {
  return showModalBottomSheet<QuestionAction>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (BuildContext sheetContext) => _QuestionActionsSheet(
      mastered: mastered,
      onSelected: (QuestionAction action) =>
          Navigator.of(sheetContext).pop(action),
      onCancel: () => Navigator.of(sheetContext).pop(),
    ),
  );
}

/// 删除的二次确认（DESIGN.md 6.19 二次确认）：文案写明不可恢复，主按钮用 error 底。
Future<bool> showDeleteQuestionSheet(BuildContext context) async {
  final bool? confirmed = await showModalBottomSheet<bool>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (BuildContext sheetContext) => _DeleteQuestionSheet(
      onConfirm: () => Navigator.of(sheetContext).pop(true),
      onCancel: () => Navigator.of(sheetContext).pop(false),
    ),
  );
  return confirmed ?? false;
}

class _QuestionActionsSheet extends StatelessWidget {
  const _QuestionActionsSheet({
    required this.mastered,
    required this.onSelected,
    required this.onCancel,
  });

  final bool mastered;
  final ValueChanged<QuestionAction> onSelected;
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
          const Text('更多操作', style: AppTextStyles.navEmphasis),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
            child: Column(
              children: <Widget>[
                _ActionRow(
                  actionKey: 'action-move',
                  icon: LucideIcons.folderInput,
                  label: QuestionAction.move.label,
                  onTap: () => onSelected(QuestionAction.move),
                ),
                _ActionRow(
                  actionKey: 'action-toggle-mastered',
                  icon: mastered
                      ? LucideIcons.circleOff
                      : LucideIcons.circleCheck,
                  label: mastered ? '取消已掌握' : QuestionAction.toggleMastered.label,
                  onTap: () => onSelected(QuestionAction.toggleMastered),
                ),
                _ActionRow(
                  actionKey: 'action-delete',
                  icon: LucideIcons.trash2,
                  label: QuestionAction.delete.label,
                  color: AppColors.error,
                  onTap: () => onSelected(QuestionAction.delete),
                ),
              ],
            ),
          ),
          Semantics(
            button: true,
            child: GestureDetector(
              key: const ValueKey<String>('action-cancel'),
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

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.actionKey,
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
  });

  final String actionKey;
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final Color effective = color ?? AppColors.textPrimary;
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
              Icon(icon, size: 20, color: effective),
              const SizedBox(width: 12),
              Text(
                label,
                style: AppTextStyles.body.copyWith(color: effective),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DeleteQuestionSheet extends StatelessWidget {
  const _DeleteQuestionSheet({
    required this.onConfirm,
    required this.onCancel,
  });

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
          const Text('删除这道题', style: AppTextStyles.navEmphasis),
          const SizedBox(height: 8),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: AppSpacing.page),
            child: Text(
              '删除后不可恢复，这道题的答案、知识点与相似例题都会一起消失。',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w400,
                height: 1.5,
                letterSpacing: 0,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
            child: AppPrimaryButton(
              key: const ValueKey<String>('delete-confirm'),
              label: '删除',
              expand: true,
              background: AppColors.error,
              foreground: AppColors.bg,
              onPressed: onConfirm,
            ),
          ),
          Semantics(
            button: true,
            child: GestureDetector(
              key: const ValueKey<String>('delete-cancel'),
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
