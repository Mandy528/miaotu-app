import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/network/ai_failure.dart';
import '../../../core/storage/api_config.dart';

/// 单个模型的一次测试结果。
@immutable
class AiModelProbe {
  const AiModelProbe({
    required this.label,
    required this.model,
    required this.result,
  });

  /// 「答疑模型」或「计划模型」：结果行必须说清是哪一格的问题。
  final String label;
  final String model;
  final AiProbeResult result;
}

@immutable
class AiConnectionTestState {
  const AiConnectionTestState({
    this.testing = false,
    this.probes = const <AiModelProbe>[],
    this.addressFailed = false,
  });

  /// 测试中：按钮内显示圆环，不弹窗、不遮挡表单（SPEC M11 2.7）。
  final bool testing;

  /// 两个模型各自的结果；地址级失败时为空。
  final List<AiModelProbe> probes;

  /// 连不上服务地址：地址是两格共用的，合并成一行展示。
  final bool addressFailed;

  bool get hasResult => probes.isNotEmpty || addressFailed;
}

/// 「测试连接」的唯一状态：依次测答疑模型与计划模型，Key 或模型名一改就清空。
class AiConnectionTestController extends Notifier<AiConnectionTestState> {
  @override
  AiConnectionTestState build() => const AiConnectionTestState();

  /// Key 或模型名改动后立即清空，避免显示上一次的旧结论（SPEC M11 2.7）。
  void clear() {
    if (!state.testing && !state.hasResult) {
      return;
    }
    state = const AiConnectionTestState();
  }

  /// 用当前表单里的配置各发一次最小请求；地址不通时不再测第二个模型。
  Future<void> run(ApiConfig config) async {
    if (state.testing) {
      return;
    }
    state = const AiConnectionTestState(testing: true);
    final AiConnectionTester tester = ref
        .read(appDependenciesProvider)
        .connectionTester;
    final AiProbeResult qa = await tester.probe(
      config: config,
      model: config.qaModel,
    );
    if (_addressFailed(qa)) {
      state = const AiConnectionTestState(addressFailed: true);
      return;
    }
    final AiProbeResult plan = await tester.probe(
      config: config,
      model: config.planModel,
    );
    if (_addressFailed(plan)) {
      state = const AiConnectionTestState(addressFailed: true);
      return;
    }
    state = AiConnectionTestState(
      probes: <AiModelProbe>[
        AiModelProbe(label: '答疑模型', model: config.qaModel, result: qa),
        AiModelProbe(label: '计划模型', model: config.planModel, result: plan),
      ],
    );
  }

  /// 超时与断网都属于「连不上服务地址」，换模型名也没用。
  static bool _addressFailed(AiProbeResult result) {
    return result.failure == AiFailureKind.timeout ||
        result.failure == AiFailureKind.offline;
  }
}

final NotifierProvider<AiConnectionTestController, AiConnectionTestState>
aiConnectionTestProvider =
    NotifierProvider<AiConnectionTestController, AiConnectionTestState>(
      AiConnectionTestController.new,
    );
