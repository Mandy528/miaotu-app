import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/providers.dart';
import '../../../core/media/question_image_picker.dart';
import '../../../core/ui/app_card.dart';
import '../../../core/ui/app_ip_image.dart';
import '../../../core/ui/app_list_row.dart';
import '../../../core/ui/app_motion.dart';
import '../../../core/ui/app_primary_button.dart';
import '../../../core/ui/app_text_field.dart';
import '../../../core/ui/app_toast.dart';
import '../../../core/ui/app_top_nav.dart';
import '../../../core/ui/design_tokens.dart';
import '../../profile/application/ai_config_focus.dart';
import '../../qa/application/qa_controller.dart';
import '../../qa/presentation/widgets/category_sheet.dart';
import '../application/wrong_book_controller.dart';
import '../domain/wrong_question.dart';

/// P-04 错题库（SPEC M3 2.2 / M10 2.3）：分类列表 + 右下「＋」浮出菜单。
/// 「录入错题」复用答疑链路：取到图片或文字后直接发问，再在回答卡上录入错题库。
class WrongBookPage extends ConsumerStatefulWidget {
  const WrongBookPage({super.key});

  @override
  ConsumerState<WrongBookPage> createState() => _WrongBookPageState();
}

class _WrongBookPageState extends ConsumerState<WrongBookPage> {
  bool _menuOpen = false;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(
      () => ref.read(wrongBookControllerProvider.notifier).reload(),
    );
  }

  void _toggleMenu() {
    setState(() => _menuOpen = !_menuOpen);
  }

  void _closeMenu() {
    if (_menuOpen) {
      setState(() => _menuOpen = false);
    }
  }

  Future<void> _createCategory() async {
    _closeMenu();
    final String? name = await showCreateCategorySheet(context);
    if (name == null || !mounted) {
      return;
    }
    ref.read(toastControllerProvider.notifier).show('已新建「$name」');
  }

  /// 录入错题：先从底部弹层选来源，再按答疑链路直接发问并切到答疑页。
  Future<void> _intakeQuestion() async {
    _closeMenu();
    final _IntakeSource? source = await showModalBottomSheet<_IntakeSource>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) => _IntakeSheet(
        onSelected: (_IntakeSource value) =>
            Navigator.of(sheetContext).pop(value),
        onCancel: () => Navigator.of(sheetContext).pop(),
      ),
    );
    if (source == null || !mounted) {
      return;
    }
    switch (source) {
      case _IntakeSource.camera:
      case _IntakeSource.album:
        await _intakeImage(
          source == _IntakeSource.camera
              ? QuestionImageSource.camera
              : QuestionImageSource.album,
        );
      case _IntakeSource.text:
        await _intakeText();
    }
  }

  Future<void> _intakeImage(QuestionImageSource source) async {
    final PickedQuestionImage? picked = await ref
        .read(appDependenciesProvider)
        .imagePicker
        .pick(source);
    if (picked == null || !mounted) {
      return;
    }
    // 答疑页的图标位置不同，这里先切过去再发问，回答卡上可录入错题库。
    context.go('/qa');
    final QaSendResult result = await ref
        .read(qaControllerProvider.notifier)
        .sendImage(
          bytes: picked.bytes,
          source: source == QuestionImageSource.camera
              ? WrongQuestionSource.photo
              : WrongQuestionSource.album,
        );
    if (!mounted) {
      return;
    }
    if (result == QaSendResult.needsAiConfig) {
      guideToAiConfig(context, ref);
    }
  }

  Future<void> _intakeText() async {
    final String? text = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) => _IntakeTextSheet(
        onSubmit: (String value) => Navigator.of(sheetContext).pop(value),
      ),
    );
    if (text == null || !mounted) {
      return;
    }
    context.go('/qa');
    final QaSendResult result = await ref
        .read(qaControllerProvider.notifier)
        .sendText(text);
    if (!mounted) {
      return;
    }
    if (result == QaSendResult.needsAiConfig) {
      guideToAiConfig(context, ref);
    }
  }

  @override
  Widget build(BuildContext context) {
    final WrongBookState state = ref.watch(wrongBookControllerProvider);

    return SafeArea(
      bottom: false,
      child: Stack(
        children: <Widget>[
          Column(
            children: <Widget>[
              const AppTopNav(title: '错题库'),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _closeMenu,
                  child: state.loading
                      ? const SizedBox.shrink()
                      : state.failed
                      ? const _WrongBookFailed()
                      : state.hasCategories
                      ? _CategoryListView(
                          categories: state.categories,
                          onOpen: (WrongCategory category) =>
                              context.push(
                                '/wrong-book/questions/${category.id}',
                              ),
                        )
                      : _WrongBookEmpty(onCreate: _createCategory),
                ),
              ),
            ],
          ),
          Positioned(
            right: AppSpacing.page,
            bottom: AppSpacing.page,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                if (_menuOpen) ...<Widget>[
                  _IntakeMenu(
                    onIntake: _intakeQuestion,
                    onCategory: _createCategory,
                  ),
                  const SizedBox(height: 12),
                ],
                _CreateFab(onTap: _toggleMenu, open: _menuOpen),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// P-04 分类列表：名称 + 题数 + 箭头。
class _CategoryListView extends StatelessWidget {
  const _CategoryListView({required this.categories, required this.onOpen});

  final List<WrongCategory> categories;
  final ValueChanged<WrongCategory> onOpen;

  @override
  Widget build(BuildContext context) {
    return ListView(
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
                AppStaggeredEntrance(
                  index: index,
                  child: AppListRow(
                    key: ValueKey<String>(
                      'wrong-category-${categories[index].id}',
                    ),
                    title: categories[index].name,
                    meta: '${categories[index].questionCount} 题',
                    showDivider: index < categories.length - 1,
                    onTap: () => onOpen(categories[index]),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// DESIGN.md 6.20 右下「＋」：56、primary-deep 底、白字，2.6 s 光圈。
class _CreateFab extends StatefulWidget {
  const _CreateFab({required this.onTap, required this.open});

  final VoidCallback onTap;
  final bool open;

  @override
  State<_CreateFab> createState() => _CreateFabState();
}

class _CreateFabState extends State<_CreateFab>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ring = AnimationController(
    vsync: this,
    duration: AppMotion.ringLoop,
  );
  bool _running = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncRing();
  }

  @override
  void didUpdateWidget(covariant _CreateFab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.open != widget.open) {
      _syncRing();
    }
  }

  /// 菜单展开时由菜单承担动效，光圈停下，同一屏只留一个持续动效。
  void _syncRing() {
    final bool animate =
        AppMotion.loop(context, AppMotion.ringLoop) != null && !widget.open;
    if (!animate) {
      if (_running) {
        _ring.stop();
        _ring.value = 0;
        _running = false;
      }
      return;
    }
    if (!_running) {
      _ring.repeat();
      _running = true;
    }
  }

  @override
  void dispose() {
    _ring.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '新建',
      child: GestureDetector(
        key: const ValueKey<String>('wrong-book-create'),
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedBuilder(
          animation: _ring,
          builder: (BuildContext context, Widget? child) {
            return Stack(
              alignment: Alignment.center,
              children: <Widget>[
                if (_running)
                  Container(
                    width: 56 + 16 * _ring.value,
                    height: 56 + 16 * _ring.value,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.primary.withValues(
                        alpha: 0.28 * (1 - _ring.value),
                      ),
                    ),
                  ),
                child!,
              ],
            );
          },
          child: Container(
            width: 56,
            height: 56,
            decoration: const BoxDecoration(
              color: AppColors.primaryDeep,
              shape: BoxShape.circle,
              boxShadow: AppShadows.fab,
            ),
            child: Icon(
              widget.open ? LucideIcons.x : LucideIcons.plus,
              size: 24,
              color: AppColors.bg,
            ),
          ),
        ),
      ),
    );
  }
}

/// 浮出菜单（DESIGN.md 6.20）：宽 236、圆角 16、白底、shadow-card，逐项递延 60 ms。
class _IntakeMenu extends StatelessWidget {
  const _IntakeMenu({required this.onIntake, required this.onCategory});

  final VoidCallback onIntake;
  final VoidCallback onCategory;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey<String>('wrong-menu'),
      width: 236,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: AppColors.bg,
        borderRadius: BorderRadius.circular(AppRadius.card),
        boxShadow: AppShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const Padding(
            padding: EdgeInsets.fromLTRB(8, 6, 8, 8),
            child: Text('新建', style: AppTextStyles.auxiliaryTertiary),
          ),
          AppStaggeredEntrance(
            index: 0,
            stagger: AppMotion.menuItem,
            child: _MenuRow(
              key: const ValueKey<String>('wrong-menu-intake'),
              icon: LucideIcons.pencil,
              title: '录入错题',
              subtitle: '拍照或文字',
              highlighted: true,
              onTap: onIntake,
            ),
          ),
          AppStaggeredEntrance(
            index: 1,
            stagger: AppMotion.menuItem,
            child: _MenuRow(
              key: const ValueKey<String>('wrong-menu-category'),
              icon: LucideIcons.plus,
              title: '新建分类',
              subtitle: '给错题分组',
              onTap: onCategory,
            ),
          ),
        ],
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.highlighted = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          decoration: BoxDecoration(
            color: highlighted ? AppColors.surfaceTint : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: highlighted ? AppColors.bg : AppColors.bgGroup,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 16, color: AppColors.primaryDeep),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(title, style: AppTextStyles.body),
                    Text(subtitle, style: AppTextStyles.auxiliaryTertiary),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

enum _IntakeSource { camera, album, text }

/// 录入来源：拍照 / 相册 / 文字，取消不改动任何数据。
class _IntakeSheet extends StatelessWidget {
  const _IntakeSheet({required this.onSelected, required this.onCancel});

  final ValueChanged<_IntakeSource> onSelected;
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
          const Text('录入错题', style: AppTextStyles.navEmphasis),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
            child: Column(
              children: <Widget>[
                _IntakeRow(
                  actionKey: 'wrong-intake-camera',
                  icon: LucideIcons.camera,
                  label: '拍照',
                  onTap: () => onSelected(_IntakeSource.camera),
                ),
                _IntakeRow(
                  actionKey: 'wrong-intake-album',
                  icon: LucideIcons.image,
                  label: '从相册选择',
                  onTap: () => onSelected(_IntakeSource.album),
                ),
                _IntakeRow(
                  actionKey: 'wrong-intake-text',
                  icon: LucideIcons.clipboardType,
                  label: '输入文字',
                  onTap: () => onSelected(_IntakeSource.text),
                ),
              ],
            ),
          ),
          Semantics(
            button: true,
            child: GestureDetector(
              key: const ValueKey<String>('wrong-intake-cancel'),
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

class _IntakeRow extends StatelessWidget {
  const _IntakeRow({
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

/// 文字录入：输入题目后直接发起答疑（沿用答疑链路）。
class _IntakeTextSheet extends StatefulWidget {
  const _IntakeTextSheet({required this.onSubmit});

  final ValueChanged<String> onSubmit;

  @override
  State<_IntakeTextSheet> createState() => _IntakeTextSheetState();
}

class _IntakeTextSheetState extends State<_IntakeTextSheet> {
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
    widget.onSubmit(text);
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
            const Text('录入错题', style: AppTextStyles.navEmphasis),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
              child: AppTextField(
                key: const ValueKey<String>('wrong-intake-input'),
                label: '题目',
                hint: '把题干或不会的地方写下来',
                controller: _controller,
                minLines: 4,
                maxLines: 8,
              ),
            ),
            const SizedBox(height: AppSpacing.page),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
              child: AppPrimaryButton(
                key: const ValueKey<String>('wrong-intake-submit'),
                label: '开始解答',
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
