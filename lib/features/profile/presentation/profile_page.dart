import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/app_dependencies.dart';
import '../../../app/providers.dart';
import '../../../core/network/ai_failure.dart';
import '../../../core/storage/api_config.dart';
import '../../../core/storage/config_store.dart';
import '../../../core/ui/app_card.dart';
import '../../../core/ui/app_ip_image.dart';
import '../../../core/ui/app_motion.dart';
import '../../../core/ui/app_primary_button.dart';
import '../../../core/ui/app_text_button.dart';
import '../../../core/ui/app_text_field.dart';
import '../../../core/ui/app_toast.dart';
import '../../../core/ui/app_top_nav.dart';
import '../../../core/ui/design_tokens.dart';
import '../../notes/application/notes_controller.dart';
import '../../reminder/presentation/widgets/reminder_card.dart';
import '../application/ai_config_controller.dart';
import '../application/ai_config_focus.dart';
import '../application/ai_connection_test.dart';

/// P-13 我的（SPEC 6、SPEC M5 2.1、SPEC M11 2.7）：IP 头部 → AI 配置卡片 →
/// 学习提醒卡片 → 复习笔记入口 → 两条静态信息行。
class ProfilePage extends ConsumerStatefulWidget {
  const ProfilePage({super.key});

  @override
  ConsumerState<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends ConsumerState<ProfilePage> {
  late final TextEditingController _baseUrlController;
  late final TextEditingController _qaModelController;
  late final TextEditingController _planModelController;
  late final _MaskedSecretController _apiKeyController;
  final ScrollController _scroll = ScrollController();

  /// AI 配置区定位锚点：从演示标注条或错误卡跳过来时滚到这里（SPEC M4 2.1）。
  final GlobalKey _aiConfigKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    final ApiConfig config = ref.read(aiConfigControllerProvider).config;
    _baseUrlController = TextEditingController(text: config.baseUrl);
    _qaModelController = TextEditingController(text: config.qaModel);
    _planModelController = TextEditingController(text: config.planModel);
    _apiKeyController = _MaskedSecretController(text: config.apiKey);
    if (ref.read(aiConfigFocusProvider) > 0) {
      _focusAiConfig();
    }
  }

