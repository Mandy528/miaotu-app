import '../utils/date_format.dart';
import 'ai_models.dart';
import 'ai_response_parser.dart';

/// AI 客户端契约：M3 仍只有 Mock 实现，不发起真实网络请求。
/// 图片以内存字节传入，请求结束即随调用栈丢弃（SPEC M3 2.5）。
abstract interface class AiClient {
  Future<QaAnswer> answerQuestion(QaRequestInput input);

  Future<PlanDraft> generatePlan({
    required String examContent,
    required String ddl,
  });

  /// 资料整理成笔记：图片以内存字节传入，请求结束即随调用栈丢弃（SPEC M8 2.2）。
  Future<NoteDraft> generateNote(NoteRequestInput input);

  /// 方向咨询：固定四段结构化回答，缺段即抛 [AiParseException]（SPEC M9 2.2）。
  Future<DirectionAnswer> answerDirection(DirectionRequestInput input);
}

/// Mock 返回的原始 JSON 文本，字段以技术方案契约为准。
class MockAiResponses {
  MockAiResponses({
    this.qa = defaultQaJson,
    String? plan,
    String? note,
    String? direction,
  }) : plan = plan ?? buildDefaultPlanJson(),
       note = note ?? defaultNoteJson,
       direction = direction ?? defaultDirectionJson;

  static const String defaultQaJson = '''
{
  "questionText": "示例题目：解方程 x² - 4 = 0",
  "answer": "示例解答：先把方程化为一般形式，再判断能否因式分解。",
  "knowledgePoints": ["一元二次方程的一般形式"],
  "similarExamples": ["解方程 x² - 4 = 0"],
  "pitfalls": ["开方时漏掉负根"],
  "shouldSave": true
}
''';

  /// 图片提问的默认样本：Mock 不接真实多模态，返回固定转写题干，
  /// 保证错题库能落一句可读的题目原文（SPEC M3 2.6）。
  static const String defaultPhotoQaJson = '''
{
  "questionText": "图片题目：已知函数 f(x)=x²-4x+3，求其在区间 [0,3] 上的最大值与最小值。",
  "answer": "示例解答：先配方得到 f(x)=(x-2)²-1，再比较区间端点与顶点的取值。",
  "knowledgePoints": ["二次函数配方", "闭区间最值"],
  "similarExamples": ["求 f(x)=x²-2x 在 [0,3] 上的最值"],
  "pitfalls": ["只看顶点，漏算区间端点"],
  "shouldSave": true
}
''';

  /// 默认笔记样本：合法三段结构，真机导入后可直接看到分节与关键词。
  static const String defaultNoteJson = '''
{
  "title": "二次函数闭区间最值",
  "sections": [
    {
      "heading": "核心方法",
      "points": [
        "先把函数配方写成顶点式",
        "比较顶点与区间两个端点的取值"
      ]
    },
    {
      "heading": "常见坑",
      "points": [
        "只看顶点，漏算区间端点"
      ]
    }
  ],
  "keywords": ["二次函数", "闭区间", "最值"]
}
''';

  /// 默认方向样本：合法四段结构，真机聊一句就能看到完整回答卡与按钮。
  static const String defaultDirectionJson = '''
{
  "conclusion": "半年准备省考可行，按「行测打底 → 申论成型 → 真题提速」三段走，每天 3 小时够用。",
  "path": [
    "前 2 个月把行测五大模块过一遍",
    "中间 2 个月申论每周 2 篇",
    "最后 2 个月整套真题限时"
  ],
  "milestones": [
    "提前 2 个月筛选岗位",
    "考前 8 周起每周一次全真模考"
  ],
  "pitfalls": [
    "只刷题不总结",
    "申论拖到最后才动笔"
  ]
}
''';

  /// 默认计划样本按当前本地日期生成：真机生成→采纳后首页立刻有今日任务，
  /// 避免固定日期过期导致 AC-10～AC-12 无法演示（P2-2）。
  /// [variant] 用于演示模式的样本轮换（SPEC M11 2.3）。
  static String buildDefaultPlanJson({DateTime? today, int variant = 0}) {
    final DateTime base = today ?? DateTime.now();
    final String day0 = AppDate.iso(base);
    final String day1 = AppDate.iso(base.add(const Duration(days: 1)));
    return switch (variant % 3) {
      1 => '''
{
  "phases": [
    {
      "name": "专项突破",
      "tasks": [
        {"date": "$day0", "title": "长难句拆解 10 句"},
        {"date": "$day0", "title": "完形真题 1 篇"},
        {"date": "$day1", "title": "写作模板整理 1 篇"}
      ]
    }
  ]
}
''',
      2 => '''
{
  "phases": [
    {
      "name": "冲刺模考",
      "tasks": [
        {"date": "$day0", "title": "整套真题限时 1 套"},
        {"date": "$day1", "title": "错题复盘 20 分钟"},
        {"date": "$day1", "title": "高频词再过一遍"}
      ]
    }
  ]
}
''',
      _ => '''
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
''',
    };
  }

