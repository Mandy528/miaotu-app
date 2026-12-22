import 'package:shared_preferences/shared_preferences.dart';

/// 自动重排的幂等标记：只记「计划 id + 最近重排日期」，不进数据库、不改表结构
/// （SPEC M7 2.1、4）。清数据或换机后重新计算一次，结果一致。
abstract interface class PlanAdjustStore {
  Future<String?> readLastReorderDate(int planId);

  Future<void> writeLastReorderDate(int planId, String date);
}

class SharedPreferencesPlanAdjustStore implements PlanAdjustStore {
  SharedPreferencesPlanAdjustStore(this._preferences);

  static String keyFor(int planId) => 'plan.reorder.last.$planId';

  final SharedPreferences _preferences;

  @override
  Future<String?> readLastReorderDate(int planId) async =>
      _preferences.getString(keyFor(planId));

  @override
  Future<void> writeLastReorderDate(int planId, String date) async {
    await _preferences.setString(keyFor(planId), date);
  }
}
