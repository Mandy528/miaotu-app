import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/ui/app_toast.dart';
import '../features/reminder/application/reminder_controller.dart';
import 'app_dependencies.dart';
import 'app_router.dart';
import 'app_theme.dart';
import 'providers.dart';

/// 应用根组件：唯一入口，依赖从根部注入。
class MiaotuApp extends StatefulWidget {
  const MiaotuApp({super.key, required this.dependencies});

  final AppDependencies dependencies;

  @override
  State<MiaotuApp> createState() => _MiaotuAppState();
}

class _MiaotuAppState extends State<MiaotuApp> {
  final GlobalKey<NavigatorState> _rootNavigatorKey =
      GlobalKey<NavigatorState>();
  late final GoRouter _router = createAppRouter(
    rootNavigatorKey: _rootNavigatorKey,
  );

  @override
  Widget build(BuildContext context) {
    return ProviderScope(
      overrides: [
        appDependenciesProvider.overrideWithValue(widget.dependencies),
      ],
      child: _ReminderOpenListener(
        // 点击提醒通知直接进首页，不停留在二级页面（SPEC M5 2.3）。
        onOpenHome: () => _router.go('/home'),
        child: MaterialApp.router(
          title: '喵途',
          debugShowCheckedModeBanner: false,
          theme: buildAppTheme(),
          routerConfig: _router,
          builder: (BuildContext context, Widget? child) {
            // Toast 覆盖在所有页面之上，全屏流程页（P-09/P-10）也能看到反馈；
            // 具体高度由 AppToastHost 按当前页面是否有输入栏决定。
            return Stack(
              textDirection: TextDirection.ltr,
              children: <Widget>[?child, const AppToastHost()],
            );
          },
        ),
      ),
    );
  }
}

/// 订阅「点了提醒通知」事件并回到首页：只做导航，不改业务状态。
class _ReminderOpenListener extends ConsumerStatefulWidget {
  const _ReminderOpenListener({required this.onOpenHome, required this.child});

  final VoidCallback onOpenHome;
  final Widget child;

  @override
  ConsumerState<_ReminderOpenListener> createState() =>
      _ReminderOpenListenerState();
}

class _ReminderOpenListenerState extends ConsumerState<_ReminderOpenListener> {
  StreamSubscription<void>? _subscription;

  @override
  void initState() {
    super.initState();
    _subscription = ref
        .read(reminderOpenStreamProvider)
        .listen((_) => widget.onOpenHome());
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
