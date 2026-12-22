import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/ui/app_card.dart';
import '../../../core/ui/app_ip_image.dart';
import '../../../core/ui/app_primary_button.dart';
import '../../../core/ui/app_text_field.dart';
import '../../../core/ui/app_toast.dart';
import '../../../core/ui/app_top_nav.dart';
import '../../../core/ui/design_tokens.dart';
import '../../notes/application/notes_controller.dart';
import '../../reminder/presentation/widgets/reminder_card.dart';
import '../application/ai_config_controller.dart';
import '../application/ai_config_focus.dart';

/// P-13 我的（SPEC 6、SPEC M5 2.1）：IP 头部 → AI 配置卡片 →
/// 学习提醒卡片 → 两条静态信息行。
class ProfilePage extends ConsumerStatefulWidget {
  const ProfilePage({super.key});

  @override
  ConsumerState<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends ConsumerState<ProfilePage> {
  late final TextEditingController _baseUrlController;
  late final TextEditingController _modelController;
  late final TextEditingController _apiKeyController;
  final ScrollController _scroll = ScrollController();

  /// AI 配置区定位锚点：未配置引导跳过来时滚到这里（SPEC M4 2.1）。
  final GlobalKey _aiConfigKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    final config = ref.read(aiConfigControllerProvider).config;
    _baseUrlController = TextEditingController(text: config.baseUrl);
    _modelController = TextEditingController(text: config.model);
    _apiKeyController = TextEditingController(text: config.apiKey);
    if (ref.read(aiConfigFocusProvider) > 0) {
      _focusAiConfig();
    }
  }

  @override
  void dispose() {
    _baseUrlController.dispose();
    _modelController.dispose();
    _apiKeyController.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// 滚到 AI 配置区；只定位一次，不做高亮或额外提示。
  void _focusAiConfig() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final BuildContext? target = _aiConfigKey.currentContext;
      if (target == null || !mounted) {
        return;
      }
      Scrollable.ensureVisible(
        target,
        alignment: 0.05,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 200),
      );
      ref.read(aiConfigFocusProvider.notifier).consume();
    });
  }

  Future<void> _save() async {
    final bool saved = await ref
        .read(aiConfigControllerProvider.notifier)
        .save();
    if (saved && mounted) {
      ref.read(toastControllerProvider.notifier).show('配置已保存');
    }
  }

  void _edit(AiConfigField field, String value) {
    ref.read(aiConfigControllerProvider.notifier).edit(field, value);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(aiConfigFocusProvider, (int? previous, int next) {
      if (next > 0) {
        _focusAiConfig();
      }
    });

    final Map<AiConfigField, String> errors = ref.watch(
      aiConfigControllerProvider.select(
        (AiConfigState state) => state.fieldErrors,
      ),
    );

    return SafeArea(
      bottom: false,
      child: Column(
        children: <Widget>[
          const AppTopNav(title: '我的'),
          Expanded(
            child: SingleChildScrollView(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.page,
                8,
                AppSpacing.page,
                24,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  const Row(
                    children: <Widget>[
                      AppIpImage(variant: AppIpVariant.fullBody, size: 72),
                      SizedBox(width: 16),
                      Text('喵途', style: AppTextStyles.navEmphasis),
                    ],
                  ),
                  const SizedBox(height: 24),
                  AppCard(
                    key: _aiConfigKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        const Text('AI 配置', style: AppTextStyles.navEmphasis),
                        const SizedBox(height: 16),
                        AppTextField(
                          label: 'Base URL',
                          hint: 'https://your-provider.com/v1',
                          controller: _baseUrlController,
                          keyboardType: TextInputType.url,
                          textInputAction: TextInputAction.next,
                          errorText: errors[AiConfigField.baseUrl],
                          onChanged: (String value) =>
                              _edit(AiConfigField.baseUrl, value),
                        ),
                        const SizedBox(height: AppSpacing.fieldGap),
                        AppTextField(
                          label: '模型',
                          hint: '输入模型名称',
                          controller: _modelController,
                          textInputAction: TextInputAction.next,
                          errorText: errors[AiConfigField.model],
                          onChanged: (String value) =>
                              _edit(AiConfigField.model, value),
                        ),
                        const SizedBox(height: AppSpacing.fieldGap),
                        AppTextField(
                          label: 'API Key',
                          hint: '输入 API Key',
                          controller: _apiKeyController,
                          obscureText: true,
                          errorText: errors[AiConfigField.apiKey],
                          onChanged: (String value) =>
                              _edit(AiConfigField.apiKey, value),
                        ),
                        const SizedBox(height: 20),
                        AppPrimaryButton(
                          label: '保存配置',
                          expand: true,
                          onPressed: _save,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  const ReminderCard(),
                  const SizedBox(height: 24),
                  AppCard(
                    padding: EdgeInsets.zero,
                    child: _NotesRow(
                      count: ref.watch(noteCountProvider).value ?? 0,
                      onTap: () => context.push('/notes'),
                    ),
                  ),
                  const SizedBox(height: 24),
                  AppCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: <Widget>[
                        const _InfoRow(
                          icon: LucideIcons.info,
                          title: '关于喵途',
                          meta: '1.2.1',
                        ),
                        Padding(
                          padding: const EdgeInsets.only(left: AppSpacing.page),
                          child: Container(height: 1, color: AppColors.divider),
                        ),
                        const _InfoRow(
                          icon: LucideIcons.database,
                          title: '数据说明',
                          meta: '仅存本机',
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// P-13 复习笔记入口：图标 + 标题 + 数量 + 箭头，点击进入 P-14（SPEC M8 2.1）。
class _NotesRow extends StatelessWidget {
  const _NotesRow({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: GestureDetector(
        key: const ValueKey<String>('profile-notes'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          height: 56,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
            child: Row(
              children: <Widget>[
                const Icon(
                  LucideIcons.notebookPen,
                  size: 20,
                  color: AppColors.textSecondary,
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text('复习笔记', style: AppTextStyles.body),
                ),
                Text(
                  '$count 条',
                  style: AppTextStyles.auxiliaryTertiary,
                ),
                const SizedBox(width: 12),
                const Icon(
                  LucideIcons.chevronRight,
                  size: 16,
                  color: AppColors.textTertiary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// DESIGN.md 6.5 列表项密度：高 56、左右 16、标题 15、右侧元信息 13。
class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.title, required this.meta});

  final IconData icon;
  final String title;
  final String meta;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 56,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
        child: Row(
          children: <Widget>[
            Icon(icon, size: 20, color: AppColors.textSecondary),
            const SizedBox(width: 12),
            Expanded(child: Text(title, style: AppTextStyles.body)),
            Text(meta, style: AppTextStyles.auxiliaryTertiary),
          ],
        ),
      ),
    );
  }
}
