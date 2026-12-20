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

  /// 题目列表：按掌握状态筛选，收录时间倒序；题干返回完整原文，截断只在展示层做。
  Future<List<WrongQuestion>> loadQuestions({
    required int categoryId,
    required bool mastered,
  }) async {
    final Database database = await _database.open();
    final List<Map<String, Object?>> rows = await database.query(
      'wrong_questions',
      where: 'category_id = ? AND mastered = ?',
      whereArgs: <Object?>[categoryId, mastered ? 1 : 0],
      orderBy: 'created_at DESC, id DESC',
    );
    return <WrongQuestion>[
      for (final Map<String, Object?> row in rows) _toQuestion(row),
    ];
  }

  /// 复习范围：当前分类的未掌握题，收录时间升序、同时间按 id 升序（SPEC M6 2.2）。
  Future<List<WrongQuestion>> loadReviewQuestions(int categoryId) async {
    final Database database = await _database.open();
    final List<Map<String, Object?>> rows = await database.query(
      'wrong_questions',
      where: 'category_id = ? AND mastered = 0',
      whereArgs: <Object?>[categoryId],
      orderBy: 'created_at ASC, id ASC',
    );
    return <WrongQuestion>[
      for (final Map<String, Object?> row in rows) _toQuestion(row),
    ];
  }

  /// 两种掌握状态的数量：一次聚合，列表胶囊直接读它。
  Future<WrongQuestionCounts> loadCounts(int categoryId) async {
    final Database database = await _database.open();
    final List<Map<String, Object?>> rows = await database.rawQuery('''
SELECT mastered AS mastered, COUNT(*) AS question_count
FROM wrong_questions
WHERE category_id = ?
GROUP BY mastered
''', <Object?>[categoryId]);
    int unmastered = 0;
    int mastered = 0;
    for (final Map<String, Object?> row in rows) {
      final int count = (row['question_count'] as int?) ?? 0;
      if ((row['mastered'] as int?) == 1) {
        mastered = count;
      } else {
        unmastered = count;
      }
    }
    return WrongQuestionCounts(unmastered: unmastered, mastered: mastered);
  }

  /// 写入掌握状态：记住时同时记时间，取消标记时清空时间（SPEC M6 2.3）。
  Future<bool> setMastered({required int id, required bool mastered}) async {
    final Database database = await _database.open();
    final int rows = await database.update(
      'wrong_questions',
      <String, Object?>{
        'mastered': mastered ? 1 : 0,
        'mastered_at': mastered ? DateTime.now().millisecondsSinceEpoch : null,
      },
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
    return rows > 0;
  }

  Future<bool> moveToCategory({
    required int id,
    required int categoryId,
  }) async {
    final Database database = await _database.open();
    final int rows = await database.update(
      'wrong_questions',
      <String, Object?>{'category_id': categoryId},
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
    return rows > 0;
  }

  Future<bool> deleteQuestion(int id) async {
    final Database database = await _database.open();
    final int rows = await database.delete(
      'wrong_questions',
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
    return rows > 0;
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
      mastered: (row['mastered'] as int?) == 1,
      masteredAt: row['mastered_at'] as int?,
    );
  }
}
