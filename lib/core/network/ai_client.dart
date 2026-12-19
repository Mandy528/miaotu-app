import '../utils/date_format.dart';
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
  MockAiResponses({this.qa = defaultQaJson, String? plan})
    : plan = plan ?? buildDefaultPlanJson();

  static const String defaultQaJson = '''
{
  "answer": "示例解答：先把方程化为一般形式，再判断能否因式分解。",
  "knowledgePoints": ["一元二次方程的一般形式"],
  "similarExamples": ["解方程 x² - 4 = 0"],
  "pitfalls": ["开方时漏掉负根"],
  "shouldSave": true
}
''';

  /// 默认计划样本按当前本地日期生成：真机生成→采纳后首页立刻有今日任务，
  /// 避免固定日期过期导致 AC-10～AC-12 无法演示（P2-2）。
  static String buildDefaultPlanJson({DateTime? today}) {
    final DateTime base = today ?? DateTime.now();
    final String day0 = AppDate.iso(base);
    final String day1 = AppDate.iso(base.add(const Duration(days: 1)));
    return '''
{
  "phases": [
    {
      "name": "基础巩固",
      "tasks": [
        {"date": "$day0", "title": "背单词 Unit 1–2"},
        {"date": "$day0", "title": "阅读真题 ${base.year - 1} Text 1"},
        {"date": "$day1", "title": "翻译真题 2 篇"}
      ]
    }
  ]
}
''';
  }

  final String qa;
  final String plan;
}

/// 开发期 Mock AI：返回合法结构化 JSON 并走真实解析链路。
class MockAiClient implements AiClient {
  const MockAiClient({
    this.responses,
    this.latency = const Duration(milliseconds: 300),
  });

  /// 未注入时在每次生成时取当前日期构造默认样本。
  final MockAiResponses? responses;

  MockAiResponses get _resolvedResponses => responses ?? MockAiResponses();

  /// 模拟一次网络往返，让 P-09 生成中状态在真机上可见。
  final Duration latency;

  @override
  Future<QaAnswer> answerQuestion(String question) async {
    return AiResponseParser.parseQa(_resolvedResponses.qa);
  }

  @override
  Future<PlanDraft> generatePlan({
    required String examContent,
    required String ddl,
  }) async {
    if (latency > Duration.zero) {
      await Future<void>.delayed(latency);
    }
    return AiResponseParser.parsePlan(_resolvedResponses.plan);
  }
}
