import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miaotu/app/providers.dart';
import 'package:miaotu/core/network/ai_client.dart';
import 'package:miaotu/core/network/ai_models.dart';
import 'package:miaotu/core/network/ai_response_parser.dart';
import 'package:miaotu/features/home/presentation/home_page.dart';

import 'support/test_app.dart';

void main() {
  testWidgets('AC-18 Mock 答疑与计划两类契约均可解析', (WidgetTester tester) async {
    await pumpApp(tester);

    final ProviderContainer container = ProviderScope.containerOf(
      tester.element(find.byType(HomePage)),
      listen: false,
    );
    final AiClient client = container.read(aiClientProvider);

    final QaAnswer? qa = await tester.runAsync(
      () => client.answerQuestion(
        const QaRequestInput(text: '示例题目：解方程 x-1=0'),
      ),
    );
    expect(qa, isNotNull);
    final QaAnswer answer = qa!;
    expect(answer.answer, isNotEmpty);
    expect(answer.knowledgePoints, isNotEmpty);
    expect(answer.similarExamples, isNotEmpty);
    expect(answer.pitfalls, isNotEmpty);
    expect(answer.shouldSave, isTrue);

    final PlanDraft? plan = await tester.runAsync(
      () => client.generatePlan(examContent: '考研数学', ddl: '2026-12-31'),
    );
    expect(plan, isNotNull);
    final PlanDraft draft = plan!;
    expect(draft.phases, isNotEmpty);
    expect(draft.phases.first.name, isNotEmpty);
    expect(draft.phases.first.tasks, isNotEmpty);
    expect(
      draft.phases.first.tasks.first.date,
      matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')),
    );
    expect(draft.phases.first.tasks.first.title, isNotEmpty);

    // Mock 结果不得出现在页面上。
    expect(find.textContaining('示例解答'), findsNothing);
    expect(find.text('今天还没有任务'), findsOneWidget);
  });

  testWidgets('AC-19 非法 JSON、缺字段、类型不符都返回解析失败', (WidgetTester tester) async {
    const Map<String, String> invalidQa = <String, String>{
      '非法 JSON': '{"answer": ',
      '缺少字段': '{"answer": "只有答案", "knowledgePoints": []}',
      '类型不符':
          '{"answer": 1, "knowledgePoints": [], '
          '"similarExamples": [], "pitfalls": [], "shouldSave": "true"}',
    };

    for (final MapEntry<String, String> entry in invalidQa.entries) {
      await pumpApp(tester, responses: MockAiResponses(qa: entry.value));
      final ProviderContainer container = ProviderScope.containerOf(
        tester.element(find.byType(HomePage)),
        listen: false,
      );
      final AiClient client = container.read(aiClientProvider);

      await tester.runAsync(() async {
        await expectLater(
          client.answerQuestion(const QaRequestInput(text: '任意问题')),
          throwsA(isA<AiParseException>()),
          reason: entry.key,
        );
      });

      expect(find.text('你好'), findsOneWidget, reason: '${entry.key} 不应导致崩溃');
      expect(find.textContaining('只有答案'), findsNothing);
    }

    await pumpApp(
      tester,
      responses: MockAiResponses(plan: '{"phases": [{"name": "阶段"}]}'),
    );
    final ProviderContainer container = ProviderScope.containerOf(
      tester.element(find.byType(HomePage)),
      listen: false,
    );

    await tester.runAsync(() async {
      await expectLater(
        container
            .read(aiClientProvider)
            .generatePlan(examContent: '考研数学', ddl: '2026-12-31'),
        throwsA(isA<AiParseException>()),
        reason: '计划缺少 tasks 字段',
      );
    });
  });
}
