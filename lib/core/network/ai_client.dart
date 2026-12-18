import 'ai_models.dart';
import 'ai_response_parser.dart';

/// AI 客户端契约：M1 只有 Mock 实现，不发起真实网络请求。
abstract interface class AiClient {
  Future<QaAnswer> answerQuestion(String question);

  Future<PlanDraft> generatePlan({
    required String examContent,
    required String ddl,
  });
}

/// Mock 返回的原始 JSON 文本，字段以技术方案契约为准。
class MockAiResponses {
  const MockAiResponses({this.qa = defaultQaJson, this.plan = defaultPlanJson});

  static const String defaultQaJson = '''
{
  "answer": "示例解答：先把方程化为一般形式，再判断能否因式分解。",
  "knowledgePoints": ["一元二次方程的一般形式"],
  "similarExamples": ["解方程 x² - 4 = 0"],
  "pitfalls": ["开方时漏掉负根"],
  "shouldSave": true
}
''';

  static const String defaultPlanJson = '''
{
  "phases": [
    {
      "name": "基础巩固",
      "tasks": [
        {"date": "2026-12-15", "title": "复习第一章公式"},
        {"date": "2026-12-16", "title": "完成第一章课后练习"}
      ]
    }
  ]
}
''';

  final String qa;
  final String plan;
}

/// 开发期 Mock AI：返回合法结构化 JSON 并走真实解析链路。
class MockAiClient implements AiClient {
  const MockAiClient({
    this.responses = const MockAiResponses(),
    this.latency = const Duration(milliseconds: 300),
  });

  final MockAiResponses responses;

  /// 模拟一次网络往返，让 P-09 生成中状态在真机上可见。
  final Duration latency;

  @override
  Future<QaAnswer> answerQuestion(String question) async {
    return AiResponseParser.parseQa(responses.qa);
  }

  @override
  Future<PlanDraft> generatePlan({
    required String examContent,
    required String ddl,
  }) async {
    if (latency > Duration.zero) {
      await Future<void>.delayed(latency);
    }
    return AiResponseParser.parsePlan(responses.plan);
  }
}
