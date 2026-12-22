import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:miaotu/app/app_dependencies.dart';
import 'package:miaotu/core/db/app_database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/test_app.dart';
import 'support/ui_actions.dart';

/// 1.1.0 的库结构（version 1）：wrong_questions 还没有 mastered / mastered_at。
/// 只用于造「老版本库」，不在产品代码里保留旧建表语句。
Future<void> createLegacyV1(Database database) async {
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
  await database.execute('CREATE INDEX idx_plan_tasks_date ON plan_tasks(date)');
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

Directory _tempDir() {
  final Directory dir = Directory.systemTemp.createTempSync('miaotu-migrate-');
  addTearDown(() {
    try {
      if (dir.existsSync()) {
        dir.deleteSync(recursive: true);
      }
    } on FileSystemException {
      // Windows 上库文件可能仍被进程占用，清理失败不影响用例结论。
    }
  });
  return dir;
}

/// 应用打开同一个库文件：迁移在 AppDatabase 的 onUpgrade 里真实执行。
Future<AppDependencies> openAppDatabase(
  WidgetTester tester,
  String path,
) async {
  final AppDependencies? dependencies = await tester.runAsync(() async {
    return buildTestDependencies(
      database: AppDatabase(
        factory: databaseFactoryFfiNoIsolate,
        resolvePath: () async => path,
      ),
    );
  });
  return dependencies!;
}

void main() {
  testWidgets('AC-14 老版本库 → 打开应用：新增两列与索引，旧题保留且均为未掌握', (
    WidgetTester tester,
  ) async {
    sqfliteFfiInit();
    final String path = '${_tempDir().path}/miaotu.db';

    // 用 1.1.0 的真实结构造一个 version 1 的库，并写入旧数据。
    await tester.runAsync(() async {
      final Database legacy = await databaseFactoryFfiNoIsolate.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (Database db, int version) => createLegacyV1(db),
        ),
      );
      final int categoryId = await legacy.insert(
        'categories',
        <String, Object?>{'name': '老分类', 'created_at': 1000},
      );
      await legacy.insert('wrong_questions', <String, Object?>{
        'category_id': categoryId,
        'question_text': '升级前录入的题目',
        'answer': '旧答案',
        'knowledge_points': '旧知识点',
        'similar_examples': '旧例题',
        'pitfalls': '旧坑',
        'should_save': 1,
        'source_type': 'text',
        'created_at': 1000,
      });
      await legacy.close();
    });

    configureTestView(tester);
    final AppDependencies dependencies = await openAppDatabase(tester, path);
    await showApp(tester, dependencies);
    await tapTab(tester, '错题库');
    await tester.pumpAndSettle();

    expect(find.text('老分类'), findsOneWidget);
    expect(find.text('1 题'), findsOneWidget);
    await tester.tap(find.text('老分类'));
    await tester.pumpAndSettle();
    expect(find.text('未掌握 1'), findsOneWidget);
    expect(find.text('已掌握 0'), findsOneWidget);
    expect(find.text('升级前录入的题目'), findsOneWidget);

    final List<String> columns = <String>[];
    final List<Map<String, Object?>> rows = <Map<String, Object?>>[];
    final List<Map<String, Object?>> indexes = <Map<String, Object?>>[];
    await tester.runAsync(() async {
      final Database database = await dependencies.database.open();
      final List<Map<String, Object?>> info = await database.rawQuery(
        'PRAGMA table_info(wrong_questions)',
      );
      columns.addAll(info.map((Map<String, Object?> row) => '${row['name']}'));
      rows.addAll(
        await database.rawQuery(
          'SELECT mastered, mastered_at FROM wrong_questions',
        ),
      );
      indexes.addAll(
        await database.rawQuery(
          "SELECT name FROM sqlite_master WHERE type = 'index'"
          " AND name = 'idx_wrong_questions_mastered'",
        ),
      );
    });

    expect(columns, containsAll(<String>['mastered', 'mastered_at']));
    expect(
      indexes,
      hasLength(1),
      reason: '迁移必须建出 idx_wrong_questions_mastered',
    );
    expect(rows.single['mastered'], 0, reason: '老数据一律视为未掌握');
    expect(rows.single['mastered_at'], isNull);
  });

  test('迁移执行失败时启动即报错，库停留在旧版本且没有半迁移结构', () async {
    sqfliteFfiInit();
    final String path = '${_tempDir().path}/miaotu.db';

    // 造一个「迁移只做了一半」的库：版本仍是 1，但 mastered 列已存在，
    // 打开应用时 ALTER TABLE 会失败。
    final Database broken = await databaseFactoryFfiNoIsolate.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (Database db, int version) => createLegacyV1(db),
      ),
    );
    await broken.execute(
      'ALTER TABLE wrong_questions ADD COLUMN'
      ' mastered INTEGER NOT NULL DEFAULT 0',
    );
    await broken.close();

    // 应用启动时打开同一个库：迁移失败必须抛出，不能带着半成品结构继续。
    await expectLater(
      buildTestDependencies(
        database: AppDatabase(
          factory: databaseFactoryFfiNoIsolate,
          resolvePath: () async => path,
        ),
      ),
      throwsA(anything),
    );

    final Database check = await databaseFactoryFfiNoIsolate.openDatabase(path);
    final List<Map<String, Object?>> version = await check.rawQuery(
      'PRAGMA user_version',
    );
    final List<Map<String, Object?>> info = await check.rawQuery(
      'PRAGMA table_info(wrong_questions)',
    );
    await check.close();

    expect(version.single.values.first, 1, reason: '失败后不得写入新版本号');
    expect(
      info.map((Map<String, Object?> row) => row['name']),
      isNot(contains('mastered_at')),
      reason: '失败后不得留下半迁移结构',
    );
  });
}
