import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/ui/app_primary_button.dart';
import '../../../../core/ui/app_text_field.dart';
import '../../../../core/ui/app_toast.dart';
import '../../../../core/ui/design_tokens.dart';
import '../../../wrong_book/application/wrong_book_controller.dart';
import '../../../wrong_book/domain/wrong_question.dart';

/// 打开选择分类弹层，返回完成录入的分类名；取消返回 null（SPEC M3 2.3）。
Future<String?> showCategorySheet(
  BuildContext context, {
  required WrongQuestionDraft draft,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (BuildContext context) => CategorySheet(draft: draft),
  );
}

/// 错题库页直接新建分类：只显示新建区，返回新分类名。
Future<String?> showCreateCategorySheet(BuildContext context) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (BuildContext context) => const CategorySheet(),
  );
}

/// DESIGN.md 6.10 底部弹层：白底、顶部圆角 20、把手 32×4、标题 17 居中。
/// 有分类时列出全部分类与题数；无分类时只显示新建区，不能跳过（SPEC M3 2.3）。
class CategorySheet extends ConsumerStatefulWidget {
  const CategorySheet({super.key, this.draft});

  /// 为 null 表示只新建分类（错题库入口）；非 null 表示录入流程。
  final WrongQuestionDraft? draft;

  @override
  ConsumerState<CategorySheet> createState() => _CategorySheetState();
}

class _CategorySheetState extends ConsumerState<CategorySheet> {
  final TextEditingController _nameController = TextEditingController();
  late bool _creating;
  String? _nameError;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    // 无分类时只显示新建区，不能跳过（SPEC M3 2.3）。
    _creating =
        widget.draft == null ||
        !ref.read(wrongBookControllerProvider).hasCategories;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _selectCategory(WrongCategory category) async {
    final WrongQuestionDraft? draft = widget.draft;
    if (draft == null) {
      Navigator.of(context).pop(category.name);
      return;
    }
    if (_saving) {
      return;
    }
    setState(() => _saving = true);
    final bool saved = await ref
        .read(wrongBookControllerProvider.notifier)
        .saveQuestion(categoryId: category.id, draft: draft);
    if (!mounted) {
      return;
    }
    if (saved) {
      Navigator.of(context).pop(category.name);
      return;
    }
    setState(() => _saving = false);
    ref.read(toastControllerProvider.notifier).show('录入失败，请重试');
  }

  Future<void> _createCategory() async {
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
      await ref
          .read(wrongBookControllerProvider.notifier)
          .createCategory(name);
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() => _saving = false);
      ref.read(toastControllerProvider.notifier).show('新建分类失败，请重试');
      return;
    }
    if (!mounted) {
      return;
    }
    _nameController.clear();
    if (widget.draft == null) {
      Navigator.of(context).pop(name);
      return;
    }
    // 新建后分类出现在列表里，直接可选中完成录入（SPEC M3 2.3）。
    setState(() {
      _creating = false;
      _saving = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final List<WrongCategory> categories = ref.watch(
      wrongBookControllerProvider.select(
        (WrongBookState state) => state.categories,
      ),
    );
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
            Text(
              widget.draft == null ? '新建分类' : '选择分类',
              style: AppTextStyles.navEmphasis,
            ),
            const SizedBox(height: 4),
            if (_creating) _buildCreateForm() else _buildCategoryList(categories),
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
            key: const ValueKey<String>('category-name'),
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
            key: const ValueKey<String>('category-create-submit'),
            label: '新建',
            expand: true,
            onPressed: _createCategory,
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryList(List<WrongCategory> categories) {
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.5,
      ),
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
        children: <Widget>[
          for (final WrongCategory category in categories)
            _CategoryRow(
              key: ValueKey<String>('category-row-${category.id}'),
              name: category.name,
              questionCount: category.questionCount,
              onTap: () => _selectCategory(category),
            ),
          Semantics(
            button: true,
            child: GestureDetector(
              key: const ValueKey<String>('category-create'),
              behavior: HitTestBehavior.opaque,
              onTap: _saving
                  ? null
                  : () => setState(() => _creating = true),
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
              Text(
                '$questionCount 题',
                style: AppTextStyles.auxiliaryTertiary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
