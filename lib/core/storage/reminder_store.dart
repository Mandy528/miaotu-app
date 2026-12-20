import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 提醒配置：开关 + 单一日时间（分钟数）。
/// 只写偏好存储，不新增表、不改表结构，也不进安全存储（SPEC M5 2.5、4）。
@immutable
class ReminderSettings {
  const ReminderSettings({
    this.enabled = false,
    this.minutes = defaultMinutes,
  });

  /// 默认关、默认 20:00；权限只在用户主动打开开关时申请，启动与进入「我的」
  /// 都不静默申请。
  static const int defaultMinutes = 20 * 60;

  /// 用户是否有意开启提醒；默认关，只有主动打开并取得授权才排期。
  final bool enabled;

  /// 一天内的分钟数，0–1439。
  final int minutes;
}

/// 提醒配置的持久化接缝：生产走 shared_preferences，测试用内存替身。
abstract interface class ReminderSettingsStore {
  Future<bool?> readEnabled();

  Future<int?> readMinutes();

  Future<void> writeEnabled(bool enabled);

  Future<void> writeMinutes(int minutes);
}

class SharedPreferencesReminderSettingsStore implements ReminderSettingsStore {
  SharedPreferencesReminderSettingsStore(this._preferences);

  static const String enabledKey = 'reminder.enabled';
  static const String minutesKey = 'reminder.minutes';

  final SharedPreferences _preferences;

  @override
  Future<bool?> readEnabled() async => _preferences.getBool(enabledKey);

  @override
  Future<int?> readMinutes() async => _preferences.getInt(minutesKey);

  @override
  Future<void> writeEnabled(bool enabled) async {
    await _preferences.setBool(enabledKey, enabled);
  }

  @override
  Future<void> writeMinutes(int minutes) async {
    await _preferences.setInt(minutesKey, minutes);
  }
}
