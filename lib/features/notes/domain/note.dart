import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../core/network/ai_models.dart';

/// 笔记来源：决定列表卡上显示的来源类型（SPEC M8 2.4、数据库设计 notes.source_type）。
enum NoteSource {
  photo('photo', '拍照'),
  album('album', '相册'),
  text('text', '文字');

  const NoteSource(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static NoteSource fromDb(String value) {
    return NoteSource.values.firstWhere(
      (NoteSource source) => source.dbValue == value,
      orElse: () => NoteSource.text,
    );
  }
}

/// 一条已入库的笔记：整份内容以 JSON TEXT 存储，不拆子表（SPEC M8 2.5）。
@immutable
class Note {
  const Note({
    required this.id,
    required this.title,
    required this.sections,
    required this.keywords,
    required this.source,
    required this.createdAt,
    required this.updatedAt,
  });

  factory Note.fromRow(Map<String, Object?> row) {
    return Note(
      id: row['id']! as int,
      title: row['title']! as String,
      sections: NoteJson.decodeSections(row['content']! as String),
      keywords: NoteJson.decodeKeywords(row['keywords']! as String),
      source: NoteSource.fromDb(row['source_type']! as String),
      createdAt: row['created_at']! as int,
      updatedAt: row['updated_at']! as int,
    );
  }

  final int id;
  final String title;
  final List<NoteSection> sections;
  final List<String> keywords;
  final NoteSource source;
  final int createdAt;
  final int updatedAt;

  /// 列表卡摘要：按小节顺序拼接要点，展示层再截断成两行。
  String get summary =>
      sections.expand((NoteSection section) => section.points).join(' · ');

  /// 列表卡元信息：`来源 · M月D日`（按最近保存时间）。
  String get metaLabel {
    final DateTime date = DateTime.fromMillisecondsSinceEpoch(updatedAt);
    return '${source.label} · ${date.month}月${date.day}日';
  }

  /// 搜索文本：标题、小节标题、要点与关键词同时参与匹配（SPEC M8 2.4）。
  String get searchText {
    final StringBuffer buffer = StringBuffer(title);
    for (final NoteSection section in sections) {
      buffer
        ..write('\n')
        ..write(section.heading)
        ..write('\n')
        ..write(section.points.join('\n'));
    }
    buffer
      ..write('\n')
      ..write(keywords.join('\n'));
    return buffer.toString().toLowerCase();
  }
}

/// 搜索：空格分隔的多个关键词必须全部命中；空查询返回原列表（SPEC M8 2.4）。
List<Note> searchNotes(List<Note> notes, String query) {
  final List<String> terms = query
      .toLowerCase()
      .split(RegExp(r'\s+'))
      .where((String term) => term.isNotEmpty)
      .toList();
  if (terms.isEmpty) {
    return notes;
  }
  return <Note>[
    for (final Note note in notes)
      if (terms.every(note.searchText.contains)) note,
  ];
}

/// 正文与关键词的 JSON 编解码：字段名与数据库设计一致，读写共用一套实现。
abstract final class NoteJson {
  static String encodeSections(List<NoteSection> sections) {
    return jsonEncode(<Map<String, Object?>>[
      for (final NoteSection section in sections)
        <String, Object?>{
          'heading': section.heading,
          'points': section.points,
        },
    ]);
  }

  static List<NoteSection> decodeSections(String raw) {
    final Object? decoded = jsonDecode(raw);
    if (decoded is! List<Object?>) {
      return const <NoteSection>[];
    }
    return <NoteSection>[
      for (final Object? item in decoded)
        if (item is Map<String, Object?> && item['heading'] is String)
          NoteSection(
            heading: item['heading']! as String,
            points: <String>[
              for (final Object? point in (item['points'] as List<Object?>?) ??
                  const <Object?>[])
                if (point is String) point,
            ],
          ),
    ];
  }

  static String encodeKeywords(List<String> keywords) => jsonEncode(keywords);

  static List<String> decodeKeywords(String raw) {
    final Object? decoded = jsonDecode(raw);
    if (decoded is! List<Object?>) {
      return const <String>[];
    }
    return <String>[
      for (final Object? item in decoded)
        if (item is String) item,
    ];
  }
}