  @override
  void dispose() {
    _baseUrlController.dispose();
    _qaModelController.dispose();
    _planModelController.dispose();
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
        duration: AppMotion.oneShot(context, AppMotion.toastEnter),
      );
      ref.read(aiConfigFocusProvider.notifier).consume();
    });
  }

  Future<void> _save() async {
    final bool saved = await ref
        .read(aiConfigControllerProvider.notifier)
        .save();
    if (!saved || !mounted) {
      return;
    }
    // 保存后把表单同步为规范化结果：看到的、存下的、实际发出的必须是同一份（1.7.0+18）。
    final ApiConfig config = ref.read(aiConfigControllerProvider).savedConfig;
    for (final MapEntry<TextEditingController, String> entry
        in <TextEditingController, String>{
          _baseUrlController: config.baseUrl,
          _qaModelController: config.qaModel,
          _planModelController: config.planModel,
          _apiKeyController: config.apiKey,
        }.entries) {
      if (entry.key.text != entry.value) {
        entry.key.text = entry.value;
      }
    }
    ref.read(toastControllerProvider.notifier).show('配置已保存');
  }

  /// 任一格改动都清掉上一次的测试结果，避免显示过期结论（SPEC M11 2.7）。
  void _edit(AiConfigField field, String value) {
    ref.read(aiConfigControllerProvider.notifier).edit(field, value);
    ref.read(aiConnectionTestProvider.notifier).clear();
  }

  /// 恢复默认服务地址：只填回表单，仍需点保存才生效。
  void _resetBaseUrl() {
    _baseUrlController.text = ApiConfig.defaultBaseUrl;
    ref.read(aiConfigControllerProvider.notifier).restoreDefaultBaseUrl();
    ref.read(aiConnectionTestProvider.notifier).clear();
  }

  /// 测试连接与答疑 / 计划 / 方向走同一条读取路径：直接读存储里的当前配置，
  /// 不用表单值、也不用启动时的旧值（1.7.0+18 第 2 条）。
  Future<void> _testConnection() async {
    final AiConfigState state = ref.read(aiConfigControllerProvider);
    if (state.hasUnsavedChanges) {
      ref.read(toastControllerProvider.notifier).show('请先保存配置');
      return;
    }
    final AppDependencies dependencies = ref.read(appDependenciesProvider);
    final ApiConfig saved = await readApiConfig(
      dependencies.configStore,
      dependencies.secureKeyStore,
    );
    if (!mounted) {
      return;
    }
    await ref.read(aiConnectionTestProvider.notifier).run(saved);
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
    final AiConnectionTestState testState = ref.watch(aiConnectionTestProvider);
    final ApiConfig savedConfig = ref.watch(
      aiConfigControllerProvider.select(
        (AiConfigState state) => state.savedConfig,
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
                        const SizedBox(height: 8),
                        const Text(
                          '填一次，答疑、计划、方向咨询都用它。Key 只存本机，不上传。',
                          style: AppTextStyles.auxiliaryTertiary,
                        ),
                        const SizedBox(height: 16),
                        AppTextField(
                          label: '服务地址',
                          hint: ApiConfig.defaultBaseUrl,
                          controller: _baseUrlController,
                          keyboardType: TextInputType.url,
                          textInputAction: TextInputAction.next,
                          errorText: errors[AiConfigField.baseUrl],
                          onChanged: (String value) =>
                              _edit(AiConfigField.baseUrl, value),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: Text(
                                '实际请求地址：${savedConfig.requestEndpoint.isEmpty ? '—' : savedConfig.requestEndpoint}',
                                key: const ValueKey<String>('actual-endpoint'),
                                style: AppTextStyles.auxiliaryTertiary,
                              ),
                            ),
                            AppTextButton(
                              label: '恢复默认地址',
                              fontSize: 13,
                              onPressed: _resetBaseUrl,
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.fieldGap),
                        AppTextField(
                          label: '答疑模型',
                          hint: ApiConfig.defaultQaModel,
                          controller: _qaModelController,
                          textInputAction: TextInputAction.next,
                          errorText: errors[AiConfigField.qaModel],
                          onChanged: (String value) =>
                              _edit(AiConfigField.qaModel, value),
                        ),
                        const SizedBox(height: AppSpacing.fieldGap),
                        AppTextField(
                          label: '计划模型',
                          hint: ApiConfig.defaultPlanModel,
                          controller: _planModelController,
                          textInputAction: TextInputAction.next,
                          errorText: errors[AiConfigField.planModel],
                          onChanged: (String value) =>
                              _edit(AiConfigField.planModel, value),
                        ),
                        const SizedBox(height: AppSpacing.fieldGap),
                        AppTextField(
                          label: 'API Key',
                          hint: '粘贴你的 Key',
                          controller: _apiKeyController,
                          suffixIcon: _KeyVisibilityToggle(
                            revealed: _apiKeyController.revealed,
                            onPressed: _apiKeyController.toggle,
                          ),
                          onChanged: (String value) =>
                              _edit(AiConfigField.apiKey, value),
                        ),
                        const SizedBox(height: 16),
                        _TestConnectionButton(
                          testing: testState.testing,
                          onPressed: _testConnection,
                        ),
                        if (testState.addressFailed)
                          const _TestResultLine(
                            text: '无法连接服务地址 · 检查网络或地址是否以 /v4 结尾',
                            tone: _ResultTone.error,
                          ),
                        for (final AiModelProbe probe in testState.probes)
                          _TestResultLine(
                            text: _probeText(probe),
                            tone: _toneOf(probe.result.failure),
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
                          meta: '1.7.0',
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

  /// 结果文案固定五类（SPEC M11 2.7）：成功 / Key 无效 / 模型名不存在 / 限流 / 连不上。
  static String _probeText(AiModelProbe probe) {
    final AiFailureKind? failure = probe.result.failure;
    final int? status = probe.result.statusCode;
    if (failure == null) {
      return '${probe.label} · 连接正常';
    }
    return switch (failure) {
      AiFailureKind.invalidKey =>
        '${probe.label} · API Key 无效（${status ?? 401}）',
      AiFailureKind.modelNotFound =>
        '${probe.label} · 模型名不存在（${status ?? 404}）',
      AiFailureKind.rateLimited =>
        '${probe.label} · 能连通，但当前被限流（${status ?? 429}）',
      AiFailureKind.timeout || AiFailureKind.offline =>
        '无法连接服务地址 · 检查网络或地址是否以 /v4 结尾',
      AiFailureKind.serverError || AiFailureKind.parseFailure =>
        '${probe.label} · 服务不可达（${status ?? 500}）',
    };
  }

  static _ResultTone _toneOf(AiFailureKind? failure) {
    if (failure == null) {
      return _ResultTone.success;
    }
    if (failure == AiFailureKind.rateLimited) {
      return _ResultTone.warning;
    }
    return _ResultTone.error;
  }
}

/// API Key 默认密文、只露后四位；眼睛图标可临时查看明文（SPEC M11 2.7）。
class _MaskedSecretController extends TextEditingController {
  _MaskedSecretController({super.text});

  bool _revealed = false;

  bool get revealed => _revealed;

  void toggle() {
    _revealed = !_revealed;
    notifyListeners();
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    if (_revealed || text.isEmpty) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }
    final int visible = text.length > 4 ? 4 : 0;
    final String masked =
        '•' * (text.length - visible) +
        (visible == 0 ? '' : text.substring(text.length - visible));
    return TextSpan(text: masked, style: style);
  }
}

class _KeyVisibilityToggle extends StatelessWidget {
  const _KeyVisibilityToggle({required this.revealed, required this.onPressed});

  final bool revealed;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: revealed ? '隐藏 API Key' : '查看 API Key',
      child: GestureDetector(
        key: const ValueKey<String>('api-key-visibility'),
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Icon(
            revealed ? LucideIcons.eyeOff : LucideIcons.eye,
            size: 18,
            color: AppColors.textTertiary,
          ),
        ),
      ),
    );
  }
}

