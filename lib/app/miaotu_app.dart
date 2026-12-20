import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/ui/app_toast.dart';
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
    );
  }
}
