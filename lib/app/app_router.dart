import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../features/home/presentation/home_page.dart';
import '../features/notes/presentation/note_detail_page.dart';
import '../features/notes/presentation/notes_page.dart';
import '../features/plan/presentation/checkin_records_page.dart';
import '../features/plan/presentation/plan_detail_page.dart';
import '../features/plan/presentation/plan_generating_page.dart';
import '../features/plan/presentation/plan_input_page.dart';
import '../features/plan/presentation/plan_page.dart';
import '../features/plan/presentation/plan_preview_page.dart';
import '../features/profile/presentation/ai_config_page.dart';
import '../features/profile/presentation/profile_page.dart';
import '../features/qa/presentation/qa_page.dart';
import '../features/wrong_book/presentation/question_detail_page.dart';
import '../features/wrong_book/presentation/question_list_page.dart';
import '../features/wrong_book/presentation/review_page.dart';
import '../features/wrong_book/presentation/wrong_book_page.dart';
import 'app_page.dart';
import 'app_shell.dart';

/// 底部 5 Tab 的路由骨架（SPEC M2 2.2）。
/// 生成中、预览、详情、记录为全屏流程页，不显示底部 Tab。
GoRouter createAppRouter({GlobalKey<NavigatorState>? rootNavigatorKey}) {
  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/home',
    routes: <RouteBase>[
      StatefulShellRoute.indexedStack(
        builder:
            (
              BuildContext context,
              GoRouterState state,
              StatefulNavigationShell navigationShell,
            ) {
              return AppShell(navigationShell: navigationShell);
            },
        branches: <StatefulShellBranch>[
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/home',
                pageBuilder: (BuildContext context, GoRouterState state) =>
                    const NoTransitionPage<void>(child: HomePage()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/qa',
                pageBuilder: (BuildContext context, GoRouterState state) =>
                    const NoTransitionPage<void>(child: QaPage()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/wrong-book',
                pageBuilder: (BuildContext context, GoRouterState state) =>
                    const NoTransitionPage<void>(child: WrongBookPage()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/plan',
                pageBuilder: (BuildContext context, GoRouterState state) =>
                    const NoTransitionPage<void>(child: PlanPage()),
                routes: <RouteBase>[
                  GoRoute(
                    path: 'new',
                    pageBuilder: (BuildContext context, GoRouterState state) =>
                        appPage(
                          PlanInputPage(
                            // 方向咨询转计划只预填文本，不预填截止日期（SPEC M9 2.3）。
                            initialExamContent:
                                state.uri.queryParameters['exam'] ?? '',
                            initialNote: state.uri.queryParameters['note'] ?? '',
                          ),
                        ),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/profile',
                pageBuilder: (BuildContext context, GoRouterState state) =>
                    const NoTransitionPage<void>(child: ProfilePage()),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/profile/ai-config',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (BuildContext context, GoRouterState state) =>
            appPage(const AiConfigPage()),
      ),
      GoRoute(
        path: '/plan/generating',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (BuildContext context, GoRouterState state) =>
            appPage(const PlanGeneratingPage()),
      ),
      GoRoute(
        path: '/plan/preview',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (BuildContext context, GoRouterState state) =>
            appPage(const PlanPreviewPage()),
      ),
      GoRoute(
        path: '/plan/detail',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (BuildContext context, GoRouterState state) =>
            appPage(const PlanDetailPage()),
      ),
      GoRoute(
        path: '/plan/records',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (BuildContext context, GoRouterState state) =>
            appPage(const CheckinRecordsPage()),
      ),
      // P-14 / P-15 笔记：从「我的」进入的二级页面，不显示底部 Tab（SPEC M8 2.1）。
      GoRoute(
        path: '/notes',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (BuildContext context, GoRouterState state) =>
            appPage(const NotesPage()),
      ),
      GoRoute(
        path: '/notes/detail',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (BuildContext context, GoRouterState state) =>
            appPage(const NoteDetailPage()),
      ),
      GoRoute(
        path: '/wrong-book/questions/:categoryId',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (BuildContext context, GoRouterState state) => appPage(
          QuestionListPage(
            categoryId:
                int.tryParse(state.pathParameters['categoryId'] ?? '') ?? 0,
          ),
        ),
      ),
      GoRoute(
        path: '/wrong-book/question/:id',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (BuildContext context, GoRouterState state) => appPage(
          QuestionDetailPage(
            questionId: int.tryParse(state.pathParameters['id'] ?? '') ?? 0,
          ),
        ),
      ),
      GoRoute(
        path: '/wrong-book/review/:categoryId',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (BuildContext context, GoRouterState state) => appPage(
          ReviewPage(
            categoryId:
                int.tryParse(state.pathParameters['categoryId'] ?? '') ?? 0,
          ),
        ),
      ),
    ],
  );
}

