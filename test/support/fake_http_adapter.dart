import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// dio 的 HTTP 适配层替身：测试只替换这一层，其余真实（SPEC M11 5.1）。
class FakeHttpAdapter implements HttpClientAdapter {
  FakeHttpAdapter(this.handler);

  /// 每次请求的处理函数：可以返回成功响应，也可以直接抛 [DioException]。
  final FutureOr<ResponseBody> Function(RequestOptions options) handler;

  /// 按顺序记录收到的请求，供断言请求体、地址与模型名。
  final List<RequestOptions> requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

/// 一段合法的 chat/completions 响应：把 [content] 放进 message.content。
ResponseBody completionBody(String content, {int status = 200}) {
  return jsonBody(
    <String, Object?>{
      'choices': <Object?>[
        <String, Object?>{
          'message': <String, Object?>{'role': 'assistant', 'content': content},
        },
      ],
    },
    status: status,
  );
}

ResponseBody jsonBody(Object? json, {int status = 200}) {
  return ResponseBody.fromString(
    jsonEncode(json),
    status,
    headers: <String, List<String>>{
      Headers.contentTypeHeader: <String>[Headers.jsonContentType],
    },
  );
}

/// provider 的错误体：`{"error": {"code": 1211, "message": "..."}}`。
ResponseBody errorBody(int status, {Object? code, String message = 'error'}) {
  return jsonBody(
    <String, Object?>{
      'error': <String, Object?>{'code': code, 'message': message},
    },
    status: status,
  );
}
