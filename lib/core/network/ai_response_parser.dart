import 'dart:convert';

import '../utils/date_format.dart';
import 'ai_models.dart';

/// 解析失败：不做字段容错猜测，不造默认业务数据（SPEC 7.3）。
class AiParseException implements Exception {
  const AiParseException(this.message);

  final String message;

  @override
  String toString() => 'AiParseException: $message';
}

/// 严格按契约解析 AI 返回的 JSON，字段名、类型、结构都以技术方案为准。
/// 解析前统一剥掉可能残留的 ```json 代码块围栏（SPEC M11 2.2 第 3 条）。
abstract final class AiResponseParser {
  static final RegExp _datePattern = RegExp(r'^\d{4}-\d{2}-\d{2}$');
  static final RegExp _fencePattern = RegExp(
    r'^\s*```[a-zA-Z]*\s*\n?([\s\S]*?)\n?\s*```\s*$',
  );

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

  /// 笔记契约：title / sections[{heading, points[]}] / keywords 三段，
  /// 缺失或类型不符直接失败，不做字段猜测与补全（SPEC M8 2.2）。
  static NoteDraft parseNote(String raw) {
    final Map<String, Object?> json = _decodeObject(raw, 'root');
    final Object? sectionsValue = json['sections'];
    if (sectionsValue is! List<Object?> || sectionsValue.isEmpty) {
      throw const AiParseException('字段 sections 必须是非空数组');
    }
    return NoteDraft(
      title: _string(json, 'title'),
      sections: <NoteSection>[
        for (int i = 0; i < sectionsValue.length; i++)
          _parseNoteSection(sectionsValue[i], 'sections[$i]'),
      ],
      keywords: _stringList(json, 'keywords'),
    );
  }

  static NoteSection _parseNoteSection(Object? value, String path) {
    if (value is! Map<String, Object?>) {
      throw AiParseException('字段 $path 必须是对象');
    }
    final Object? pointsValue = value['points'];
    if (pointsValue is! List<Object?> || pointsValue.isEmpty) {
      throw AiParseException('字段 $path.points 必须是非空数组');
    }
    final List<String> points = <String>[];
    for (int i = 0; i < pointsValue.length; i++) {
      final Object? point = pointsValue[i];
      if (point is! String || point.trim().isEmpty) {
        throw AiParseException('字段 $path.points[$i] 必须是非空字符串');
      }
      points.add(point);
    }
    return NoteSection(
      heading: _string(value, 'heading', path: path),
      points: points,
    );
  }

  /// 方向契约：conclusion / path[] / milestones[] / pitfalls[] 四段，
  /// 任一段缺失、为空或类型不符直接失败（SPEC M9 2.2）。
  static DirectionAnswer parseDirection(String raw) {
    final Map<String, Object?> json = _decodeObject(raw, 'root');
    return DirectionAnswer(
      conclusion: _string(json, 'conclusion'),
      path: _points(json, 'path'),
      milestones: _points(json, 'milestones'),
      pitfalls: _points(json, 'pitfalls'),
    );
  }

  static PlanDraft parsePlan(String raw) {
    final String cleaned = stripCodeFence(raw);
    final Map<String, Object?> json = _decodeObject(cleaned, 'root');
    final Object? phasesValue = json['phases'];
    if (phasesValue is! List<Object?>) {
      throw const AiParseException('字段 phases 必须是数组');
    }
    return PlanDraft(
      phases: <PlanPhase>[
        for (int i = 0; i < phasesValue.length; i++)
          _parsePhase(phasesValue[i], 'phases[$i]'),
      ],
      rawJson: cleaned,
    );
  }

  /// 剥掉模型可能包上的 ```json / ``` 代码块围栏；没有围栏时原样返回。
  static String stripCodeFence(String raw) {
    final Match? match = _fencePattern.firstMatch(raw);
    if (match == null) {
      return raw;
    }
    return match.group(1) ?? raw;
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
    // 日期既要符合 YYYY-MM-DD，也要是真实存在的日期：13 月 40 日算解析失败。
    final DateTime? parsed = _datePattern.hasMatch(date)
        ? DateTime.tryParse(date)
        : null;
    if (parsed == null || AppDate.iso(parsed) != date) {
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
      decoded = jsonDecode(stripCodeFence(raw));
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

  /// 方向回答的要点段：必须是非空数组，元素为非空字符串，空元素视为缺段。
  static List<String> _points(Map<String, Object?> json, String key) {
    final Object? value = json[key];
    if (value is! List<Object?>) {
      throw AiParseException('字段 root.$key 必须是字符串数组');
    }
    if (value.isEmpty) {
      throw AiParseException('字段 root.$key 必须是非空数组');
    }
    final List<String> result = <String>[];
    for (final Object? item in value) {
      if (item is! String || item.trim().isEmpty) {
        throw AiParseException('字段 root.$key 的元素必须是非空字符串');
      }
      result.add(item);
    }
    return result;
  }
}
