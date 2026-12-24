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
  const AiConfigState({required this.config, required this.saveState});

  final ApiConfig config;
  final AiConfigSaveState saveState;

  Map<AiConfigField, String> get fieldErrors {
    final AiConfigSaveState current = saveState;
    return current is AiConfigInvalid
        ? current.fieldErrors
        : const <AiConfigField, String>{};
  }
}

class AiConfigController extends Notifier<AiConfigState> {
  @override
  AiConfigState build() {
    final AppDependencies dependencies = ref.watch(appDependenciesProvider);
    return AiConfigState(
      config: dependencies.initialConfig,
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
      saveState: const AiConfigDraft(),
    );
  }

  /// 返回是否保存成功；失败时状态为 [AiConfigInvalid]，不写入任何存储。
  /// API Key 允许为空：清空即回到演示模式（SPEC M11 2.3）。
  Future<bool> save() async {
    final ApiConfig trimmed = state.config.trimmed();
    final Map<AiConfigField, String> errors = <AiConfigField, String>{
      if (trimmed.baseUrl.isEmpty) AiConfigField.baseUrl: '请输入服务地址',
      if (trimmed.qaModel.isEmpty) AiConfigField.qaModel: '请输入答疑模型',
      if (trimmed.planModel.isEmpty) AiConfigField.planModel: '请输入计划模型',
    };
    if (errors.isNotEmpty) {
      state = AiConfigState(
        config: trimmed,
        saveState: AiConfigInvalid(errors),
      );
      return false;
    }

    final AppDependencies dependencies = ref.read(appDependenciesProvider);
    await dependencies.configStore.writeBaseUrl(trimmed.baseUrl);
    await dependencies.configStore.writeQaModel(trimmed.qaModel);
    await dependencies.configStore.writePlanModel(trimmed.planModel);
    await dependencies.secureKeyStore.writeApiKey(trimmed.apiKey);

    state = AiConfigState(config: trimmed, saveState: const AiConfigSaved());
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
