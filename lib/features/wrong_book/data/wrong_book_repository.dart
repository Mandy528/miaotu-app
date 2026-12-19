import 'package:sqflite/sqflite.dart';

import '../../../core/db/app_database.dart';
import '../domain/wrong_question.dart';

/// 错题库的唯一数据访问点：分类与错题都通过应用根注入的同一数据库读写。
class WrongBookRepository {
  WrongBookRepository(this._database);

  final AppDatabase _database;

  /// 分类列表：题数由 LEFT JOIN 实时聚合，不落缓存字段（SPEC M3 2.4）。
  Future<List<WrongCategory>> loadCategories() async {
    final Database database = await _database.open();
    final List<Map<String, Object?>> rows = await database.rawQuery('''
SELECT c.id AS id, c.name AS name, COUNT(w.id) AS question_count
FROM categories c
LEFT JOIN wrong_questions w ON w.category_id = c.id
GROUP BY c.id, c.name
ORDER BY c.id ASC
''');
    return <WrongCategory>[
      for (final Map<String, Object?> row in rows)
        WrongCategory(
          id: row['id']! as int,
          name: row['name']! as String,
          questionCount: (row['question_count'] as int?) ?? 0,
        ),
    ];
  }

  Future<WrongCategory?> loadCategory(int id) async {
    final Database database = await _database.open();
    final List<Map<String, Object?>> rows = await database.rawQuery('''
SELECT c.id AS id, c.name AS name, COUNT(w.id) AS question_count
FROM categories c
LEFT JOIN wrong_questions w ON w.category_id = c.id
WHERE c.id = ?
GROUP BY c.id, c.name
''', <Object?>[id]);
    if (rows.isEmpty) {
      return null;
    }
    final Map<String, Object?> row = rows.first;
    return WrongCategory(
      id: row['id']! as int,
      name: row['name']! as String,
      questionCount: (row['question_count'] as int?) ?? 0,
    );
  }

  /// 新建分类：返回自增 id，名称两端空白已由调用方清理。
  Future<int> createCategory(String name) async {
    final Database database = await _database.open();
    return database.insert('categories', <String, Object?>{
      'name': name,
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
  }

  /// 录入一条错题：单事务写入（SPEC M3 2.3）；字段空值一律写空字符串。
  Future<int> insertQuestion({
    required int categoryId,
    required WrongQuestionDraft draft,
  }) async {
    final Database database = await _database.open();
    return database.transaction((Transaction transaction) async {
      return transaction.insert('wrong_questions', <String, Object?>{
        'category_id': categoryId,
        'question_text': draft.questionText,
        'answer': draft.answer,
        'knowledge_points': draft.knowledgePoints,
        'similar_examples': draft.similarExamples,
        'pitfalls': draft.pitfalls,
        'should_save': draft.shouldSave ? 1 : 0,
        'source_type': draft.source.dbValue,
        'created_at': DateTime.now().millisecondsSinceEpoch,
      });
    });
  }

  /// 题目列表：按收录时间倒序；题干返回完整原文，截断只在展示层做。
  Future<List<WrongQuestion>> loadQuestions(int categoryId) async {
    final Database database = await _database.open();
    final List<Map<String, Object?>> rows = await database.query(
      'wrong_questions',
      where: 'category_id = ?',
      whereArgs: <Object?>[categoryId],
      orderBy: 'created_at DESC, id DESC',
    );
    return <WrongQuestion>[
      for (final Map<String, Object?> row in rows) _toQuestion(row),
    ];
  }

  Future<WrongQuestion?> loadQuestion(int id) async {
    final Database database = await _database.open();
    final List<Map<String, Object?>> rows = await database.query(
      'wrong_questions',
      where: 'id = ?',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return _toQuestion(rows.first);
  }

  WrongQuestion _toQuestion(Map<String, Object?> row) {
    return WrongQuestion(
      id: row['id']! as int,
      categoryId: row['category_id']! as int,
      questionText: row['question_text']! as String,
      answer: row['answer']! as String,
      knowledgePoints: row['knowledge_points']! as String,
      similarExamples: row['similar_examples']! as String,
      pitfalls: row['pitfalls']! as String,
      shouldSave: (row['should_save']! as int) == 1,
      source: WrongQuestionSource.fromDb(row['source_type']! as String),
      createdAt: row['created_at']! as int,
    );
  }
}