  /// 演示模式的三份答疑样本：按会话内提问次数轮换（SPEC M11 2.3）。
  static const List<String> defaultQaSamples = <String>[
    '''
{
  "questionText": "示例题目：解方程 x² - 4 = 0",
  "answer": "示例解答：先把方程化为一般形式，再判断能否因式分解。",
  "knowledgePoints": ["一元二次方程的一般形式"],
  "similarExamples": ["解方程 x² - 4 = 0"],
  "pitfalls": ["开方时漏掉负根"],
  "shouldSave": true
}
''',
    '''
{
  "questionText": "示例题目：求函数 f(x)=x²-4x+3 的最小值",
  "answer": "示例解答：配方得 f(x)=(x-2)²-1，顶点处取最小值 -1。",
  "knowledgePoints": ["二次函数配方", "顶点与最值"],
  "similarExamples": ["求 f(x)=x²-2x 的最小值"],
  "pitfalls": ["忘记写出最小值对应的 x"],
  "shouldSave": true
}
''',
    '''
{
  "questionText": "示例题目：求 lim(x→2) (x²-4)/(x-2)",
  "answer": "示例解答：先因式分解约去 x-2，再代入 x=2，结果为 4。",
  "knowledgePoints": ["0/0 型极限", "因式分解约分"],
  "similarExamples": ["求 lim(x→3) (x²-9)/(x-3)"],
  "pitfalls": ["直接代入分母为 0"],
  "shouldSave": true
}
''',
  ];

  final String qa;
  final String plan;
  final String note;
  final String direction;
}

/// 开发期 Mock AI：返回合法结构化 JSON 并走真实解析链路。
/// 演示模式下按会话内提问 / 生成次数轮换三份样本，避免「每次都一样」（SPEC M11 2.3）。
class MockAiClient implements AiClient {
  MockAiClient({
    this.responses,
    this.latency = const Duration(milliseconds: 300),
  });

  /// 未注入时在每次生成时取当前日期构造默认样本。
  final MockAiResponses? responses;

  MockAiResponses get _resolvedResponses => responses ?? MockAiResponses();

  /// 模拟一次网络往返，让「正在解答」与 P-09 生成中在真机上可见。
  final Duration latency;

  int _qaTurns = 0;
  int _planTurns = 0;

  @override
  Future<QaAnswer> answerQuestion(QaRequestInput input) async {
    if (input.isEmpty) {
      throw const AiParseException('提问内容为空');
    }
    if (latency > Duration.zero) {
      await Future<void>.delayed(latency);
    }
    final int turn = _qaTurns++;
    final MockAiResponses? fixed = responses;
    final String raw;
    if (fixed != null) {
      raw = input.text.trim().isNotEmpty || !input.hasImage
          ? fixed.qa
          : MockAiResponses.defaultPhotoQaJson;
    } else if (input.hasImage && input.text.trim().isEmpty) {
      raw = MockAiResponses.defaultPhotoQaJson;
    } else {
      raw = MockAiResponses
          .defaultQaSamples[turn % MockAiResponses.defaultQaSamples.length];
    }
    return AiResponseParser.parseQa(raw);
  }

  @override
  Future<PlanDraft> generatePlan({
    required String examContent,
    required String ddl,
  }) async {
    if (latency > Duration.zero) {
      await Future<void>.delayed(latency);
    }
    final MockAiResponses? fixed = responses;
    final String raw = fixed != null
        ? fixed.plan
        : MockAiResponses.buildDefaultPlanJson(variant: _planTurns++);
    return AiResponseParser.parsePlan(raw);
  }

  @override
  Future<NoteDraft> generateNote(NoteRequestInput input) async {
    if (input.isEmpty) {
      throw const AiParseException('资料内容为空');
    }
    if (latency > Duration.zero) {
      await Future<void>.delayed(latency);
    }
    return AiResponseParser.parseNote(_resolvedResponses.note);
  }

  @override
  Future<DirectionAnswer> answerDirection(DirectionRequestInput input) async {
    if (input.isEmpty) {
      throw const AiParseException('方向提问内容为空');
    }
    if (latency > Duration.zero) {
      await Future<void>.delayed(latency);
    }
    return AiResponseParser.parseDirection(_resolvedResponses.direction);
  }
}
