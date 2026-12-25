import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miaotu/core/ui/app_bottom_nav.dart';
import 'package:miaotu/core/utils/date_format.dart';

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

/// 定位「AI 配置」页四个输入框（服务地址 / 答疑模型 / 计划模型 / API Key）。
Finder profileField(int index) => find.byType(TextField).at(index);

/// P-13「我的」→ P-16「AI 配置」（DESIGN 6.22：P-13 只放入口列表项）。
Future<void> openAiConfigPage(WidgetTester tester) async {
  await tapTab(tester, '我的');
  await tester.tap(find.byKey(const ValueKey<String>('profile-ai-config')));
  await tester.pumpAndSettle();
}

/// 离开 P-16 即保存：点顶部返回，回到「我的」（SPEC M11 2.7）。
Future<void> leaveAiConfigPage(WidgetTester tester) async {
  await tester.tap(find.bySemanticsLabel('返回'));
  await tester.pumpAndSettle();
}

/// P-16「测试连接」：先按同一套规则保存，再从存储读配置发请求。
Future<void> tapTestConnection(WidgetTester tester) async {
  final Finder button = find.byKey(const ValueKey<String>('ai-test-connection'));
  await tester.pumpAndSettle();
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pump();
  await tester.pump();
}

/// 输入框当前实际渲染出来的文字：API Key 之类掩码字段要用它断言，
/// [TextEditingController.text] 里始终是明文（SPEC M11 2.7）。
String renderedFieldText(WidgetTester tester, Finder field) {
  final EditableText editable = tester.widget<EditableText>(
    find.descendant(of: field, matching: find.byType(EditableText)),
  );
  final TextSpan span = editable.controller.buildTextSpan(
    context: tester.element(field),
    style: editable.style,
    withComposing: false,
  );
  return span.text ?? '';
}

/// 「我的」页 →「复习笔记」：AI 配置卡片变长后该行常不在首屏，先滚到可见再点。
Future<void> tapProfileNotes(WidgetTester tester) async {
  final Finder notes = find.byKey(const ValueKey<String>('profile-notes'));
  await tester.ensureVisible(notes);
  await tester.pumpAndSettle();
  await tester.tap(notes);
  await tester.pumpAndSettle();
}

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

/// 区间日历：翻到目标月份（相对当前月）后点某一天。
Future<void> tapRangeDay(WidgetTester tester, DateTime target) async {
  final DateTime now = DateTime.now();
  int delta = (target.year - now.year) * 12 + target.month - now.month;
  while (delta > 0) {
    await tester.tap(find.byKey(const ValueKey<String>('range-picker-next')));
    await tester.pump();
    delta -= 1;
  }
  while (delta < 0) {
    await tester.tap(find.byKey(const ValueKey<String>('range-picker-prev')));
    await tester.pump();
    delta += 1;
  }
  await tester.tap(
    find.byKey(ValueKey<String>('range-picker-day-${AppDate.iso(target)}')),
  );
  await tester.pump();
}

/// P-08 计划周期：打开区间日历 → 点起点 → 点终点 → 确定（SPEC M10 2.1）。
/// 区间只在输入层，落库仍只取终点。
Future<void> pickPlanPeriod(
  WidgetTester tester, {
  required DateTime start,
  required DateTime end,
}) async {
  await tester.tap(find.byKey(const ValueKey<String>('plan-period-row')));
  await tester.pumpAndSettle();
  await tapRangeDay(tester, start);
  await tapRangeDay(tester, end);
  await tester.tap(
    find.byKey(const ValueKey<String>('range-picker-confirm')),
  );
  await tester.pumpAndSettle();
}

/// 长按列表条目进入选中态并等待操作条上浮（SPEC M10 2.2）。
Future<void> longPressSelection(WidgetTester tester, Finder finder) async {
  await tester.longPress(finder);
  await tester.pumpAndSettle();
}
