import 'package:sqflite/sqflite.dart';

import '../../../core/db/app_database.dart';
import '../../../core/network/ai_models.dart';
import '../domain/note.dart';

/// 笔记的唯一数据访问点：读列表、写整份笔记、删除单条（SPEC M8 2.5）。
class NoteRepository {
  NoteRepository(this._database);

  final AppDatabase _database;

  /// 列表按最近保存时间倒序；同一时间按 id 倒序保持稳定（SPEC M8 2.4）。
  Future<List<Note>> loadAll() async {
    final Database database = await _database.open();
    final List<Map<String, Object?>> rows = await database.query(
      'notes',
      orderBy: 'updated_at DESC, id DESC',
    );
    return <Note>[
      for (final Map<String, Object?> row in rows) Note.fromRow(row),
    ];
  }

  Future<int> count() async {
    final Database database = await _database.open();
    final List<Map<String, Object?>> rows = await database.rawQuery(
      'SELECT COUNT(*) AS note_count FROM notes',
    );
    return Sqflite.firstIntValue(rows) ?? 0;
  }

  /// 新建：分节与关键词按 JSON TEXT 写入，图片不进库（SPEC M8 2.2）。
  Future<int> insert({
    required String title,
    required List<NoteSection> sections,
    required List<String> keywords,
    required NoteSource source,
    required int now,
  }) async {
    final Database database = await _database.open();
    return database.insert('notes', <String, Object?>{
      'title': title,
      'content': NoteJson.encodeSections(sections),
      'keywords': NoteJson.encodeKeywords(keywords),
      'source_type': source.dbValue,
      'created_at': now,
      'updated_at': now,
    });
  }

  /// 保存编辑：标题、分节与关键词一起覆盖，同时刷新 updated_at。
  Future<bool> update({
    required int id,
    required String title,
    required List<NoteSection> sections,
    required List<String> keywords,
    required int now,
  }) async {
    final Database database = await _database.open();
    final int rows = await database.update(
      'notes',
      <String, Object?>{
        'title': title,
        'content': NoteJson.encodeSections(sections),
        'keywords': NoteJson.encodeKeywords(keywords),
        'updated_at': now,
      },
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
    return rows > 0;
  }

  Future<bool> delete(int id) async {
    final Database database = await _database.open();
    final int rows = await database.delete(
      'notes',
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
    return rows > 0;
  }
}
