/// 打卡三态：序列化值固定为 `done` / `partial` / `pending`，与数据库默认值一致
/// （SPEC M2 2.3）。任务没有任何记录时按 [pending] 展示，但不写库。
enum CheckinStatus {
  pending('pending', '未完成'),
  partial('partial', '部分完成'),
  done('done', '完成');

  const CheckinStatus(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static CheckinStatus fromDb(Object? value) {
    for (final CheckinStatus status in CheckinStatus.values) {
      if (status.dbValue == value) {
        return status;
      }
    }
    return CheckinStatus.pending;
  }
}
