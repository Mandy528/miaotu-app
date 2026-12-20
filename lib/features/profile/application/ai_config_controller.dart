import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_dependencies.dart';
import '../../../app/providers.dart';
import '../../../core/storage/api_config.dart';

enum AiConfigField { baseUrl, model, apiKey }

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
  Future<bool> save() async {
    final ApiConfig trimmed = state.config.trimmed();
    final Map<AiConfigField, String> errors = <AiConfigField, String>{
      if (trimmed.baseUrl.isEmpty) AiConfigField.baseUrl: '请输入 Base URL',
      if (trimmed.model.isEmpty) AiConfigField.model: '请输入模型名称',
      if (trimmed.apiKey.isEmpty) AiConfigField.apiKey: '请输入 API Key',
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
    await dependencies.configStore.writeModel(trimmed.model);
    await dependencies.secureKeyStore.writeApiKey(trimmed.apiKey);

    state = AiConfigState(config: trimmed, saveState: const AiConfigSaved());
    return true;
  }

  static String _valueOf(ApiConfig config, AiConfigField field) {
    return switch (field) {
      AiConfigField.baseUrl => config.baseUrl,
      AiConfigField.model => config.model,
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
      AiConfigField.model => config.copyWith(model: value),
      AiConfigField.apiKey => config.copyWith(apiKey: value),
    };
  }
}

final NotifierProvider<AiConfigController, AiConfigState>
aiConfigControllerProvider =
    NotifierProvider<AiConfigController, AiConfigState>(AiConfigController.new);

/// 未配置判定：三项配置任一为空即视为未配置（SPEC M4 2.1）。
final Provider<bool> aiConfigReadyProvider = Provider<bool>((Ref ref) {
  final ApiConfig config = ref
      .watch(
        aiConfigControllerProvider.select(
          (AiConfigState state) => state.config,
        ),
      )
      .trimmed();
  return config.baseUrl.isNotEmpty &&
      config.model.isNotEmpty &&
      config.apiKey.isNotEmpty;
});
