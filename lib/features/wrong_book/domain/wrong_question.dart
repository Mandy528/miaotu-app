import 'package:flutter/foundation.dart';

/// 来源类型固定三值（SPEC M3 2.5）：文字 text、拍照 photo、相册 album。
enum WrongQuestionSource {
  text('text'),
  photo('photo'),
  album('album');

  const WrongQuestionSource(this.dbValue);

  final String dbValue;

  static WrongQuestionSource fromDb(String value) {
    return values.firstWhere(
      (WrongQuestionSource source) => source.dbValue == value,
      orElse: () => text,
    );
  }
}

/// 分类及其题数：题数由数据库实时聚合，不缓存（SPEC M3 2.4）。
@immutable
class WrongCategory {
  const WrongCategory({
    required this.id,
    required this.name,
    required this.questionCount,
  });

  final int id;
  final String name;
  final int questionCount;
}

/// 一条错题：五要素文本原样保存，题干不截断（SPEC M3 2.4）。
@immutable
class WrongQuestion {
  const WrongQuestion({
    required this.id,
    required this.categoryId,
    required this.questionText,
    required this.answer,
    required this.knowledgePoints,
    required this.similarExamples,
    required this.pitfalls,
    required this.shouldSave,
    required this.source,
    required this.createdAt,
  });

  final int id;
  final int categoryId;
  final String questionText;
  final String answer;
  final String knowledgePoints;
  final String similarExamples;
  final String pitfalls;
  final bool shouldSave;
  final WrongQuestionSource source;

  /// 收录时间，毫秒时间戳；列表按它倒序。
  final int createdAt;
}

/// 待录入的错题内容：由一条 AI 回答生成，落库时补齐分类与时间。
@immutable
class WrongQuestionDraft {
  const WrongQuestionDraft({
    required this.questionText,
    required this.answer,
    required this.knowledgePoints,
    required this.similarExamples,
    required this.pitfalls,
    required this.shouldSave,
    required this.source,
  });

  final String questionText;
  final String answer;
  final String knowledgePoints;
  final String similarExamples;
  final String pitfalls;
  final bool shouldSave;
  final WrongQuestionSource source;
}
