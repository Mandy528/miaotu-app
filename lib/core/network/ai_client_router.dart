import '../storage/api_config.dart';
import 'ai_client.dart';
import 'ai_models.dart';

/// 演示模式与真实调用的唯一分流点：Key 为空走 Mock，非空走真实请求（SPEC M11 2.3）。
/// 每次调用都重新读配置，填完 Key 保存后下一次提问立即生效，不需要重启。
class AiClientRouter implements AiClient {
  const AiClientRouter({
    required this.configReader,
    required this.demo,
    required this.real,
  });

  final AiConfigReader configReader;
  final AiClient demo;
  final AiClient real;

  Future<AiClient> _select() async {
    final ApiConfig config = await configReader();
    return config.isDemo ? demo : real;
  }

  @override
  Future<QaAnswer> answerQuestion(QaRequestInput input) async {
    return (await _select()).answerQuestion(input);
  }

  @override
  Future<PlanDraft> generatePlan({
    required String examContent,
    required String ddl,
  }) async {
    return (await _select()).generatePlan(
      examContent: examContent,
      ddl: ddl,
    );
  }

  @override
  Future<NoteDraft> generateNote(NoteRequestInput input) async {
    return (await _select()).generateNote(input);
  }

  @override
  Future<DirectionAnswer> answerDirection(DirectionRequestInput input) async {
    return (await _select()).answerDirection(input);
  }
}