/// 次按钮：浅色底、高 40；测试中改为 16 px 圆环，不弹窗（SPEC M11 2.7）。
class _TestConnectionButton extends StatelessWidget {
  const _TestConnectionButton({required this.testing, required this.onPressed});

  final bool testing;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: GestureDetector(
        key: const ValueKey<String>('ai-test-connection'),
        behavior: HitTestBehavior.opaque,
        onTap: testing ? null : onPressed,
        child: Container(
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.bgSelected,
            borderRadius: BorderRadius.circular(AppRadius.control),
          ),
          child: testing
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.primaryDeep,
                  ),
                )
              : const Text('测试连接', style: AppTextStyles.bodyMedium),
        ),
      ),
    );
  }
}

enum _ResultTone { success, warning, error }

/// 结果行：图标 + 13 号文字，紧跟按钮下方逐行展示。
class _TestResultLine extends StatelessWidget {
  const _TestResultLine({required this.text, required this.tone});

  final String text;
  final _ResultTone tone;

  @override
  Widget build(BuildContext context) {
    final Color color = switch (tone) {
      _ResultTone.success => AppColors.success,
      _ResultTone.warning => AppColors.warning,
      _ResultTone.error => AppColors.error,
    };
    final IconData icon = switch (tone) {
      _ResultTone.success => LucideIcons.checkCircle2,
      _ResultTone.warning => LucideIcons.alertTriangle,
      _ResultTone.error => LucideIcons.xCircle,
    };
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: AppTextStyles.auxiliary.copyWith(color: color),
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
