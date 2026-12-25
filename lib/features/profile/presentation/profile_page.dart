import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/storage/api_config.dart';
import '../../../core/ui/app_card.dart';
import '../../../core/ui/app_ip_image.dart';
import '../../../core/ui/app_top_nav.dart';
import '../../../core/ui/design_tokens.dart';
import '../../notes/application/notes_controller.dart';
import '../../reminder/presentation/widgets/reminder_card.dart';
import '../application/ai_config_controller.dart';

/// P-13 我的（DESIGN 7.1、SPEC M11 2.7）：IP 头部 →「AI 配置」列表项（进 P-16）→
/// 学习提醒卡片 → 复习笔记入口 → 两条静态信息行。本页不再内嵌输入框与保存按钮。
class ProfilePage extends ConsumerWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ApiConfig config = ref.watch(
      aiConfigControllerProvider.select((AiConfigState state) => state.config),
    );
    // 右侧说明：已填 Key 显示答疑模型，未填 Key 标明演示模式。
    final String meta = config.isDemo ? '演示模式' : config.qaModel;

    return SafeArea(
      bottom: false,
      child: Column(
        children: <Widget>[
          const AppTopNav(title: '我的'),
          Expanded(
            child: SingleChildScrollView(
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
                    padding: EdgeInsets.zero,
                    child: _AiConfigRow(
                      meta: meta,
                      onTap: () => context.push('/profile/ai-config'),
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
                          meta: '1.7.0',
                        ),
                        Padding(
                          padding: EdgeInsets.only(left: AppSpacing.page),
                          child: Container(height: 1, color: AppColors.divider),
                        ),
                        _InfoRow(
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

/// P-13 → P-16 入口：图标 + 标题 + 说明 + 箭头（DESIGN 6.5 行样式）。
class _AiConfigRow extends StatelessWidget {
  const _AiConfigRow({required this.meta, required this.onTap});

  final String meta;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: GestureDetector(
        key: const ValueKey<String>('profile-ai-config'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          height: 56,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
            child: Row(
              children: <Widget>[
                const Icon(
                  LucideIcons.sparkles,
                  size: 20,
                  color: AppColors.textSecondary,
                ),
                const SizedBox(width: 12),
                const Text('AI 配置', style: AppTextStyles.body),
                const SizedBox(width: 12),
                // 说明（模型名）可能很长：小屏下省略，避免把行撑爆。
                Expanded(
                  child: Text(
                    meta,
                    style: AppTextStyles.auxiliaryTertiary,
                    textAlign: TextAlign.end,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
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
                Text('$count 条', style: AppTextStyles.auxiliaryTertiary),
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
