import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_dependencies.dart';
import '../../../app/providers.dart';
import '../../../core/storage/api_config.dart';

/// 四行配置：服务地址、答疑模型、计划模型、API Key（SPEC M11 2.7）。
enum AiConfigField { baseUrl, qaModel, planModel, apiKey }

/// 保存状态只有三态：待填写 / 校验未通过 / 已保存（SPEC 6.3）。
@immutable
sealed class AiConfigSaveState {
  const AiConfigSaveState();
}

/// 待填写：页面初始或用户正在修改。
final class AiConfigDraft extends AiConfigSaveState {
  const AiConfigDraft();
}

/// 校验未通过：记录每个字段的错误文案。
final class AiConfigInvalid extends AiConfigSaveState {
  const AiConfigInvalid(this.fieldErrors);

  final Map<AiConfigField, String> fieldErrors;
}

/// 已保存：三项已分别写入本地存储。
final class AiConfigSaved extends AiConfigSaveState {
  const AiConfigSaved();
}

@immutable
class AiConfigState {
  const AiConfigState({
    required this.config,
    required this.saveState,
    required this.savedConfig,
  });

  final ApiConfig config;
  final AiConfigSaveState saveState;

  /// 当前已保存的配置：测试连接与「实际请求地址」都以它为准，
  /// 保证和答疑 / 计划 / 方向读到的存储值完全一致（1.7.0+18 第 2 条）。
  final ApiConfig savedConfig;

  Map<AiConfigField, String> get fieldErrors {
    final AiConfigSaveState current = saveState;
    return current is AiConfigInvalid
        ? current.fieldErrors
        : const <AiConfigField, String>{};
  }

  /// 表单值规范化后的结果：保存与测试都走它，避免空白与零宽字符造成差异。
  ApiConfig get normalizedDraft => config.copyWith(
    baseUrl: ApiConfig.normalizeEndpoint(config.baseUrl),
    qaModel: config.qaModel.trim(),
    planModel: config.planModel.trim(),
    apiKey: config.apiKey.trim(),
  );

  /// 表单与已保存配置是否不一致：不一致时不允许测试连接。
  bool get hasUnsavedChanges => normalizedDraft != savedConfig;
}

class AiConfigController extends Notifier<AiConfigState> {
  @override
  AiConfigState build() {
    final AppDependencies dependencies = ref.watch(appDependenciesProvider);
    return AiConfigState(
      config: dependencies.initialConfig,
      savedConfig: dependencies.initialConfig,
      saveState: const AiConfigDraft(),
    );
  }

  void edit(AiConfigField field, String value) {
    final ApiConfig config = state.config;
    if (_valueOf(config, field) == value) {
      return;
    }
    state = AiConfigState(
      config: _withValue(config, field, value),
      savedConfig: state.savedConfig,
      saveState: const AiConfigDraft(),
    );
  }

  /// 「恢复默认地址」：只改表单，点保存后才写入存储。
  void restoreDefaultBaseUrl() {
    edit(AiConfigField.baseUrl, ApiConfig.defaultBaseUrl);
  }

  /// 返回是否保存成功；失败时状态为 [AiConfigInvalid]，不写入任何存储。
  /// 地址保存前先规范化为去空白、去零宽字符的形式，并校验 `^https://[^\s]+$`。
  /// API Key 允许为空：清空即回到演示模式（SPEC M11 2.3）。
  Future<bool> save() async {
    final ApiConfig draft = state.normalizedDraft;
    final Map<AiConfigField, String> errors = <AiConfigField, String>{
      if (draft.baseUrl.isEmpty)
        AiConfigField.baseUrl: '请输入服务地址'
      else if (!ApiConfig.isValidBaseUrl(draft.baseUrl))
        AiConfigField.baseUrl: '服务地址格式不正确',
      if (draft.qaModel.isEmpty) AiConfigField.qaModel: '请输入答疑模型',
      if (draft.planModel.isEmpty) AiConfigField.planModel: '请输入计划模型',
    };
    if (errors.isNotEmpty) {
      state = AiConfigState(
        config: draft,
        savedConfig: state.savedConfig,
        saveState: AiConfigInvalid(errors),
      );
      return false;
    }

    final AppDependencies dependencies = ref.read(appDependenciesProvider);
    await dependencies.configStore.writeBaseUrl(draft.baseUrl);
    await dependencies.configStore.writeQaModel(draft.qaModel);
    await dependencies.configStore.writePlanModel(draft.planModel);
    await dependencies.secureKeyStore.writeApiKey(draft.apiKey);

    state = AiConfigState(
      config: draft,
      savedConfig: draft,
      saveState: const AiConfigSaved(),
    );
    return true;
  }

  static String _valueOf(ApiConfig config, AiConfigField field) {
    return switch (field) {
      AiConfigField.baseUrl => config.baseUrl,
      AiConfigField.qaModel => config.qaModel,
      AiConfigField.planModel => config.planModel,
      AiConfigField.apiKey => config.apiKey,
    };
  }

  static ApiConfig _withValue(
    ApiConfig config,
    AiConfigField field,
    String value,
  ) {
    return switch (field) {
      AiConfigField.baseUrl => config.copyWith(baseUrl: value),
      AiConfigField.qaModel => config.copyWith(qaModel: value),
      AiConfigField.planModel => config.copyWith(planModel: value),
      AiConfigField.apiKey => config.copyWith(apiKey: value),
    };
  }
}

final NotifierProvider<AiConfigController, AiConfigState>
aiConfigControllerProvider =
    NotifierProvider<AiConfigController, AiConfigState>(AiConfigController.new);

/// 演示模式判定：只看 API Key 是否为空（SPEC M11 2.3）。不设手动开关。
final Provider<bool> aiDemoModeProvider = Provider<bool>((Ref ref) {
  final ApiConfig config = ref.watch(
    aiConfigControllerProvider.select((AiConfigState state) => state.config),
  );
  return config.isDemo;
});
