import 'package:sqflite/sqflite.dart';

/// 数据库结构以 docs/facts/database-schema.md 为唯一依据（SPEC 7.1）。
abstract final class DatabaseSchema {
  static const String databaseName = 'miaotu.db';
  static const int version = 1;

  static const List<String> tableNames = <String>[
    'categories',
    'wrong_questions',
    'plans',
    'plan_tasks',
    'checkin_records',
    'pending_submissions',
  ];

  static const List<String> indexNames = <String>[
    'idx_wrong_questions_category',
    'idx_plan_tasks_date',
    'idx_plan_tasks_plan',
    'idx_checkin_date',
    'idx_pending_status',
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
  FOREIGN KEY (category_id) REFERENCES categories(id) ON DELETE CASCADE
)
''');
    await database.execute(
      'CREATE INDEX idx_wrong_questions_category'
      ' ON wrong_questions(category_id)',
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
  }
}
