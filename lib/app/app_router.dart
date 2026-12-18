import 'package:go_router/go_router.dart';

import '../features/home/presentation/home_page.dart';
import '../features/plan/presentation/plan_page.dart';
import '../features/profile/presentation/profile_page.dart';
import '../features/qa/presentation/qa_page.dart';
import '../features/wrong_book/presentation/wrong_book_page.dart';
import 'app_shell.dart';

/// 底部 5 Tab 的路由骨架（SPEC 4.1）。
GoRouter createAppRouter() {
  return GoRouter(
    initialLocation: '/home',
    routes: <RouteBase>[
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return AppShell(navigationShell: navigationShell);
        },
        branches: <StatefulShellBranch>[
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/home',
                pageBuilder: (context, state) =>
                    const NoTransitionPage<void>(child: HomePage()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/qa',
                pageBuilder: (context, state) =>
                    const NoTransitionPage<void>(child: QaPage()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/wrong-book',
                pageBuilder: (context, state) =>
                    const NoTransitionPage<void>(child: WrongBookPage()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/plan',
                pageBuilder: (context, state) =>
                    const NoTransitionPage<void>(child: PlanPage()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/profile',
                pageBuilder: (context, state) =>
                    const NoTransitionPage<void>(child: ProfilePage()),
              ),
            ],
          ),
        ],
      ),
    ],
  );
}
