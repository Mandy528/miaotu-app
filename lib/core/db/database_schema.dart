import 'package:sqflite/sqflite.dart';

/// 数据库结构以 docs/facts/database-schema.md 为唯一依据（SPEC 7.1）。
abstract final class DatabaseSchema {
  static const String databaseName = 'miaotu.db';

  /// 1.2.0 起为 2：wrong_questions 增加 mastered / mastered_at 与索引。
  /// 1.4.0 起为 3：新增 notes 表与 idx_notes_updated，既有表不改。
  static const int version = 3;

  static const List<String> tableNames = <String>[
    'categories',
    'wrong_questions',
    'plans',
    'plan_tasks',
    'checkin_records',
    'pending_submissions',
    'notes',
  ];

  static const List<String> indexNames = <String>[
    'idx_wrong_questions_category',
    'idx_plan_tasks_date',
    'idx_plan_tasks_plan',
    'idx_checkin_date',
    'idx_pending_status',
    'idx_wrong_questions_mastered',
    'idx_notes_updated',
  ];

  /// 打开数据库时启用外键（SQLite 默认关闭）。
  static Future<void> enableForeignKeys(Database database) {
    return database.execute('PRAGMA foreign_keys = ON');
  }

  static Future<void> create(Database database) async {
    await database.execute('''
CREATE TABLE categories (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  created_at INTEGER NOT NULL
)
''');

    await database.execute('''
CREATE TABLE wrong_questions (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  category_id INTEGER NOT NULL,
  question_text TEXT NOT NULL,
  answer TEXT NOT NULL,
  knowledge_points TEXT NOT NULL,
  similar_examples TEXT NOT NULL,
  pitfalls TEXT NOT NULL,
  should_save INTEGER NOT NULL DEFAULT 1,
  source_type TEXT NOT NULL,
  created_at INTEGER NOT NULL,
  mastered INTEGER NOT NULL DEFAULT 0,
  mastered_at INTEGER,
  FOREIGN KEY (category_id) REFERENCES categories(id) ON DELETE CASCADE
)
''');
    await database.execute(
      'CREATE INDEX idx_wrong_questions_category'
      ' ON wrong_questions(category_id)',
    );
    await database.execute(
      'CREATE INDEX idx_wrong_questions_mastered'
      ' ON wrong_questions(mastered)',
    );

    await database.execute('''
CREATE TABLE plans (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  exam_content TEXT NOT NULL,
  ddl TEXT NOT NULL,
  raw_plan_json TEXT NOT NULL,
  created_at INTEGER NOT NULL
)
''');

    await database.execute('''
CREATE TABLE plan_tasks (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  plan_id INTEGER NOT NULL,
  date TEXT NOT NULL,
  phase TEXT,
  title TEXT NOT NULL,
  sort_order INTEGER NOT NULL DEFAULT 0,
  FOREIGN KEY (plan_id) REFERENCES plans(id) ON DELETE CASCADE
)
''');
    await database.execute(
      'CREATE INDEX idx_plan_tasks_date ON plan_tasks(date)',
    );
    await database.execute(
      'CREATE INDEX idx_plan_tasks_plan ON plan_tasks(plan_id)',
    );

    await database.execute('''
CREATE TABLE checkin_records (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  task_id INTEGER NOT NULL,
  date TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'pending',
  updated_at INTEGER NOT NULL,
  UNIQUE (task_id, date),
  FOREIGN KEY (task_id) REFERENCES plan_tasks(id) ON DELETE CASCADE
)
''');
    await database.execute(
      'CREATE INDEX idx_checkin_date ON checkin_records(date)',
    );

    await database.execute('''
CREATE TABLE pending_submissions (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  type TEXT NOT NULL,
  payload_json TEXT NOT NULL,
  image_path TEXT,
  status TEXT NOT NULL DEFAULT 'pending',
  retry_count INTEGER NOT NULL DEFAULT 0,
  created_at INTEGER NOT NULL
)
''');
    await database.execute(
      'CREATE INDEX idx_pending_status ON pending_submissions(status)',
    );

    await _createNotes(database);
  }

  /// notes 表与索引：建库与 1.4.0 迁移共用同一段 SQL，保证两条路径结构一致。
  static Future<void> _createNotes(Database database) async {
    await database.execute('''
CREATE TABLE notes (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  title TEXT NOT NULL,
  content TEXT NOT NULL,
  keywords TEXT NOT NULL,
  source_type TEXT NOT NULL,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL
)
''');
    await database.execute(
      'CREATE INDEX idx_notes_updated ON notes(updated_at)',
    );
  }

  /// 按版本号顺序升级（SPEC M6 2.5）：只加列与索引，不整表重建。
  /// 抛出的错误由 sqflite 回滚事务并向上传递，应用不会带着半成品结构继续写。
  static Future<void> migrate(
    Database database,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 2) {
      await database.execute(
        'ALTER TABLE wrong_questions ADD COLUMN'
        ' mastered INTEGER NOT NULL DEFAULT 0',
      );
      await database.execute(
        'ALTER TABLE wrong_questions ADD COLUMN mastered_at INTEGER',
      );
      await database.execute(
        'CREATE INDEX idx_wrong_questions_mastered'
        ' ON wrong_questions(mastered)',
      );
    }
    if (oldVersion < 3) {
      // 只新增 notes 表与索引，不改既有表；失败由 sqflite 回滚并向上抛。
      await _createNotes(database);
    }
  }
}
