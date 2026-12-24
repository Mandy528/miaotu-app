import 'package:flutter/widgets.dart';

/// DESIGN.md 3.1 UI 色板：只允许从这里取色。
abstract final class AppColors {
  static const Color primary = Color(0xFFA8C0DC);
  static const Color primaryDeep = Color(0xFF5F7FA8);
  static const Color primarySoft = Color(0xFFEDF2F9);
  static const Color textPrimary = Color(0xFF1F2328);
  static const Color textSecondary = Color(0xFF5C6672);
  static const Color textTertiary = Color(0xFF98A2AE);
  static const Color divider = Color(0xFFECEEF1);

  /// DESIGN.md 6.18 开关关闭态轨道：比 divider 深一档。
  static const Color dividerDark = Color(0xFFD6DBE1);
  static const Color bg = Color(0xFFFFFFFF);
  static const Color bgGroup = Color(0xFFF7F8FA);

  /// DESIGN.md 6.18 时间弹层选中带。
  static const Color surfaceTint = Color(0xFFF4F7FB);

  /// DESIGN.md 6.17 方向回答卡底部「用它生成计划」次按钮底色（bg-selected）。
  static const Color bgSelected = Color(0xFFE7EFF8);
  static const Color success = Color(0xFF4C9A6A);
  static const Color warning = Color(0xFFBF8A3C);
  static const Color error = Color(0xFFC25B52);

  /// DESIGN.md 6.20 长按操作条的删除键：error 文字 + 浅红底。
  static const Color errorSoft = Color(0xFFFBEFEE);

  /// DESIGN.md 6.12 Toast 底色：text-primary 90% 不透明。
  static const Color toastBackground = Color(0xE61F2328);
}

/// DESIGN.md 3.2 阴影。
abstract final class AppShadows {
  static const List<BoxShadow> card = <BoxShadow>[
    BoxShadow(color: Color(0x0F1F2328), offset: Offset(0, 2), blurRadius: 8),
  ];

  static const List<BoxShadow> fab = <BoxShadow>[
    BoxShadow(color: Color(0x80A8C0DC), offset: Offset(0, 4), blurRadius: 12),
  ];

  /// DESIGN.md 6.20 长按选中的抬高阴影：`0 6px 16px rgba(31,35,40,0.10)`。
  static const List<BoxShadow> selected = <BoxShadow>[
    BoxShadow(color: Color(0x1A1F2328), offset: Offset(0, 6), blurRadius: 16),
  ];

  /// 无阴影（透明占位）：与 [selected] 等长，便于选中态做插值。
  static const List<BoxShadow> none = <BoxShadow>[
    BoxShadow(color: Color(0x00000000), offset: Offset(0, 6), blurRadius: 16),
  ];
}

/// DESIGN.md 4 字体与排版：只用 6 级字号，全站统一字距 0（P3-3）。
abstract final class AppTextStyles {
  static const String fontFamily = 'HarmonyOS Sans SC';

  static const TextStyle pageTitle = TextStyle(
    fontSize: 28,
    fontWeight: FontWeight.w700,
    height: 1.3,
    letterSpacing: 0,
    color: AppColors.textPrimary,
  );

  static const TextStyle sectionTitle = TextStyle(
    fontSize: 22,
    fontWeight: FontWeight.w500,
    height: 1.3,
    letterSpacing: 0,
    color: AppColors.textPrimary,
  );

  static const TextStyle navEmphasis = TextStyle(
    fontSize: 17,
    fontWeight: FontWeight.w500,
    height: 1.4,
    letterSpacing: 0,
    color: AppColors.textPrimary,
  );

  static const TextStyle body = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w400,
    height: 1.5,
    letterSpacing: 0,
    color: AppColors.textPrimary,
  );

  static const TextStyle bodyMedium = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w500,
    height: 1.5,
    letterSpacing: 0,
    color: AppColors.textPrimary,
  );

  static const TextStyle auxiliary = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w400,
    height: 1.5,
    letterSpacing: 0,
    color: AppColors.textSecondary,
  );

  static const TextStyle auxiliaryTertiary = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w400,
    height: 1.5,
    letterSpacing: 0,
    color: AppColors.textTertiary,
  );

  static const TextStyle caption = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w500,
    height: 1.4,
    letterSpacing: 0,
  );

  /// 计划概览卡与详情页的考试内容标题：20/500（SPEC M2 2.2 P-07、P-11）。
  static const TextStyle cardTitle = TextStyle(
    fontSize: 20,
    fontWeight: FontWeight.w500,
    height: 1.3,
    letterSpacing: 0,
    color: AppColors.textPrimary,
  );

  /// 卡片内的主数字：22/700（SPEC M2 2.2 P-07、P-12）。
  static const TextStyle metric = TextStyle(
    fontSize: 22,
    fontWeight: FontWeight.w700,
    height: 1.3,
    letterSpacing: 0,
    color: AppColors.textPrimary,
  );
}

/// DESIGN.md 5 间距与圆角。
abstract final class AppSpacing {
  static const double page = 16;
  static const double card = 16;
  static const double section = 24;
  static const double fieldGap = 12;
}

abstract final class AppRadius {
  static const double card = 16;
  static const double control = 12;
  static const double tag = 8;
  static const double statusTag = 6;
  static const double sheetTop = 20;

  /// DESIGN.md 6.17 对话气泡：主体 16、指向一侧的圆角 4。
  static const double bubble = 16;
  static const double bubbleTail = 4;

  /// DESIGN.md 6.20 胶囊按钮与「已选 N 天」标签。
  static const double pill = 999;
}

/// DESIGN.md 6.17 / 6.20 底部输入栏尺寸：单容器双行（上行输入 + 圆形发送，
/// 下行拍照 / 相册胶囊），Toast 按这个高度上移。
abstract final class AppInputBar {
  static const double height = 112;
  static const double sendSize = 36;
  static const double pillHeight = 28;
  static const double thumbnailSize = 120;
}
