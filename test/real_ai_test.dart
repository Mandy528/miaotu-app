import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miaotu/app/app_dependencies.dart';
import 'package:miaotu/core/db/database_schema.dart';
import 'package:miaotu/core/network/ai_client.dart';
import 'package:miaotu/core/network/ai_client_router.dart';
import 'package:miaotu/core/network/ai_failure.dart';
import 'package:miaotu/core/network/ai_models.dart';
import 'package:miaotu/core/network/dio_ai_client.dart';
import 'package:miaotu/core/storage/api_config.dart';
import 'package:miaotu/core/storage/config_store.dart';
import 'package:miaotu/core/submission/submission_failure.dart';
import 'package:miaotu/core/ui/app_demo_banner.dart';
import 'package:miaotu/core/utils/plain_text.dart';
import 'package:sqflite/sqflite.dart';

import 'support/fake_http_adapter.dart';
import 'support/fakes.dart';
import 'support/test_app.dart';
import 'support/ui_actions.dart';

const ApiConfig _config = ApiConfig(
  baseUrl: 'https://open.bigmodel.cn/api/paas/v4',
  qaModel: 'glm-4.6v-flashx',
  planModel: 'glm-4.5-flash',
  apiKey: 'sk-unit-test-key-9f1c',
);

const String _qaJson =
    '{"questionText":"题干","answer":"解答","knowledgePoints":["k"],'
    '"similarExamples":["s"],"pitfalls":["p"],"shouldSave":true}';

const String _planJson =
    '{"phases":[{"name":"第 1 阶段 · 打基础","tasks":['
    '{"date":"2099-01-01","title":"通读第一章"}]}]}';

const String _directionJson =
    '{"conclusion":"可行","path":["第一步"],"milestones":["节点"],'
    '"pitfalls":["误区"]}';

DioAiClient _client(
  FakeHttpAdapter adapter, {
  ApiConfig config = _config,
  List<Duration> retryDelays = const <Duration>[
    Duration.zero,
    Duration.zero,
    Duration.zero,
  ],
}) {
  final Dio dio = Dio(BaseOptions(responseType: ResponseType.plain));
  dio.httpClientAdapter = adapter;
  return DioAiClient(
    configReader: () async => config,
    dio: dio,
    retryDelays: retryDelays,
  );
}

Map<String, Object?> _body(RequestOptions request) {
  return request.data! as Map<String, Object?>;
}

List<Object?> _messages(RequestOptions request) {
  return _body(request)['messages']! as List<Object?>;
}

Finder get _qaInput => find.byKey(const ValueKey<String>('qa-input'));
Finder get _qaSend => find.byKey(const ValueKey<String>('qa-send'));

