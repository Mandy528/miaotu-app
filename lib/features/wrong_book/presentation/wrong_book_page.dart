import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/ui/app_card.dart';
import '../../../core/ui/app_ip_image.dart';
import '../../../core/ui/app_list_row.dart';
import '../../../core/ui/app_primary_button.dart';
import '../../../core/ui/app_toast.dart';
import '../../../core/ui/app_top_nav.dart';
import '../../../core/ui/design_tokens.dart';
import '../../qa/presentation/widgets/category_sheet.dart';
import '../application/wrong_book_controller.dart';
import '../domain/wrong_question.dart';

/// P-04 错题库（SPEC M3 2.2）：分类列表（名称 + 题数 + 箭头）+ 右下新建按钮；
/// 无分类时为空状态。题数每次进入都重新聚合。
class WrongBookPage extends ConsumerStatefulWidget {
  const WrongBookPage({super.key});

  @override
  ConsumerState<WrongBookPage> createState() => _WrongBookPageState();
}

class _WrongBookPageState extends ConsumerState<WrongBookPage> {
  @override
  void initState() {
    super.initState();
    Future<void>.microtask(
      () => ref.read(wrongBookControllerProvider.notifier).reload(),
    );
  }

  Future<void> _createCategory() async {
    final String? name = await showCreateCategorySheet(context);
    if (name == null || !mounted) {
      return;
    }
    ref.read(toastControllerProvider.notifier).show('已新建「$name」');
  }

  @override
  Widget build(BuildContext context) {
    final WrongBookState state = ref.watch(wrongBookControllerProvider);

    return SafeArea(
      bottom: false,
      child: Column(
        children: <Widget>[
          const AppTopNav(title: '错题库'),
          Expanded(
            child: state.loading
                ? const SizedBox.shrink()
                : state.failed
                ? const _WrongBookFailed()
                : state.hasCategories
                ? _CategoryListView(
                    categories: state.categories,
                    onCreate: _createCategory,
                  )
                : _WrongBookEmpty(onCreate: _createCategory),
          ),
        ],
      ),
    );
  }
}

class _CategoryListView extends StatelessWidget {
  const _CategoryListView({required this.categories, required this.onCreate});

  final List<WrongCategory> categories;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: <Widget>[
        ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.page,
            8,
            AppSpacing.page,
            88,
          ),
          children: <Widget>[
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: <Widget>[
                  for (int index = 0; index < categories.length; index++)
                    AppListRow(
                      key: ValueKey<String>(
                        'wrong-category-${categories[index].id}',
                      ),
                      title: categories[index].name,
                      meta: '${categories[index].questionCount} 题',
                      showDivider: index < categories.length - 1,
                      onTap: () => context.push(
                        '/wrong-book/questions/${categories[index].id}',
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
        Positioned(
          right: AppSpacing.page,
          bottom: AppSpacing.page,
          child: Semantics(
            button: true,
            label: '新建分类',
            child: GestureDetector(
              key: const ValueKey<String>('wrong-book-create'),
              behavior: HitTestBehavior.opaque,
              onTap: onCreate,
              child: Container(
                width: 56,
                height: 56,
                decoration: const BoxDecoration(
                  color: AppColors.primary,
                  shape: BoxShape.circle,
                  boxShadow: AppShadows.fab,
                ),
                child: const Icon(
                  LucideIcons.plus,
                  size: 24,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// DESIGN.md 6.13 空状态：IP 120 + 「还没有分类」+ 说明 + 主按钮。
class _WrongBookEmpty extends StatelessWidget {
  const _WrongBookEmpty({required this.onCreate});

  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        8,
        AppSpacing.page,
        AppSpacing.page,
      ),
      children: <Widget>[
        AppCard(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.card,
            vertical: 32,
          ),
          child: Column(
            children: <Widget>[
              const AppIpImage(variant: AppIpVariant.shoulder, size: 120),
              const SizedBox(height: AppSpacing.page),
              const Text('还没有分类', style: AppTextStyles.bodyMedium),
              const SizedBox(height: 8),
              const Text(
                '先建一个分类，再把错题收进去',
                style: AppTextStyles.auxiliaryTertiary,
              ),
              const SizedBox(height: 24),
              AppPrimaryButton(label: '新建分类', onPressed: onCreate),
            ],
          ),
        ),
      ],
    );
  }
}

/// 数据库打不开（含迁移失败）：明确报错并允许重试，不静默当成空分类。
class _WrongBookFailed extends ConsumerWidget {
  const _WrongBookFailed();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        8,
        AppSpacing.page,
        AppSpacing.page,
      ),
      children: <Widget>[
        AppCard(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.card,
            vertical: 32,
          ),
          child: Column(
            children: <Widget>[
              const Text('数据初始化失败', style: AppTextStyles.bodyMedium),
              const SizedBox(height: 8),
              const Text(
                '错题数据无法打开，请重启应用后重试。',
                textAlign: TextAlign.center,
                style: AppTextStyles.auxiliaryTertiary,
              ),
              const SizedBox(height: 24),
              AppPrimaryButton(
                label: '重试',
                onPressed: () =>
                    ref.read(wrongBookControllerProvider.notifier).reload(),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
