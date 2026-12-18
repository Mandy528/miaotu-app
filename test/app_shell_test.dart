import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miaotu/core/ui/app_bottom_nav.dart';
import 'package:miaotu/core/ui/app_card.dart';
import 'package:miaotu/core/ui/app_ip_image.dart';
import 'package:miaotu/core/ui/app_primary_button.dart';
import 'package:miaotu/core/ui/app_progress_bar.dart';
import 'package:miaotu/core/ui/app_text_field.dart';
import 'package:miaotu/core/ui/design_tokens.dart';
import 'package:miaotu/features/home/presentation/home_page.dart';
import 'package:miaotu/features/plan/presentation/plan_page.dart';
import 'package:miaotu/features/qa/presentation/qa_page.dart';
import 'package:miaotu/features/wrong_book/presentation/wrong_book_page.dart';

import 'support/test_app.dart';
import 'support/ui_actions.dart';

void main() {
  testWidgets('AC-01/AC-02 默认进入首页且 5 个 Tab 选中态正确', (WidgetTester tester) async {
    await pumpApp(tester);

    expect(find.byType(HomePage), findsOneWidget);
    expect(find.text('你好'), findsOneWidget);
    expect(currentTabIndex(tester), 0);

    for (final AppTabItem tab in appTabs) {
      expect(
        find.descendant(
          of: find.byType(AppBottomNav),
          matching: find.text(tab.label),
        ),
        findsOneWidget,
      );
      expect(
        tabIconColor(tester, tab.label),
        tab.label == '首页' ? AppColors.primaryDeep : AppColors.textTertiary,
      );
    }

    for (int index = 0; index < appTabs.length; index++) {
      await tapTab(tester, appTabs[index].label);
      expect(currentTabIndex(tester), index);
      for (int other = 0; other < appTabs.length; other++) {
        expect(
          tabIconColor(tester, appTabs[other].label),
          other == index ? AppColors.primaryDeep : AppColors.textTertiary,
        );
      }
    }
  });

  testWidgets('AC-03 三个占位页只有标题，没有业务元素', (WidgetTester tester) async {
    await pumpApp(tester);

    final Map<String, Type> pages = <String, Type>{
      '答疑': QaPage,
      '错题库': WrongBookPage,
      '计划': PlanPage,
    };

    for (final MapEntry<String, Type> entry in pages.entries) {
      await tapTab(tester, entry.key);
      final Finder page = find.byType(entry.value);

      expect(page, findsOneWidget);
      expect(
        find.descendant(of: page, matching: find.text(entry.key)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: page, matching: find.byType(Text)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: page, matching: find.byType(TextField)),
        findsNothing,
      );
      expect(
        find.descendant(of: page, matching: find.byType(AppTextField)),
        findsNothing,
      );
      expect(
        find.descendant(of: page, matching: find.byType(AppPrimaryButton)),
        findsNothing,
      );
      expect(
        find.descendant(of: page, matching: find.byType(AppCard)),
        findsNothing,
      );
      expect(
        find.descendant(of: page, matching: find.byType(Icon)),
        findsNothing,
      );
    }
  });

  testWidgets('AC-04 生成计划与悬浮按钮分别进入计划、答疑占位页', (WidgetTester tester) async {
    await pumpApp(tester);
    final SemanticsHandle semantics = tester.ensureSemantics();

    await tester.tap(find.text('生成计划'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(currentTabIndex(tester), 3);
    expect(find.byType(PlanPage), findsOneWidget);

    await tapTab(tester, '首页');
    await tester.tap(find.bySemanticsLabel('进入答疑'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(currentTabIndex(tester), 1);
    expect(find.byType(QaPage), findsOneWidget);

    semantics.dispose();
  });

  testWidgets('AC-05/AC-06/AC-07 首页结构与静态形象完整', (WidgetTester tester) async {
    await pumpApp(tester);

    expect(find.text('你好'), findsOneWidget);
    expect(
      find.textContaining(RegExp(r'^\d{1,2}月\d{1,2}日 · 星期[一二三四五六日]$')),
      findsOneWidget,
    );
    expect(find.text('今日进度'), findsOneWidget);
    expect(find.text('0 / 0'), findsOneWidget);
    expect(find.text('今日任务'), findsOneWidget);
    expect(find.text('今天还没有任务'), findsOneWidget);
    expect(find.text('生成计划后，任务会出现在这里'), findsOneWidget);
    expect(find.text('生成计划'), findsOneWidget);

    final AppProgressBar bar = tester.widget<AppProgressBar>(
      find.byType(AppProgressBar),
    );
    expect(bar.value, 0);

    expect(find.byType(AppIpImage), findsNWidgets(2));
    final List<AppIpImage> images = tester
        .widgetList<AppIpImage>(find.byType(AppIpImage))
        .toList();
    expect(
      images.map((AppIpImage image) => image.size),
      containsAll(<double>[120, 56]),
    );
    expect(
      images.every(
        (AppIpImage image) => image.variant == AppIpVariant.shoulder,
      ),
      isTrue,
    );

    // 悬浮按钮：56、距右 16、距底部 Tab 上 16。
    final Rect fabRect = tester.getRect(find.byType(AppIpImage).last);
    expect(fabRect.width, 56);
    expect(
      fabRect.right,
      closeTo(tester.getSize(find.byType(HomePage)).width - 16, 0.5),
    );
    expect(
      fabRect.bottom,
      closeTo(tester.getTopLeft(find.byType(AppBottomNav)).dy - 16, 0.5),
    );

    final double greetingY = tester.getTopLeft(find.text('你好')).dy;
    final double progressY = tester.getTopLeft(find.text('今日进度')).dy;
    final double tasksTitleY = tester.getTopLeft(find.text('今日任务')).dy;
    final double emptyTitleY = tester.getTopLeft(find.text('今天还没有任务')).dy;
    expect(greetingY, lessThan(progressY));
    expect(progressY, lessThan(tasksTitleY));
    expect(tasksTitleY, lessThan(emptyTitleY));
  });
}