void main() {
  group('DioAiClient 请求构造', () {
    test('AC-11 答疑请求：thinking 关闭、用答疑模型、地址与鉴权头正确', () async {
      final FakeHttpAdapter adapter = FakeHttpAdapter(
        (RequestOptions options) => completionBody(_qaJson),
      );
      final DioAiClient client = _client(adapter);

      final QaAnswer answer = await client.answerQuestion(
        const QaRequestInput(text: '光和作用的场所'),
      );

      expect(answer.answer, '解答');
      final RequestOptions request = adapter.requests.single;
      expect(
        request.uri.toString(),
        'https://open.bigmodel.cn/api/paas/v4/chat/completions',
      );
      expect(request.headers['Authorization'], 'Bearer ${_config.apiKey}');
      expect(request.receiveTimeout, const Duration(seconds: 90));

      final Map<String, Object?> body = _body(request);
      expect(body['model'], 'glm-4.6v-flashx');
      expect((body['thinking']! as Map<String, Object?>)['type'], 'disabled');
      // 答疑不强制 json_object（SPEC M11 2.4 只要求计划与方向）。
      expect(body.containsKey('response_format'), isFalse);

      final List<Object?> messages = _messages(request);
      expect(
        (messages.first! as Map<String, Object?>)['content'],
        contains('不要使用 LaTeX'),
      );
      expect(
        (messages.last! as Map<String, Object?>)['content'],
        '光和作用的场所',
      );
    });

    test('AC-12 计划与方向请求：用计划模型且带 json_object', () async {
      final FakeHttpAdapter adapter = FakeHttpAdapter(
        (RequestOptions options) => options.data.toString().contains('phases')
            ? completionBody(_planJson)
            : completionBody(_directionJson),
      );
      final DioAiClient client = _client(adapter);

      final PlanDraft plan = await client.generatePlan(
        examContent: '考研数学一',
        ddl: '2099-02-28',
      );
      expect(plan.phases.single.name, '第 1 阶段 · 打基础');

      final Map<String, Object?> planBody = _body(adapter.requests.first);
      expect(planBody['model'], 'glm-4.5-flash');
      expect(
        (planBody['response_format']! as Map<String, Object?>)['type'],
        'json_object',
      );
      expect(
        (_messages(adapter.requests.first).last! as Map<String, Object?>)['content'],
        contains('考研数学一'),
      );

      await client.answerDirection(
        const DirectionRequestInput(text: '想考公'),
      );
      final Map<String, Object?> directionBody = _body(adapter.requests.last);
      expect(directionBody['model'], 'glm-4.5-flash');
      expect(
        (directionBody['response_format']! as Map<String, Object?>)['type'],
        'json_object',
      );
      expect(
        (_messages(adapter.requests.last).last! as Map<String, Object?>)['content'],
        contains('想考公'),
      );
    });

    test('AC-12 返回被 ```json 围栏包裹时仍能解析', () async {
      final FakeHttpAdapter adapter = FakeHttpAdapter(
        (RequestOptions options) =>
            completionBody('```json\n$_planJson\n```'),
      );
      final DioAiClient client = _client(adapter);

      final PlanDraft plan = await client.generatePlan(
        examContent: '考研英语一',
        ddl: '2099-02-28',
      );

      expect(plan.phases.single.tasks.single.title, '通读第一章');
      expect(plan.rawJson.startsWith('```'), isFalse);
    });

    test('AC-05 图片提问：多模态 content 含 base64 data URL', () async {
      final FakeHttpAdapter adapter = FakeHttpAdapter(
        (RequestOptions options) => completionBody(_qaJson),
      );
      final DioAiClient client = _client(adapter);

      await client.answerQuestion(
        QaRequestInput(
          imageBytes: Uint8List.fromList(<int>[0xFF, 0xD8, 0xFF, 0xE0]),
        ),
      );

      final List<Object?> messages = _messages(adapter.requests.single);
      final List<Object?> content =
          (messages.last! as Map<String, Object?>)['content']! as List<Object?>;
      expect((content.first! as Map<String, Object?>)['type'], 'text');
      final Map<String, Object?> image =
          content.last! as Map<String, Object?>;
      expect(image['type'], 'image_url');
      final String url =
          (image['image_url']! as Map<String, Object?>)['url']! as String;
      expect(url.startsWith('data:image/jpeg;base64,'), isTrue);
    });

    test('AC-08 多轮上下文按顺序进入 messages', () async {
      final FakeHttpAdapter adapter = FakeHttpAdapter(
        (RequestOptions options) => completionBody(_qaJson),
      );
      final DioAiClient client = _client(adapter);

      await client.answerQuestion(
        const QaRequestInput(
          text: '再举个例子',
          history: <AiChatMessage>[
            AiChatMessage(role: 'user', content: '矩阵可逆的条件'),
            AiChatMessage(role: 'assistant', content: '{"answer":"det A ≠ 0"}'),
          ],
        ),
      );

      final List<Object?> messages = _messages(adapter.requests.single);
      expect(messages.length, 4);
      expect((messages[1]! as Map<String, Object?>)['role'], 'user');
      expect(
        (messages[1]! as Map<String, Object?>)['content'],
        '矩阵可逆的条件',
      );
      expect((messages[2]! as Map<String, Object?>)['role'], 'assistant');
      expect((messages[3]! as Map<String, Object?>)['content'], '再举个例子');
    });
  });

  group('DioAiClient 失败归一', () {
    test('AC-15 429 按 1/3/8 秒退避，三次后成功共 4 次请求', () async {
      int calls = 0;
      final FakeHttpAdapter adapter = FakeHttpAdapter((RequestOptions options) {
        calls += 1;
        return calls <= 3
            ? errorBody(429, code: 1305, message: 'busy')
            : completionBody(_qaJson);
      });
      final DioAiClient client = _client(adapter);

      final QaAnswer answer = await client.answerQuestion(
        const QaRequestInput(text: '限流重试'),
      );

      expect(answer.questionText, '题干');
      expect(adapter.requests.length, 4);
    });

    test('AC-15 一直 429：抛限流且不再进队列（由业务层决定）', () async {
      final FakeHttpAdapter adapter = FakeHttpAdapter(
        (RequestOptions options) => errorBody(429, code: 1302),
      );
      final DioAiClient client = _client(adapter);

      await expectLater(
        client.answerQuestion(const QaRequestInput(text: '限流')),
        throwsA(
          isA<AiRequestException>().having(
            (AiRequestException error) => error.kind,
            'kind',
            AiFailureKind.rateLimited,
          ),
        ),
      );
      expect(adapter.requests.length, 4);
    });

    test('AC-13 401/403 归一为 Key 无效', () async {
      for (final int status in <int>[401, 403]) {
        final FakeHttpAdapter adapter = FakeHttpAdapter(
          (RequestOptions options) => errorBody(status, code: 1000),
        );
        await expectLater(
          _client(adapter).answerQuestion(const QaRequestInput(text: '问题')),
          throwsA(
            isA<AiRequestException>()
                .having(
                  (AiRequestException error) => error.kind,
                  'kind',
                  AiFailureKind.invalidKey,
                )
                .having(
                  (AiRequestException error) => error.statusCode,
                  'statusCode',
                  status,
                ),
          ),
        );
        expect(adapter.requests.length, 1);
      }
    });

    test('AC-14 404 与 provider code=1211 都归一为模型名不存在', () async {
      final FakeHttpAdapter notFound = FakeHttpAdapter(
        (RequestOptions options) => errorBody(404, code: 1211),
      );
      await expectLater(
        _client(notFound).generatePlan(examContent: '考研', ddl: '2099-01-01'),
        throwsA(
          isA<AiRequestException>().having(
            (AiRequestException error) => error.kind,
            'kind',
            AiFailureKind.modelNotFound,
          ),
        ),
      );

      final FakeHttpAdapter badModel = FakeHttpAdapter(
        (RequestOptions options) => errorBody(400, code: 1211),
      );
      await expectLater(
        _client(badModel).generatePlan(examContent: '考研', ddl: '2099-01-01'),
        throwsA(
          isA<AiRequestException>().having(
            (AiRequestException error) => error.kind,
            'kind',
            AiFailureKind.modelNotFound,
          ),
        ),
      );
    });

    test('5xx 退避三次后归一为服务端错误', () async {
      final FakeHttpAdapter adapter = FakeHttpAdapter(
        (RequestOptions options) => errorBody(500),
      );
      await expectLater(
        _client(adapter).answerQuestion(const QaRequestInput(text: '问题')),
        throwsA(
          isA<AiRequestException>().having(
            (AiRequestException error) => error.kind,
            'kind',
            AiFailureKind.serverError,
          ),
        ),
      );
      expect(adapter.requests.length, 4);
    });

    test('AC-16 超时与断网分别归一为 timeout / offline', () async {
      final FakeHttpAdapter timeout = FakeHttpAdapter(
        (RequestOptions options) => throw DioException(
          requestOptions: options,
          type: DioExceptionType.receiveTimeout,
        ),
      );
      await expectLater(
        _client(timeout).answerQuestion(const QaRequestInput(text: '问题')),
        throwsA(
          isA<AiRequestException>().having(
            (AiRequestException error) => error.kind,
            'kind',
            AiFailureKind.timeout,
          ),
        ),
      );
      expect(timeout.requests.length, 1);

      final FakeHttpAdapter offline = FakeHttpAdapter(
        (RequestOptions options) => throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
        ),
      );
      await expectLater(
        _client(offline).answerQuestion(const QaRequestInput(text: '问题')),
        throwsA(
          isA<AiRequestException>().having(
            (AiRequestException error) => error.kind,
            'kind',
            AiFailureKind.offline,
          ),
        ),
      );
    });

    test('AC-18 解析失败不兜底：坏 JSON、缺 questionText、日期非法、content 为空', () async {
      Future<void> expectParseFailure(String content) async {
        final FakeHttpAdapter adapter = FakeHttpAdapter(
          (RequestOptions options) => completionBody(content),
        );
        await expectLater(
          _client(adapter).answerQuestion(const QaRequestInput(text: '问题')),
          throwsA(
            isA<AiRequestException>().having(
              (AiRequestException error) => error.kind,
              'kind',
              AiFailureKind.parseFailure,
            ),
          ),
        );
      }

      await expectParseFailure('这不是 JSON');
      await expectParseFailure('{"answer":"缺题干"}');
      await expectParseFailure('');

      final FakeHttpAdapter badDate = FakeHttpAdapter(
        (RequestOptions options) => completionBody(
          '{"phases":[{"name":"阶段","tasks":['
          '{"date":"2026-13-40","title":"任务"}]}]}',
        ),
      );
      await expectLater(
        _client(badDate).generatePlan(examContent: '考研', ddl: '2099-01-01'),
        throwsA(
          isA<AiRequestException>().having(
            (AiRequestException error) => error.kind,
            'kind',
            AiFailureKind.parseFailure,
          ),
        ),
      );
    });

    test('AC-19 Key 不进入异常信息与配置日志', () async {
      final FakeHttpAdapter adapter = FakeHttpAdapter(
        (RequestOptions options) => errorBody(401, code: 1000),
      );
      try {
        await _client(adapter).answerQuestion(const QaRequestInput(text: '问题'));
        fail('应当抛出 Key 无效');
      } on AiRequestException catch (error) {
        expect(error.toString(), isNot(contains(_config.apiKey)));
      }
      expect(_config.toString(), isNot(contains(_config.apiKey)));
      expect(_config.toString(), contains('***'));
    });

    test('AC-03 测试连接：成功 / 401 / 429，且不重试', () async {
      final FakeHttpAdapter ok = FakeHttpAdapter(
        (RequestOptions options) => completionBody('好的'),
      );
      expect((await _client(ok).probe(config: _config, model: 'glm-4.5-flash')).ok, isTrue);
      expect(_body(ok.requests.single)['max_tokens'], 8);

      final FakeHttpAdapter unauthorized = FakeHttpAdapter(
        (RequestOptions options) => errorBody(401, code: 1000),
      );
      final AiProbeResult invalid = await _client(
        unauthorized,
      ).probe(config: _config, model: 'glm-4.5-flash');
      expect(invalid.failure, AiFailureKind.invalidKey);
      expect(invalid.statusCode, 401);
      expect(unauthorized.requests.length, 1);

      final FakeHttpAdapter limited = FakeHttpAdapter(
        (RequestOptions options) => errorBody(429, code: 1305),
      );
      final AiProbeResult rateLimited = await _client(
        limited,
      ).probe(config: _config, model: 'glm-4.5-flash');
      expect(rateLimited.failure, AiFailureKind.rateLimited);
      expect(limited.requests.length, 1);
    });
  });

  group('P1-2 provider 业务错误归类与诊断日志', () {
    /// 捕获 debugPrint，断言日志内容（日志必须不含完整 Key，AC-19）。
    List<String> captureLogs() {
      final List<String> logs = <String>[];
      final DebugPrintCallback original = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) {
        if (message != null) {
          logs.add(message);
        }
      };
      addTearDown(() {
        debugPrint = original;
      });
      return logs;
    }

    test('200 + error code=401（智谱真实结构）归一为 Key 无效', () async {
      final List<String> logs = captureLogs();
      final FakeHttpAdapter adapter = FakeHttpAdapter(
        (RequestOptions options) => jsonBody(<String, Object?>{
          'error': <String, Object?>{
            'code': '401',
            'message': '令牌已过期或验证不正确',
          },
        }),
      );

      await expectLater(
        _client(adapter).answerQuestion(const QaRequestInput(text: '问题')),
        throwsA(
          isA<AiRequestException>()
              .having(
                (AiRequestException error) => error.kind,
                'kind',
                AiFailureKind.invalidKey,
              )
              .having(
                (AiRequestException error) => error.statusCode,
                'statusCode',
                isNull,
              )
              .having(
                (AiRequestException error) => error.providerCode,
                'providerCode',
                401,
              ),
        ),
      );
      final String line = logs.firstWhere(
        (String entry) => entry.contains('code=401'),
      );
      expect(line, contains('令牌已过期或验证不正确'));
      // 1.7.0+18：日志必须能核对最终 URL、模型名与 Key 后四位。
      expect(
        line,
        contains('url=https://open.bigmodel.cn/api/paas/v4/chat/completions'),
      );
      expect(line, contains('model=glm-4.6v-flashx'));
      expect(line, contains('keyTail=****9f1c'));
      expect(logs.any((String entry) => entry.contains(_config.apiKey)), isFalse);
    });

    test('200 + error code=1002：仍是 Key 无效，probe 用业务码展示', () async {
      final FakeHttpAdapter adapter = FakeHttpAdapter(
        (RequestOptions options) => jsonBody(<String, Object?>{
          'error': <String, Object?>{
            'code': '1002',
            'message': '令牌已过期或验证不正确',
          },
        }),
      );
      final DioAiClient client = _client(adapter);

      final AiProbeResult result = await client.probe(
        config: _config,
        model: 'glm-4.5-flash',
      );

      expect(result.failure, AiFailureKind.invalidKey);
      expect(result.statusCode, 1002);
    });

    test('200 + error code=1211 归一为模型名不存在', () async {
      final FakeHttpAdapter adapter = FakeHttpAdapter(
        (RequestOptions options) => jsonBody(<String, Object?>{
          'error': <String, Object?>{'code': '1211', 'message': '模型不存在'},
        }),
      );

      await expectLater(
        _client(adapter).generatePlan(examContent: '考研', ddl: '2099-01-01'),
        throwsA(
          isA<AiRequestException>().having(
            (AiRequestException error) => error.kind,
            'kind',
            AiFailureKind.modelNotFound,
          ),
        ),
      );
    });

    test('500 且响应不是 JSON：归类服务端错误，日志带截断片段且不含 Key', () async {
      final List<String> logs = captureLogs();
      final FakeHttpAdapter adapter = FakeHttpAdapter(
        (RequestOptions options) => ResponseBody.fromString(
          '<html><body>502 Bad Gateway</body></html>',
          500,
          headers: <String, List<String>>{
            Headers.contentTypeHeader: <String>['text/html'],
          },
        ),
      );

      await expectLater(
        _client(adapter).answerQuestion(const QaRequestInput(text: '问题')),
        throwsA(
          isA<AiRequestException>().having(
            (AiRequestException error) => error.kind,
            'kind',
            AiFailureKind.serverError,
          ),
        ),
      );

      expect(
        logs.any(
          (String line) =>
              line.contains('kind=serverError') &&
              line.contains('status=500') &&
              line.contains('Bad Gateway'),
        ),
        isTrue,
      );
      expect(logs.any((String line) => line.contains(_config.apiKey)), isFalse);
    });

    test('响应体回显 Key 时日志会脱敏', () async {
      final List<String> logs = captureLogs();
      final FakeHttpAdapter adapter = FakeHttpAdapter(
        (RequestOptions options) => jsonBody(<String, Object?>{
          'error': <String, Object?>{
            'code': '1214',
            'message': 'bad request, key=${_config.apiKey}',
          },
        }),
      );

      await expectLater(
        _client(adapter).answerQuestion(const QaRequestInput(text: '问题')),
        throwsA(isA<AiRequestException>()),
      );
      expect(logs, isNotEmpty);
      expect(logs.any((String line) => line.contains(_config.apiKey)), isFalse);
    });
  });

  group('1.7.0+18 地址规范化与实际请求地址', () {
    test('去首尾与中间空白、零宽字符', () {
      expect(
        ApiConfig.normalizeEndpoint(' https://a.b/c\u200B '),
        'https://a.b/c',
      );
      expect(ApiConfig.normalizeEndpoint('https://a.b/c d'), 'https://a.b/cd');
      expect(
        ApiConfig.normalizeEndpoint('\uFEFFhttps://a.b/c\n'),
        'https://a.b/c',
      );
    });

    test('只接受 https 且不含空白', () {
      expect(
        ApiConfig.isValidBaseUrl('https://open.bigmodel.cn/api/paas/v4'),
        isTrue,
      );
      expect(
        ApiConfig.isValidBaseUrl('http://open.bigmodel.cn/api/paas/v4'),
        isFalse,
      );
      expect(
        ApiConfig.isValidBaseUrl('https://open.bigmodel.cn/api paas'),
        isFalse,
      );
      expect(ApiConfig.isValidBaseUrl(''), isFalse);
    });

    test('实际请求地址保留完整 URL，尾斜杠归一且不重复拼接（AC-22）', () {
      expect(
        ApiConfig.requestUrlFor('https://open.bigmodel.cn/api/paas/v4/'),
        'https://open.bigmodel.cn/api/paas/v4/chat/completions',
      );
      expect(
        ApiConfig.requestUrlFor('https://open.bigmodel.cn/api/paas/v4'),
        'https://open.bigmodel.cn/api/paas/v4/chat/completions',
      );
      expect(
        ApiConfig.requestUrlFor(
          'https://open.bigmodel.cn/api/paas/v4/chat/completions',
        ),
        'https://open.bigmodel.cn/api/paas/v4/chat/completions',
      );
      expect(
        ApiConfig.requestUrlFor('https://open.bigmodel.cn//api/paas/v4//'),
        'https://open.bigmodel.cn/api/paas/v4/chat/completions',
      );
      expect(ApiConfig.requestUrlFor(''), '');
      expect(const ApiConfig.empty().requestUrl, '');
    });

    test('地址已含 /chat/completions 时请求不再重复拼接', () async {
      final FakeHttpAdapter adapter = FakeHttpAdapter(
        (RequestOptions options) => completionBody(_qaJson),
      );
      final DioAiClient client = _client(
        adapter,
        config: _config.copyWith(
          baseUrl: 'https://open.bigmodel.cn/api/paas/v4/chat/completions',
        ),
      );

      await client.answerQuestion(const QaRequestInput(text: '问题'));

      expect(
        adapter.requests.single.uri.toString(),
        'https://open.bigmodel.cn/api/paas/v4/chat/completions',
      );
    });
  });

  group('AiClientRouter 二选一装配', () {
    test('AC-05 演示样本按提问次数轮换三份，循环回第一份', () async {
      final MockAiClient client = MockAiClient(latency: Duration.zero);
      final QaAnswer first = await client.answerQuestion(
        const QaRequestInput(text: '第一问'),
      );
      final QaAnswer second = await client.answerQuestion(
        const QaRequestInput(text: '第二问'),
      );
      final QaAnswer third = await client.answerQuestion(
        const QaRequestInput(text: '第三问'),
      );
      final QaAnswer fourth = await client.answerQuestion(
        const QaRequestInput(text: '第四问'),
      );

      expect(second.questionText, isNot(first.questionText));
      expect(third.questionText, isNot(first.questionText));
      expect(third.questionText, isNot(second.questionText));
      expect(fourth.questionText, first.questionText);
    });

    test('AC-05/AC-06 Key 为空走 Mock 不发请求，填了 Key 立即走真实', () async {
      final FakeHttpAdapter adapter = FakeHttpAdapter(
        (RequestOptions options) => completionBody(_qaJson),
      );
      final Dio dio = Dio(BaseOptions(responseType: ResponseType.plain));
      dio.httpClientAdapter = adapter;
      ApiConfig current = const ApiConfig.empty().copyWith(
        baseUrl: _config.baseUrl,
        qaModel: _config.qaModel,
        planModel: _config.planModel,
      );
      final AiClientRouter router = AiClientRouter(
        configReader: () async => current,
        demo: MockAiClient(latency: Duration.zero),
        real: DioAiClient(configReader: () async => current, dio: dio),
      );

      final QaAnswer demo = await router.answerQuestion(
        const QaRequestInput(text: '演示提问'),
      );
      expect(adapter.requests, isEmpty);
      expect(demo.questionText, contains('示例题目'));

      current = _config;
      final QaAnswer real = await router.answerQuestion(
        const QaRequestInput(text: '真实提问'),
      );
      expect(adapter.requests.length, 1);
      expect(real.answer, '解答');
    });
  });

  group('失败文案与动作归一', () {
    test('AC-13/AC-14/AC-15 七类失败的文案与去向只有一处定义', () {
      expect(
        SubmissionCopy.aiFailureMessage(AiFailureKind.invalidKey, SubmissionTarget.qa),
        'API Key 无效或已过期',
      );
      expect(
        SubmissionCopy.aiFailureMessage(
          AiFailureKind.modelNotFound,
          SubmissionTarget.qa,
        ),
        '模型名不存在',
      );
      expect(
        SubmissionCopy.aiFailureMessage(
          AiFailureKind.rateLimited,
          SubmissionTarget.plan,
        ),
        '当前模型拥挤，稍后再试',
      );
      expect(
        SubmissionCopy.aiFailureMessage(
          AiFailureKind.timeout,
          SubmissionTarget.qa,
        ),
        '服务不可达，可稍后重试',
      );
      expect(
        SubmissionCopy.aiFailureMessage(
          AiFailureKind.parseFailure,
          SubmissionTarget.qa,
        ),
        '回答格式不对，请重试',
      );

      expect(AiFailureActions.needsConfigure(AiFailureKind.invalidKey), isTrue);
      expect(
        AiFailureActions.needsConfigure(AiFailureKind.modelNotFound),
        isTrue,
      );
      expect(
        AiFailureActions.needsChangeModel(AiFailureKind.rateLimited),
        isTrue,
      );
      expect(AiFailureActions.needsConfigure(AiFailureKind.rateLimited), isFalse);
      expect(
        AiFailureActions.label(AiFailureAction.configure),
        '去配置',
      );
      expect(
        AiFailureActions.label(AiFailureAction.changeModel),
        '去换模型',
      );
    });
  });

  group('展示层排版兜底', () {
    test('AC-20 剥掉残留的 LaTeX 定界符，正文不动', () {
      expect(PlainText.stripMathDelimiters(r'\(x^2\)'), 'x^2');
      expect(PlainText.stripMathDelimiters(r'\[0/0\]'), '0/0');
      expect(PlainText.stripMathDelimiters(r'$\lim(x\to a)$'), r'\lim(x\to a)');
      expect(PlainText.stripMathDelimiters(r'$$x²$$'), 'x²');
      expect(PlainText.stripMathDelimiters('lim(x→a) 与 0/0'), 'lim(x→a) 与 0/0');
    });

    testWidgets('AC-20 回答卡不显示 LaTeX 定界符', (WidgetTester tester) async {
      final String raw = jsonEncode(<String, Object?>{
        'questionText': r'求 \(\lim(x\to 0) \frac{\sin x}{x}\)',
        'answer': r'\(0/0\) 型，用等价无穷小：\$\sin x \sim x\$',
        'knowledgePoints': <String>[r'\(x\to 0\) 的等价无穷小'],
        'similarExamples': <String>[r'\[x/x\]'],
        'pitfalls': <String>[r'写成 \(\infty\)'],
        'shouldSave': true,
      });
      final ScriptedAiClient aiClient = ScriptedAiClient(
        qaResponses: <String>[raw],
      );
      await pumpApp(tester, aiClient: aiClient);
      await tapTab(tester, '答疑');

      await tester.enterText(_qaInput, '这道极限怎么做');
      await tester.pump();
      await tester.tap(_qaSend);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.textContaining(r'\('), findsNothing);
      expect(find.textContaining(r'\)'), findsNothing);
      expect(find.textContaining(r'$'), findsNothing);
      expect(find.textContaining('0/0'), findsWidgets);
    });
  });

  group('应用内接线', () {
    testWidgets('AC-05 计划需求输入页同样固定显示演示标注条', (
      WidgetTester tester,
    ) async {
      await pumpApp(tester, aiConfigured: false);
      await tapTab(tester, '计划');
      await tester.tap(find.text('生成计划'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(AppDemoBanner), findsOneWidget);
      expect(find.text('演示数据 · 未配置 API Key'), findsOneWidget);
      expect(find.text('考试内容'), findsOneWidget);
    });

    testWidgets('AC-05/AC-06 演示模式不发请求；填 Key 后下一次提问发真实请求', (
      WidgetTester tester,
    ) async {
      final FakeHttpAdapter adapter = FakeHttpAdapter(
        (RequestOptions options) => completionBody(_qaJson),
      );
      final Dio dio = Dio(BaseOptions(responseType: ResponseType.plain));
      dio.httpClientAdapter = adapter;
      final FakeConfigStore configStore = FakeConfigStore();
      final FakeSecureKeyStore secureKeyStore = FakeSecureKeyStore();
      final AiClientRouter router = AiClientRouter(
        configReader: () => readApiConfig(configStore, secureKeyStore),
        demo: MockAiClient(latency: Duration.zero),
        real: DioAiClient(
          configReader: () => readApiConfig(configStore, secureKeyStore),
          dio: dio,
        ),
      );

      await pumpApp(
        tester,
        configStore: configStore,
        secureKeyStore: secureKeyStore,
        aiClient: router,
      );

      await tapTab(tester, '答疑');
      expect(find.byType(AppDemoBanner), findsOneWidget);

      await tester.enterText(_qaInput, '第一个问题');
      await tester.pump();
      await tester.tap(_qaSend);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(adapter.requests, isEmpty);
      expect(
        find.text('示例解答：先把方程化为一般形式，再判断能否因式分解。'),
        findsOneWidget,
      );

      await openAiConfigPage(tester);
      await tester.enterText(profileField(3), 'sk-widget-key');
      await leaveAiConfigPage(tester);

      await tapTab(tester, '答疑');
      expect(find.byType(AppDemoBanner), findsNothing);

      await tester.enterText(_qaInput, '第二个问题');
      await tester.pump();
      await tester.tap(_qaSend);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(adapter.requests.length, 1);
      final RequestOptions request = adapter.requests.single;
      expect(
        request.uri.toString(),
        '${ApiConfig.defaultBaseUrl}/chat/completions',
      );
      expect(_body(request)['model'], ApiConfig.defaultQaModel);
      expect(find.text('解答'), findsOneWidget);

      // 第二次请求带上了第一轮的上下文（SPEC M11 2.4）。
      final List<Object?> messages = _messages(request);
      expect(messages.length, greaterThan(2));
    });

    testWidgets('AC-14 模型名不存在：只给「去配置」，不给重试', (
      WidgetTester tester,
    ) async {
      final FakeHttpAdapter adapter = FakeHttpAdapter(
        (RequestOptions options) => errorBody(404, code: 1211),
      );
      final Dio dio = Dio(BaseOptions(responseType: ResponseType.plain));
      dio.httpClientAdapter = adapter;
      final FakeConfigStore configStore = FakeConfigStore.configured();
      final FakeSecureKeyStore secureKeyStore = FakeSecureKeyStore.configured();
      final AiClientRouter router = AiClientRouter(
        configReader: () => readApiConfig(configStore, secureKeyStore),
        demo: MockAiClient(latency: Duration.zero),
        real: DioAiClient(
          configReader: () => readApiConfig(configStore, secureKeyStore),
          dio: dio,
        ),
      );
      await pumpApp(
        tester,
        configStore: configStore,
        secureKeyStore: secureKeyStore,
        aiClient: router,
      );

      await tapTab(tester, '答疑');
      await tester.enterText(_qaInput, '模型名写错的问题');
      await tester.pump();
      await tester.tap(_qaSend);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('模型名不存在'), findsOneWidget);
      expect(find.text('去配置'), findsOneWidget);
      expect(find.text('重试'), findsNothing);
    });

    testWidgets('AC-13 Key 无效：错误卡给文案与「去配置」，且不进离线队列', (
      WidgetTester tester,
    ) async {
      final FakeHttpAdapter adapter = FakeHttpAdapter(
        (RequestOptions options) => errorBody(401, code: 1000),
      );
      final Dio dio = Dio(BaseOptions(responseType: ResponseType.plain));
      dio.httpClientAdapter = adapter;
      final FakeConfigStore configStore = FakeConfigStore.configured();
      final FakeSecureKeyStore secureKeyStore = FakeSecureKeyStore.configured();
      final AiClientRouter router = AiClientRouter(
        configReader: () => readApiConfig(configStore, secureKeyStore),
        demo: MockAiClient(latency: Duration.zero),
        real: DioAiClient(
          configReader: () => readApiConfig(configStore, secureKeyStore),
          dio: dio,
        ),
      );
      final AppDependencies dependencies = await pumpApp(
        tester,
        configStore: configStore,
        secureKeyStore: secureKeyStore,
        aiClient: router,
      );

      await tapTab(tester, '答疑');
      await tester.enterText(_qaInput, 'Key 错了的问题');
      await tester.pump();
      await tester.tap(_qaSend);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('API Key 无效或已过期'), findsOneWidget);
      expect(find.text('去配置'), findsOneWidget);
      expect(find.text('重试'), findsOneWidget);

      final int queued = (await tester.runAsync(() async {
        final Database database = await dependencies.database.open();
        final List<Map<String, Object?>> rows = await database.rawQuery(
          'SELECT COUNT(*) AS count FROM pending_submissions',
        );
        return Sqflite.firstIntValue(rows) ?? -1;
      }))!;
      expect(queued, 0);

      // AC-19：完整 Key 不出现在任何 SQLite 表里。
      final List<String> leaks = (await tester.runAsync(() async {
        final Database database = await dependencies.database.open();
        final List<String> found = <String>[];
        for (final String table in DatabaseSchema.tableNames) {
          final List<Map<String, Object?>> rows = await database.query(table);
          for (final Map<String, Object?> row in rows) {
            for (final Object? value in row.values) {
              if (value is String && value.contains('sk-miaotu-test')) {
                found.add(table);
              }
            }
          }
        }
        return found;
      }))!;
      expect(leaks, isEmpty);

      // 「去配置」直接进 P-16「AI 配置」（DESIGN 6.22）。
      await tester.tap(find.text('去配置'));
      await tester.pumpAndSettle();
      expect(find.text('AI 配置'), findsOneWidget);
      expect(find.text('恢复默认'), findsOneWidget);
    });
  });
}

