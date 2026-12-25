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
import '../../../core/ui/app_text_button.dart';
import '../../../core/ui/app_text_field.dart';
import '../../../core/ui/app_toast.dart';
import '../../../core/ui/app_top_nav.dart';
import '../../../core/ui/design_tokens.dart';
import '../application/ai_config_controller.dart';
import '../application/ai_connection_test.dart';

/// P-16 AI 配置（DESIGN 6.22、SPEC M11 2.7）：顶部导航 + 右上「恢复默认」，
/// 四行表单（服务地址 + 实际请求只读行 / 答疑模型 / 计划模型 / API Key 密文），
/// 「测试连接」次按钮 + 按模型分两行结果。**离开页面即保存**，没有底部保存按钮。
class AiConfigPage extends ConsumerStatefulWidget {
  const AiConfigPage({super.key});

  @override
  ConsumerState<AiConfigPage> createState() => _AiConfigPageState();
}

class _AiConfigPageState extends ConsumerState<AiConfigPage> {
  late final TextEditingController _baseUrlController;
  late final TextEditingController _qaModelController;
  late final TextEditingController _planModelController;
  late final _MaskedSecretController _apiKeyController;

  /// 保存完成后才允许真正 pop：系统返回与导航返回共用这一条路径。
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    final ApiConfig config = ref.read(aiConfigControllerProvider).config;
    _baseUrlController = TextEditingController(text: config.baseUrl);
    _qaModelController = TextEditingController(text: config.qaModel);
    _planModelController = TextEditingController(text: config.planModel);
    _apiKeyController = _MaskedSecretController(text: config.apiKey);
  }

  @override
  void dispose() {
    _baseUrlController.dispose();
    _qaModelController.dispose();
    _planModelController.dispose();
    _apiKeyController.dispose();
    super.dispose();
  }

  /// 任一格改动都清掉上一次的测试结果，避免显示过期结论（SPEC M11 2.7）。
  void _edit(AiConfigField field, String value) {
    ref.read(aiConfigControllerProvider.notifier).edit(field, value);
    ref.read(aiConnectionTestProvider.notifier).clear();
  }

  /// 表单与 state 对齐：保存后的规范化结果、恢复默认都走这里。
  void _syncControllers() {
    final ApiConfig config = ref.read(aiConfigControllerProvider).config;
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
  }

  /// 恢复默认：只重置三格，绝不动 API Key；立即恢复 + Toast，不弹对话框（AC-23）。
  Future<void> _restoreDefaults() async {
    ref.read(aiConfigControllerProvider.notifier).restoreDefaults();
    _syncControllers();
    ref.read(aiConnectionTestProvider.notifier).clear();
    await ref.read(aiConfigControllerProvider.notifier).save();
    if (!mounted) {
      return;
    }
    ref.read(toastControllerProvider.notifier).show('已恢复默认值');
  }

  /// 离开即保存：校验不通过时不写入存储，提示后照常退出，不把使用者困在页面里。
  Future<void> _leave() async {
    if (_leaving) {
      return;
    }
    final bool saved = await ref.read(aiConfigControllerProvider.notifier).save();
    if (!mounted) {
      return;
    }
    if (!saved) {
      final Map<AiConfigField, String> errors = ref
          .read(aiConfigControllerProvider)
          .fieldErrors;
      if (errors.isNotEmpty) {
        ref.read(toastControllerProvider.notifier).show(errors.values.first);
      }
    }
    setState(() => _leaving = true);
    context.pop();
  }

  /// 测试连接：先按同一套规则保存，再从存储读配置发起请求，
  /// 与答疑 / 计划 / 方向三条链路用的是同一份当前保存配置。
  Future<void> _testConnection() async {
    final bool saved = await ref.read(aiConfigControllerProvider.notifier).save();
    if (!saved || !mounted) {
      return;
    }
    _syncControllers();
    final AppDependencies dependencies = ref.read(appDependenciesProvider);
    final ApiConfig config = await readApiConfig(
      dependencies.configStore,
      dependencies.secureKeyStore,
    );
    if (!mounted) {
      return;
    }
    await ref.read(aiConnectionTestProvider.notifier).run(config);
  }

  @override
  Widget build(BuildContext context) {
    final AiConfigState configState = ref.watch(aiConfigControllerProvider);
    final Map<AiConfigField, String> errors = configState.fieldErrors;
    final AiConnectionTestState testState = ref.watch(aiConnectionTestProvider);

    return PopScope(
      canPop: _leaving,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (!didPop) {
          _leave();
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.bg,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: <Widget>[
              AppTopNav(
                title: 'AI 配置',
                onBack: _leave,
                trailing: AppTextButton(
                  key: const ValueKey<String>('ai-restore-defaults'),
                  label: '恢复默认',
                  enabled: !configState.isAllDefaults,
                  onPressed: _restoreDefaults,
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.page,
                    8,
                    AppSpacing.page,
                    24,
                  ),
                  child: AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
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
                        _ActualRequestLine(
                          url: ApiConfig.requestUrlFor(_baseUrlController.text),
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
                        const SizedBox(height: 6),
                        const Text(
                          'Key 只存本机，不上传。',
                          style: AppTextStyles.auxiliaryTertiary,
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
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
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

/// 实际请求地址只读行（DESIGN 6.22）：13 号 text-tertiary、等宽字体、
/// 由当前输入实时拼接；只读、不可编辑、不参与校验，超长中部省略不换行。
class _ActualRequestLine extends StatelessWidget {
  const _ActualRequestLine({required this.url});

  final String url;

  static const TextStyle _style = TextStyle(
    fontSize: 13,
    height: 1.5,
    fontFamily: 'monospace',
    color: AppColors.textTertiary,
  );

  @override
  Widget build(BuildContext context) {
    final String text = url.isEmpty ? '实际请求 —' : '实际请求 $url';
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        return Text(
          _middleEllipsis(text, constraints.maxWidth),
          key: const ValueKey<String>('actual-request-url'),
          style: _style,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
        );
      },
    );
  }

  /// 超长时保留首尾、中间用 … 省略：先按平均字宽估算，再实测收缩到位。
  static String _middleEllipsis(String text, double maxWidth) {
    if (maxWidth <= 0) {
      return text;
    }
    double widthOf(String value) {
      final TextPainter painter = TextPainter(
        text: TextSpan(text: value, style: _style),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      return painter.width;
    }

    final double fullWidth = widthOf(text);
    if (fullWidth <= maxWidth) {
      return text;
    }
    final double averageWidth = fullWidth / text.length;
    int fit = (maxWidth / averageWidth).floor();
    if (fit < 4) {
      return '…';
    }

    String shrink(int total) {
      final int head = ((total - 1) / 2).ceil();
      final int tail = total - 1 - head;
      return '${text.substring(0, head)}…${text.substring(text.length - tail)}';
    }

    String result = shrink(fit);
    while (fit > 4 && widthOf(result) > maxWidth) {
      fit -= 1;
      result = shrink(fit);
    }
    return result;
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
