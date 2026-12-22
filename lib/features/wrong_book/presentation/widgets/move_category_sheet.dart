import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/ui/app_primary_button.dart';
import '../../../../core/ui/app_text_field.dart';
import '../../../../core/ui/app_toast.dart';
import '../../../../core/ui/design_tokens.dart';
import '../../application/wrong_book_controller.dart';
import '../../domain/wrong_question.dart';

/// 移动到其他分类（SPEC M6 2.4）：复用底部弹层，返回目标分类 id。
/// 只列出当前分类以外的分类；没有其他分类时只显示新建区。
Future<int?> showMoveCategorySheet(
  BuildContext context, {
  required int currentCategoryId,
}) {
  return showModalBottomSheet<int>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (BuildContext sheetContext) => _MoveCategorySheet(
      currentCategoryId: currentCategoryId,
    ),
  );
}

class _MoveCategorySheet extends ConsumerStatefulWidget {
  const _MoveCategorySheet({required this.currentCategoryId});

  final int currentCategoryId;

  @override
  ConsumerState<_MoveCategorySheet> createState() => _MoveCategorySheetState();
}

class _MoveCategorySheetState extends ConsumerState<_MoveCategorySheet> {
  final TextEditingController _nameController = TextEditingController();
  bool _creating = false;
  bool _saving = false;
  String? _nameError;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _createCategory() async {
    if (_saving) {
      return;
    }
    final String name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _nameError = '请输入分类名称');
      return;
    }
    setState(() {
      _nameError = null;
      _saving = true;
    });
    try {
      final int id = await ref
          .read(wrongBookControllerProvider.notifier)
          .createCategory(name);
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(id);
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() => _saving = false);
      ref.read(toastControllerProvider.notifier).show('新建分类失败，请重试');
    }
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<WrongCategory>> categories = ref.watch(
      wrongCategoriesProvider,
    );
    final List<WrongCategory> others = (categories.value ?? <WrongCategory>[])
        .where((WrongCategory item) => item.id != widget.currentCategoryId)
        .toList();
    final bool showCreate = _creating || others.isEmpty;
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
            const Text('移动到其他分类', style: AppTextStyles.navEmphasis),
            const SizedBox(height: 4),
            if (showCreate)
              _buildCreateForm()
            else
              _buildCategoryList(others),
          ],
        ),
      ),
    );
  }

  Widget _buildCreateForm() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const SizedBox(height: 12),
          AppTextField(
            key: const ValueKey<String>('move-create-name'),
            label: '分类名称',
            hint: '例如：考研英语',
            controller: _nameController,
            errorText: _nameError,
            onChanged: (_) {
              if (_nameError != null) {
                setState(() => _nameError = null);
              }
            },
          ),
          const SizedBox(height: AppSpacing.page),
          AppPrimaryButton(
            key: const ValueKey<String>('move-create-submit'),
            label: '新建并移动',
            expand: true,
            onPressed: _createCategory,
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryList(List<WrongCategory> others) {
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.5,
      ),
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
        children: <Widget>[
          for (final WrongCategory category in others)
            _CategoryRow(
              key: ValueKey<String>('move-category-${category.id}'),
              name: category.name,
              questionCount: category.questionCount,
              onTap: () => Navigator.of(context).pop(category.id),
            ),
          Semantics(
            button: true,
            child: GestureDetector(
              key: const ValueKey<String>('move-create'),
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _creating = true),
              child: SizedBox(
                height: 52,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Row(
                    children: <Widget>[
                      const Icon(
                        LucideIcons.plus,
                        size: 18,
                        color: AppColors.primaryDeep,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '新建分类',
                        style: AppTextStyles.bodyMedium.copyWith(
                          color: AppColors.primaryDeep,
                        ),
                      ),
                    ],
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

/// 分类行：高 52、名称 15、右侧题数 13，行间 1px 分隔线。
class _CategoryRow extends StatelessWidget {
  const _CategoryRow({
    super.key,
    required this.name,
    required this.questionCount,
    required this.onTap,
  });

  final String name;
  final int questionCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: AppColors.divider)),
          ),
          child: Row(
            children: <Widget>[
              Expanded(child: Text(name, style: AppTextStyles.body)),
              Text('$questionCount 题', style: AppTextStyles.auxiliaryTertiary),
            ],
          ),
        ),
      ),
    );
  }
}
