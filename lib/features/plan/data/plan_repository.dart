import 'package:sqflite/sqflite.dart';

import '../../../core/db/app_database.dart';
import '../domain/checkin_status.dart';
import '../domain/plan_draft_model.dart';
import '../domain/plan_models.dart';

/// 计划与打卡的唯一数据访问点；每次打开都复用应用根注入的同一数据库。
class PlanRepository {
  PlanRepository(this._database);

  final AppDatabase _database;

  /// 读取当前计划及全部任务（含打卡状态）。首版只保留一份计划。
  Future<ActivePlan?> loadActivePlan() async {
    final Database database = await _database.open();
    final List<Map<String, Object?>> plans = await database.query(
      'plans',
      orderBy: 'id DESC',
      limit: 1,
    );
    if (plans.isEmpty) {
      return null;
    }
    final Map<String, Object?> plan = plans.first;
    final List<Map<String, Object?>> rows = await database.rawQuery(
      '''
SELECT
  t.id AS id,
  t.date AS date,
  t.phase AS phase,
  t.title AS title,
  t.sort_order AS sort_order,
  c.status AS checkin_status
FROM plan_tasks t
LEFT JOIN checkin_records c
  ON c.task_id = t.id AND c.date = t.date
WHERE t.plan_id = ?
ORDER BY t.date ASC, t.sort_order ASC, t.id ASC
''',
      <Object?>[plan['id']],
    );

    return ActivePlan(
      id: plan['id']! as int,
      examContent: plan['exam_content']! as String,
      ddl: plan['ddl']! as String,
      createdAt: plan['created_at']! as int,
      tasks: <PlanTaskEntry>[
        for (final Map<String, Object?> row in rows)
          PlanTaskEntry(
            id: row['id']! as int,
            date: row['date']! as String,
            phase: row['phase'] as String?,
            title: row['title']! as String,
            sortOrder: (row['sort_order'] as int?) ?? 0,
            recordStatus: row['checkin_status'] == null
                ? null
                : CheckinStatus.fromDb(row['checkin_status']),
          ),
      ],
    );
  }

  /// 采纳计划：单事务（SPEC M2 2.4）。覆盖时先清空旧计划的任务与打卡，
  /// 再写新计划与新任务；任一步失败整体回滚，不留中间态。
  Future<void> adoptPlan({
    required String examContent,
    required String ddl,
    required PlanDraftModel draft,
  }) async {
    final Database database = await _database.open();
    await database.transaction((Transaction transaction) async {
      await transaction.rawDelete(
        'DELETE FROM checkin_records WHERE task_id IN '
        '(SELECT id FROM plan_tasks)',
      );
      await transaction.delete('plan_tasks');
      await transaction.delete('plans');

      final int planId = await transaction.insert('plans', <String, Object?>{
        'exam_content': examContent,
        'ddl': ddl,
        'raw_plan_json': draft.rawJson,
        'created_at': DateTime.now().millisecondsSinceEpoch,
      });

      final Map<String, int> orderByDate = <String, int>{};
      final Batch batch = transaction.batch();
      for (final PlanDraftPhase phase in draft.phases) {
        for (final PlanDraftTask task in phase.tasks) {
          final int sortOrder = orderByDate.update(
            task.date,
            (int value) => value + 1,
            ifAbsent: () => 0,
          );
          batch.insert('plan_tasks', <String, Object?>{
            'plan_id': planId,
            'date': task.date,
            'phase': phase.name.isEmpty ? null : phase.name,
            'title': task.title,
            'sort_order': sortOrder,
          });
        }
      }
      await batch.commit(noResult: true);
    });
  }

  /// 打卡：`INSERT OR REPLACE`，依赖 `UNIQUE (task_id, date)`。
  Future<void> saveCheckin({
    required int taskId,
    required String date,
    required CheckinStatus status,
  }) async {
    final Database database = await _database.open();
    await database.insert('checkin_records', <String, Object?>{
      'task_id': taskId,
      'date': date,
      'status': status.dbValue,
      'updated_at': DateTime.now().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }
}
