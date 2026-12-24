import 'package:flutter/widgets.dart';

/// DESIGN.md 6.21 动效基线：全站时长、缓动与位移只在里定义，页面不得写死数字。
/// 系统「减少动态」的判断也只在这里做一次，组件通过 [AppMotion.reduce] /
/// [AppMotion.oneShot] / [AppMotion.loop] 取值，不各自读 MediaQuery。
abstract final class AppMotion {
  // ---- 时长（DESIGN.md 6.21） ----
  static const Duration pageEnter = Duration(milliseconds: 240);
  static const Duration pageExit = Duration(milliseconds: 200);
  static const Duration listItem = Duration(milliseconds: 240);
  static const Duration listStagger = Duration(milliseconds: 80);
  static const Duration checkinCheck = Duration(milliseconds: 320);
  static const Duration checkinFill = Duration(milliseconds: 150);
  static const Duration toastEnter = Duration(milliseconds: 200);
  static const Duration toastStay = Duration(milliseconds: 1600);
  static const Duration toastExit = Duration(milliseconds: 200);
  static const Duration press = Duration(milliseconds: 150);
  static const Duration actionBar = Duration(milliseconds: 220);
  static const Duration menuItem = Duration(milliseconds: 60);
  static const Duration rangeBand = Duration(milliseconds: 180);
  static const Duration focus = Duration(milliseconds: 150);
  static const Duration selection = Duration(milliseconds: 150);
  static const Duration glowLoop = Duration(milliseconds: 3400);
  static const Duration ringLoop = Duration(milliseconds: 2600);
  static const Duration skeletonLoop = Duration(milliseconds: 1200);
  static const Duration typingLoop = Duration(milliseconds: 1200);
  static const Duration typingStep = Duration(milliseconds: 200);

  /// 减少动态时一次性动效统一降为 120 ms 淡入。
  static const Duration reducedFade = Duration(milliseconds: 120);

  /// 列表首屏逐项递延只作用于前 6 项。
  static const int listStaggerMax = 6;

  // ---- 位移 ----
  static const double pageOffset = 28;
  static const double listOffset = 8;
  static const double focusLift = 4;

  // ---- 缓动 ----
  static const Curve enterCurve = Curves.easeOut;
  static const Curve exitCurve = Curves.easeOut;

  // ---- 缩放 ----
  static const double pressScale = 0.96;

  /// 系统「减少动态」的唯一判断点（SPEC 5.1）。
  static bool reduce(BuildContext context) {
    return MediaQuery.disableAnimationsOf(context);
  }

  /// 一次性动效：开启「减少动态」时降为 120 ms 淡入。
  static Duration oneShot(BuildContext context, Duration normal) {
    return reduce(context) ? reducedFade : normal;
  }

  /// 循环动效：开启「减少动态」时返回 null，调用方据此不再 repeat。
  static Duration? loop(BuildContext context, Duration normal) {
    return reduce(context) ? null : normal;
  }
}

/// 二级页进入：右移 28 px + 淡入，240 ms ease-out；返回 200 ms 反向。
/// 减少动态时只保留 120 ms 淡入。
class AppPageTransition extends StatelessWidget {
  const AppPageTransition({
    super.key,
    required this.animation,
    required this.child,
  });

  final Animation<double> animation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (AppMotion.reduce(context)) {
      return FadeTransition(
        opacity: CurvedAnimation(
          parent: animation,
          curve: Interval(
            0,
            AppMotion.reducedFade.inMilliseconds /
                AppMotion.pageEnter.inMilliseconds,
          ),
        ),
        child: child,
      );
    }
    return AnimatedBuilder(
      animation: animation,
      builder: (BuildContext context, Widget? child) {
        final double progress = AppMotion.enterCurve.transform(animation.value);
        return Opacity(
          opacity: progress,
          child: Transform.translate(
            offset: Offset(AppMotion.pageOffset * (1 - progress), 0),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}

/// 列表首屏：上移 8 px 淡入，逐项递延 80 ms，只作用于前 6 项；
/// 减少动态时整屏一次 120 ms 淡入，不再逐项等待。
/// 浮出菜单复用同一套递延，只把 [stagger] 换成 60 ms（DESIGN.md 6.21）。
class AppStaggeredEntrance extends StatefulWidget {
  const AppStaggeredEntrance({
    super.key,
    required this.index,
    required this.child,
    this.stagger = AppMotion.listStagger,
    this.duration = AppMotion.listItem,
    this.offset = AppMotion.listOffset,
  });

  final int index;
  final Widget child;
  final Duration stagger;
  final Duration duration;
  final double offset;

  @override
  State<AppStaggeredEntrance> createState() => _AppStaggeredEntranceState();
}

class _AppStaggeredEntranceState extends State<AppStaggeredEntrance>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  Animation<double>? _animation;
  bool? _reduced;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bool reduced = AppMotion.reduce(context);
    if (_reduced == reduced) {
      return;
    }
    _reduced = reduced;
    _controller?.dispose();
    final int index = widget.index.clamp(0, AppMotion.listStaggerMax - 1);
    final Duration delay = reduced
        ? Duration.zero
        : widget.stagger * index;
    final Duration total = (reduced ? AppMotion.reducedFade : widget.duration) +
        delay;
    final AnimationController controller = AnimationController(
      vsync: this,
      duration: total,
    );
    final double start = reduced
        ? 0
        : delay.inMilliseconds / total.inMilliseconds;
    _controller = controller;
    _animation = CurvedAnimation(
      parent: controller,
      curve: Interval(start, 1, curve: AppMotion.enterCurve),
    );
    controller.forward();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Animation<double>? animation = _animation;
    if (animation == null) {
      return widget.child;
    }
    return AnimatedBuilder(
      animation: animation,
      builder: (BuildContext context, Widget? child) {
        final double progress = animation.value;
        return Opacity(
          opacity: progress,
          child: Transform.translate(
            offset: Offset(0, widget.offset * (1 - progress)),
            child: child,
          ),
        );
      },
      child: widget.child,
    );
  }
}
