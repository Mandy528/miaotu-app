import 'dart:convert';

import 'ai_models.dart';

/// 解析失败：不做字段容错猜测，不造默认业务数据（SPEC 7.3）。
class AiParseException implements Exception {
  const AiParseException(this.message);

  final String message;

  @override
  String toString() => 'AiParseException: $message';
}

/// 严格按契约解析 AI 返回的 JSON，字段名、类型、结构都以技术方案为准。
abstract final class AiResponseParser {
  static final RegExp _datePattern = RegExp(r'^\d{4}-\d{2}-\d{2}$');

  static QaAnswer parseQa(String raw) {
    final Map<String, Object?> json = _decodeObject(raw, 'root');
    return QaAnswer(
      questionText: _string(json, 'questionText'),
      answer: _string(json, 'answer'),
      knowledgePoints: _stringList(json, 'knowledgePoints'),
      similarExamples: _stringList(json, 'similarExamples'),
      pitfalls: _stringList(json, 'pitfalls'),
      shouldSave: _bool(json, 'shouldSave'),
    );
  }

  static PlanDraft parsePlan(String raw) {
    final Map<String, Object?> json = _decodeObject(raw, 'root');
    final Object? phasesValue = json['phases'];
    if (phasesValue is! List<Object?>) {
      throw const AiParseException('字段 phases 必须是数组');
    }
    return PlanDraft(
      phases: <PlanPhase>[
        for (int i = 0; i < phasesValue.length; i++)
          _parsePhase(phasesValue[i], 'phases[$i]'),
      ],
      rawJson: raw,
    );
  }

  static PlanPhase _parsePhase(Object? value, String path) {
    if (value is! Map<String, Object?>) {
      throw AiParseException('字段 $path 必须是对象');
    }
    final Object? tasksValue = value['tasks'];
    if (tasksValue is! List<Object?>) {
      throw AiParseException('字段 $path.tasks 必须是数组');
    }
    return PlanPhase(
      name: _string(value, 'name', path: path),
      tasks: <PlanTask>[
        for (int i = 0; i < tasksValue.length; i++)
          _parseTask(tasksValue[i], '$path.tasks[$i]'),
      ],
    );
  }

  static PlanTask _parseTask(Object? value, String path) {
    if (value is! Map<String, Object?>) {
      throw AiParseException('字段 $path 必须是对象');
    }
    final String date = _string(value, 'date', path: path);
    if (!_datePattern.hasMatch(date) || DateTime.tryParse(date) == null) {
      throw AiParseException('字段 $path.date 必须是 YYYY-MM-DD');
    }
    return PlanTask(
      date: date,
      title: _string(value, 'title', path: path),
    );
  }

  static Map<String, Object?> _decodeObject(String raw, String path) {
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      throw AiParseException('字段 $path 不是合法 JSON');
    }
    if (decoded is! Map<String, Object?>) {
      throw AiParseException('字段 $path 必须是 JSON 对象');
    }
    return decoded;
  }

  static String _string(
    Map<String, Object?> json,
    String key, {
    String path = 'root',
  }) {
    final Object? value = json[key];
    if (value is! String || value.trim().isEmpty) {
      throw AiParseException('字段 $path.$key 必须是非空字符串');
    }
    return value;
  }

  static bool _bool(Map<String, Object?> json, String key) {
    final Object? value = json[key];
    if (value is! bool) {
      throw AiParseException('字段 root.$key 必须是布尔值');
    }
    return value;
  }

  static List<String> _stringList(Map<String, Object?> json, String key) {
    final Object? value = json[key];
    if (value is! List<Object?>) {
      throw AiParseException('字段 root.$key 必须是字符串数组');
    }
    final List<String> result = <String>[];
    for (final Object? item in value) {
      if (item is! String) {
        throw AiParseException('字段 root.$key 的元素必须是字符串');
      }
      result.add(item);
    }
    return result;
  }
}
