import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// M11 / 1.7.0 P1-1 防复发：Flutter 只在 debug / profile 变体注入 INTERNET 权限，
/// release 只合并 `android/app/src/main/AndroidManifest.xml`。
/// 一旦这里漏了声明，release 包在真机上所有网络请求都会失败（1.7.0+15 实测）。
void main() {
  test('release 清单必须声明 android.permission.INTERNET', () {
    final File manifest = File('android/app/src/main/AndroidManifest.xml');

    expect(manifest.existsSync(), isTrue, reason: 'release 只合并 main 的清单');
    final String xml = manifest.readAsStringSync();

    expect(
      RegExp(
        r'<uses-permission[^>]*android:name="android\.permission\.INTERNET"',
      ).hasMatch(xml),
      isTrue,
      reason: '缺 INTERNET 时 release 包无法发起任何真实 AI 请求',
    );
  });
}
