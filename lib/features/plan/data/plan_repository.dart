import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../../../core/db/app_database.dart';
import '../domain/checkin_status.dart';
import '../domain/plan_adjust.dart';
import '../domain/plan_draft_model.dart';
import '../domain/plan_models.dart';

/// 已打卡任务被改期或删除：锁定写在数据层，任何入口都绕不过（SPEC M7 4）。
class PlanTaskLockedException implements Exception {
  const PlanTaskLockedException();
}

/// 任务日期超出「今天 ~ 截止日」：数据层同样拒绝，不靠界面兜底（SPEC M7 2.3）。
class PlanTaskOutOfRangeException implements Exception {
  const PlanTaskOutOfRangeException();
}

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
      declaredPhases: _parseDeclaredPhases(plan['raw_plan_json']),
    );
  }

  /// 从 `plans.raw_plan_json` 还原阶段声明：只取阶段名与原始日期区间，
  /// 用于「任务被删空后阶段标题仍在」（SPEC M7 2.6）。解析失败按无声明处理。
  List<PlanDeclaredPhase> _parseDeclaredPhases(Object? rawJson) {
    if (rawJson is! String || rawJson.isEmpty) {
      return const <PlanDeclaredPhase>[];
    }
    try {
      final Object? decoded = jsonDecode(rawJson);
      if (decoded is! Map<String, Object?>) {
        return const <PlanDeclaredPhase>[];
      }
      final Object? phases = decoded['phases'];
      if (phases is! List<Object?>) {
        return const <PlanDeclaredPhase>[];
      }
      final List<PlanDeclaredPhase> declared = <PlanDeclaredPhase>[];
      for (final Object? phase in phases) {
        if (phase is! Map<String, Object?>) {
          continue;
        }
        final Object? tasks = phase['tasks'];
        if (tasks is! List<Object?>) {
          continue;
        }
        final List<String> dates = <String>[
          for (final Object? task in tasks)
            if (task is Map<String, Object?> && task['date'] is String)
              task['date']! as String,
        ]..sort();
        if (dates.isEmpty) {
          continue;
        }
        declared.add(
          PlanDeclaredPhase(
            name: phase['name'] is String && (phase['name']! as String).isNotEmpty
                ? phase['name']! as String
                : null,
            start: dates.first,
            end: dates.last,
          ),
        );
      }
      return declared;
    } catch (_) {
      return const <PlanDeclaredPhase>[];
    }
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
          // 计划内任务日期不得晚于截止日：越界压回截止日、任务保留（SPEC M7 2.7）。
          final String date = task.date.compareTo(ddl) > 0 ? ddl : task.date;
          final int sortOrder = orderByDate.update(
            date,
            (int value) => value + 1,
            ifAbsent: () => 0,
          );
          batch.insert('plan_tasks', <String, Object?>{
            'plan_id': planId,
            'date': date,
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

  /// 自动重排批量落库：只改日期与阶段，不动标题、阶段标题与截止日。
  Future<void> applyTaskDates(List<PlanTaskDateChange> changes) async {
    if (changes.isEmpty) {
      return;
    }
    final Database database = await _database.open();
    await database.transaction((Transaction transaction) async {
      final Batch batch = transaction.batch();
      for (final PlanTaskDateChange change in changes) {
        batch.update(
          'plan_tasks',
          <String, Object?>{'date': change.date, 'phase': change.phase},
          where: 'id = ?',
          whereArgs: <Object?>[change.id],
        );
      }
      await batch.commit(noResult: true);
    });
  }

  /// 手动改期：已打卡任务与越界日期都在数据层拒绝。
  Future<void> moveTask({
    required int taskId,
    required String date,
    required String? phase,
    required String today,
  }) async {
    final Database database = await _database.open();
    if (await _isCheckinLocked(database, taskId)) {
      throw const PlanTaskLockedException();
    }
    final String? ddl = await _ddlOfTask(database, taskId);
    if (_isOutOfRange(date: date, today: today, ddl: ddl)) {
      throw const PlanTaskOutOfRangeException();
    }
    await database.update(
      'plan_tasks',
      <String, Object?>{'date': date, 'phase': phase},
      where: 'id = ?',
      whereArgs: <Object?>[taskId],
    );
  }

  /// 编辑标题：只改文字，不涉及日期与阶段。
  Future<void> renameTask({required int taskId, required String title}) async {
    final Database database = await _database.open();
    await database.update(
      'plan_tasks',
      <String, Object?>{'title': title},
      where: 'id = ?',
      whereArgs: <Object?>[taskId],
    );
  }

  /// 新增任务：阶段由调用方按日期推导；同日追加到队尾。
  Future<void> insertTask({
    required int planId,
    required String date,
    required String? phase,
    required String title,
    required String today,
  }) async {
    final Database database = await _database.open();
    final String? ddl = await _ddlOfPlan(database, planId);
    if (_isOutOfRange(date: date, today: today, ddl: ddl)) {
      throw const PlanTaskOutOfRangeException();
    }
    final List<Map<String, Object?>> rows = await database.rawQuery(
      'SELECT MAX(sort_order) AS last_order FROM plan_tasks'
      ' WHERE plan_id = ? AND date = ?',
      <Object?>[planId, date],
    );
    final int sortOrder = (Sqflite.firstIntValue(rows) ?? -1) + 1;
    await database.insert('plan_tasks', <String, Object?>{
      'plan_id': planId,
      'date': date,
      'phase': phase,
      'title': title,
      'sort_order': sortOrder,
    });
  }

  /// 日期必须落在「今天 ~ 截止日」内；截止日缺失按越界处理。
  bool _isOutOfRange({
    required String date,
    required String today,
    required String? ddl,
  }) {
    if (ddl == null) {
      return true;
    }
    return date.compareTo(today) < 0 || date.compareTo(ddl) > 0;
  }

  Future<String?> _ddlOfTask(Database database, int taskId) async {
    final List<Map<String, Object?>> rows = await database.rawQuery(
      'SELECT p.ddl AS ddl FROM plan_tasks t'
      ' JOIN plans p ON p.id = t.plan_id WHERE t.id = ?',
      <Object?>[taskId],
    );
    return rows.isEmpty ? null : rows.single['ddl'] as String?;
  }

  Future<String?> _ddlOfPlan(Database database, int planId) async {
    final List<Map<String, Object?>> rows = await database.query(
      'plans',
      columns: <String>['ddl'],
      where: 'id = ?',
      whereArgs: <Object?>[planId],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.single['ddl'] as String?;
  }

  /// 删除任务：仅未打卡任务可删，打卡记录随外键级联删除。
  Future<void> deleteTask(int taskId) async {
    final Database database = await _database.open();
    if (await _isCheckinLocked(database, taskId)) {
      throw const PlanTaskLockedException();
    }
    await database.delete(
      'plan_tasks',
      where: 'id = ?',
      whereArgs: <Object?>[taskId],
    );
  }

  /// 已打卡锁定口径：该任务存在任意一条 done 记录（partial 仍算未完成）。
  Future<bool> _isCheckinLocked(Database database, int taskId) async {
    final List<Map<String, Object?>> rows = await database.rawQuery(
      'SELECT COUNT(*) FROM checkin_records WHERE task_id = ? AND status = ?',
      <Object?>[taskId, CheckinStatus.done.dbValue],
    );
    return (Sqflite.firstIntValue(rows) ?? 0) > 0;
  }
}
