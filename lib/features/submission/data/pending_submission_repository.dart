import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../../../core/db/app_database.dart';
import '../domain/pending_submission.dart';

/// 待提交队列的唯一数据访问点：复用 M1 的 `pending_submissions`，不改结构。
class PendingSubmissionRepository {
  PendingSubmissionRepository(this._database);

  final AppDatabase _database;

  /// 入队：返回记录 id，供会话内的排队气泡与后续替换使用。
  Future<int> enqueue({
    required PendingSubmissionType type,
    required Map<String, Object?> payload,
    String? imagePath,
  }) async {
    final Database database = await _database.open();
    return database.insert('pending_submissions', <String, Object?>{
      'type': type.dbValue,
      'payload_json': jsonEncode(payload),
      'image_path': imagePath,
      'status': PendingSubmissionStatus.pending.dbValue,
      'retry_count': 0,
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
  }

  /// 按入队顺序读取可自动重试的记录；串行重试以这个顺序为准。
  Future<List<PendingSubmission>> loadPending() async {
    return _query(
      'SELECT * FROM pending_submissions WHERE status = ? '
      'ORDER BY created_at ASC, id ASC',
      <Object?>[PendingSubmissionStatus.pending.dbValue],
    );
  }

  /// 重启后仍存在的全部记录（含已转手动的）。
  Future<List<PendingSubmission>> loadAll() async {
    return _query(
      'SELECT * FROM pending_submissions ORDER BY created_at ASC, id ASC',
    );
  }

  Future<PendingSubmission?> findById(int id) async {
    final List<PendingSubmission> rows = await _query(
      'SELECT * FROM pending_submissions WHERE id = ?',
      <Object?>[id],
    );
    return rows.isEmpty ? null : rows.single;
  }

  /// 成功处理后立即删除，不留历史（SPEC M4 2.2）。
  Future<void> delete(int id) async {
    final Database database = await _database.open();
    await database.delete(
      'pending_submissions',
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  /// 记一次失败：总尝试次数 +1；达到上限（首次 + 2 次自动重试）转手动并保留记录。
  Future<PendingSubmission?> recordFailure(int id) async {
    final PendingSubmission? row = await findById(id);
    if (row == null) {
      return null;
    }
    final int retryCount = row.retryCount + 1;
    final PendingSubmissionStatus status = retryCount >= PendingSubmission.maxAttempts
        ? PendingSubmissionStatus.manual
        : PendingSubmissionStatus.pending;
    final Database database = await _database.open();
    await database.update(
      'pending_submissions',
      <String, Object?>{'retry_count': retryCount, 'status': status.dbValue},
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
    return row.copyWith(retryCount: retryCount, status: status);
  }

  /// 手动重试失败后仍停在手动态，不再进入自动重试。
  Future<void> markManual(int id) async {
    final Database database = await _database.open();
    await database.update(
      'pending_submissions',
      <String, Object?>{'status': PendingSubmissionStatus.manual.dbValue},
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  /// 成功后清空图片路径（文件由调用方删除）。
  Future<void> clearImagePath(int id) async {
    final Database database = await _database.open();
    await database.update(
      'pending_submissions',
      <String, Object?>{'image_path': null},
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  Future<List<PendingSubmission>> _query(
    String sql, [
    List<Object?>? args,
  ]) async {
    final Database database = await _database.open();
    final List<Map<String, Object?>> rows = await database.rawQuery(sql, args);
    return <PendingSubmission>[
      for (final Map<String, Object?> row in rows)
        PendingSubmission(
          id: row['id']! as int,
          type: PendingSubmissionType.fromDb(row['type']! as String),
          payload:
              (jsonDecode(row['payload_json']! as String)
                  as Map<String, Object?>?) ??
              <String, Object?>{},
          imagePath: row['image_path'] as String?,
          status: PendingSubmissionStatus.fromDb(
            row['status'] as String? ?? 'pending',
          ),
          retryCount: (row['retry_count'] as int?) ?? 0,
          createdAt: (row['created_at'] as int?) ?? 0,
        ),
    ];
  }
}
