import 'package:flutter_test/flutter_test.dart';
import 'package:miaotu/app/app_dependencies.dart';
import 'package:miaotu/core/db/database_schema.dart';
import 'package:sqflite/sqflite.dart';

import 'support/test_app.dart';
import 'support/ui_actions.dart';

const Map<String, List<String>> expectedColumns = <String, List<String>>{
  'categories': <String>['id', 'name', 'created_at'],
  'wrong_questions': <String>[
    'id',
    'category_id',
    'question_text',
    'answer',
    'knowledge_points',
    'similar_examples',
    'pitfalls',
    'should_save',
    'source_type',
    'created_at',
    'mastered',
    'mastered_at',
  ],
  'plans': <String>['id', 'exam_content', 'ddl', 'raw_plan_json', 'created_at'],
  'plan_tasks': <String>[
    'id',
    'plan_id',
    'date',
    'phase',
    'title',
    'sort_order',
  ],
  'checkin_records': <String>['id', 'task_id', 'date', 'status', 'updated_at'],
  'pending_submissions': <String>[
    'id',
    'type',
    'payload_json',
    'image_path',
    'status',
    'retry_count',
    'created_at',
  ],
  'notes': <String>[
    'id',
    'title',
    'content',
    'keywords',
    'source_type',
    'created_at',
    'updated_at',
  ],
};

void main() {
  testWidgets('AC-15/AC-16/AC-17 七表、七索引、外键开启且业务表保持为空', (
    WidgetTester tester,
  ) async {
    final AppDependencies dependencies = await pumpApp(tester);

    // 先走一轮导航与保存配置，确认这些路径不会写业务表。
    await tapTab(tester, '我的');
    await tester.enterText(profileField(0), 'https://api.example.com/v1');
    await tester.enterText(profileField(1), 'miaotu-test-qa-model');
    await tester.enterText(profileField(2), 'miaotu-test-plan-model');
    await tester.enterText(profileField(3), 'sk-local-secret');
    await tester.tap(find.text('保存配置'));
    await tester.pump();
    await tapTab(tester, '计划');
    await tapTab(tester, '首页');

    final Database database = (await tester.runAsync(
      () => dependencies.database.open(),
    ))!;

    final List<Map<String, Object?>> tables = (await tester.runAsync(
      () => database.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table'"
        " AND name NOT LIKE 'sqlite_%'",
      ),
    ))!;
    expect(
      tables.map((Map<String, Object?> row) => row['name']).toSet(),
      DatabaseSchema.tableNames.toSet(),
    );

    for (final MapEntry<String, List<String>> entry
        in expectedColumns.entries) {
      final List<Map<String, Object?>> info = (await tester.runAsync(
        () => database.rawQuery('PRAGMA table_info(${entry.key})'),
      ))!;
      expect(
        info.map((Map<String, Object?> row) => row['name']).toList(),
        entry.value,
        reason: '${entry.key} 字段应与数据库设计一致',
      );
    }

    final List<Map<String, Object?>> indexes = (await tester.runAsync(
      () => database.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'index'"
        " AND name LIKE 'idx_%'",
      ),
    ))!;
    expect(
      indexes.map((Map<String, Object?> row) => row['name']).toSet(),
      DatabaseSchema.indexNames.toSet(),
    );

    final List<Map<String, Object?>> foreignKeys = (await tester.runAsync(
      () => database.rawQuery('PRAGMA foreign_keys'),
    ))!;
    expect(foreignKeys.first.values.first, 1);

    final Map<String, String> references = <String, String>{
      'wrong_questions': 'categories',
      'plan_tasks': 'plans',
      'checkin_records': 'plan_tasks',
    };
    for (final MapEntry<String, String> entry in references.entries) {
      final List<Map<String, Object?>> keys = (await tester.runAsync(
        () => database.rawQuery('PRAGMA foreign_key_list(${entry.key})'),
      ))!;
      expect(keys.single['table'], entry.value);
    }

    for (final String table in DatabaseSchema.tableNames) {
      final int? count = await tester.runAsync(() async {
        final List<Map<String, Object?>> rows = await database.rawQuery(
          'SELECT COUNT(*) AS count FROM $table',
        );
        return Sqflite.firstIntValue(rows) ?? -1;
      });
      expect(count, 0, reason: '$table 不应有伪造数据');
    }
  });
}
