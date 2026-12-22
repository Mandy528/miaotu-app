import 'package:flutter/foundation.dart';

/// 一次答疑请求：文字与图片至少一项非空（SPEC M3 2.1）。
/// 图片只随请求存在，不写库、不留长期文件。
@immutable
class QaRequestInput {
  const QaRequestInput({this.text = '', this.imageBytes});

  final String text;
  final Uint8List? imageBytes;

  bool get hasImage => imageBytes != null;

  bool get isEmpty => text.trim().isEmpty && imageBytes == null;
}

/// 答疑契约（docs/facts/technical-solution.md）：解析后的唯一内部结构。
/// questionText 为本次提问的题干原文（文字提问即原文字，图片提问为转写），
/// 是必填字段：缺失即解析失败，调用方不得用使用者输入兜底。
@immutable
class QaAnswer {
  const QaAnswer({
    required this.questionText,
    required this.answer,
    required this.knowledgePoints,
    required this.similarExamples,
    required this.pitfalls,
    required this.shouldSave,
  });

  final String questionText;
  final String answer;
  final List<String> knowledgePoints;
  final List<String> similarExamples;
  final List<String> pitfalls;
  final bool shouldSave;
}

/// 计划契约：阶段 → 任务（日期 + 标题）。
@immutable
class PlanDraft {
  const PlanDraft({required this.phases, this.rawJson = ''});

  final List<PlanPhase> phases;

  /// 模型原始返回文本，采纳时原样写入 `plans.raw_plan_json`（SPEC M2 2.5）。
  final String rawJson;
}

@immutable
class PlanPhase {
  const PlanPhase({required this.name, required this.tasks});

  final String name;
  final List<PlanTask> tasks;
}

@immutable
class PlanTask {
  const PlanTask({required this.date, required this.title});

  /// 本地日期文本 `YYYY-MM-DD`。
  final String date;
  final String title;
}

/// 一次笔记整理请求：文字与图片至少一项非空（SPEC M8 2.2）。
/// 图片只随请求存在，不写库、不留长期文件。
@immutable
class NoteRequestInput {
  const NoteRequestInput({this.text = '', this.imageBytes});

  final String text;
  final Uint8List? imageBytes;

  bool get hasImage => imageBytes != null;

  bool get isEmpty => text.trim().isEmpty && imageBytes == null;
}

/// 笔记契约：标题 + 分节（小标题 + 要点）+ 关键词，三段缺一即失败（SPEC M8 2.2）。
@immutable
class NoteDraft {
  const NoteDraft({
    required this.title,
    required this.sections,
    required this.keywords,
  });

  final String title;
  final List<NoteSection> sections;
  final List<String> keywords;
}

@immutable
class NoteSection {
  const NoteSection({required this.heading, required this.points});

  final String heading;
  final List<String> points;
}
