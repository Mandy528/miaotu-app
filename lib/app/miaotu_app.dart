import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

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
  late final GoRouter _router = createAppRouter();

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
      ),
    );
  }
}
