import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miaotu/core/ui/app_bottom_nav.dart';

/// 点击底部 Tab 并等待切换动效结束。
Future<void> tapTab(WidgetTester tester, String label) async {
  await tester.tap(
    find.descendant(of: find.byType(AppBottomNav), matching: find.text(label)),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 250));
}

int currentTabIndex(WidgetTester tester) {
  return tester.widget<AppBottomNav>(find.byType(AppBottomNav)).currentIndex;
}

Color tabIconColor(WidgetTester tester, String label) {
  final AppTabItem item = appTabs.firstWhere(
    (AppTabItem element) => element.label == label,
  );
  final Icon icon = tester.widget<Icon>(
    find.descendant(
      of: find.byType(AppBottomNav),
      matching: find.byIcon(item.icon),
    ),
  );
  return icon.color!;
}

/// 定位「我的」页三个输入框（Base URL / 模型 / API Key）。
Finder profileField(int index) => find.byType(TextField).at(index);

/// P-08 考试内容输入框：页面另有「补充说明」，按 key 定位（SPEC M9 2.3）。
Finder planExamField() => find.descendant(
  of: find.byKey(const ValueKey<String>('plan-exam-field')),
  matching: find.byType(TextField),
);

/// P-08 补充说明输入框。
Finder planNoteField() => find.descendant(
  of: find.byKey(const ValueKey<String>('plan-note-field')),
  matching: find.byType(TextField),
);
