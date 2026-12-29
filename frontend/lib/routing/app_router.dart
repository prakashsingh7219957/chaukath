import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../core/config/app_config.dart';
import '../features/account/presentation/account_screen.dart';
import '../features/auth/presentation/auth_screen.dart';
import '../features/billing/presentation/subscription_screen.dart';
import '../features/chat/presentation/home_chat_screen.dart';
import '../features/designs/presentation/design_detail_screen.dart';
import '../features/designs/presentation/wall_paint_preview_screen.dart';
import '../features/explore/presentation/explore_screen.dart';
import '../features/explore/presentation/product_detail_screen.dart';
import '../features/onboarding/presentation/onboarding_screen.dart';
import '../features/professionals/presentation/professionals_screen.dart';
import '../features/projects/presentation/project_detail_screen.dart';
import '../features/projects/presentation/projects_screen.dart';
import '../features/providers/presentation/provider_onboarding_screen.dart';
import '../features/scanner/presentation/room_scan_screen.dart';
import '../shared/widgets/main_shell_scaffold.dart';

final GlobalKey<NavigatorState> _rootNavigatorKey =
    GlobalKey<NavigatorState>(debugLabel: 'root');

final GoRouter appRouter = GoRouter(
  navigatorKey: _rootNavigatorKey,
  initialLocation: AppConfig.useMockData ? '/home' : '/auth',
  routes: [
    GoRoute(
      path: '/onboarding',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => const OnboardingScreen(),
    ),
    GoRoute(
      path: '/auth',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => const AuthScreen(),
    ),
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) {
        return MainShellScaffold(navigationShell: navigationShell);
      },
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/home',
              builder: (context, state) => const HomeChatScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/explore',
              builder: (context, state) => const ExploreScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/projects',
              builder: (context, state) => const ProjectsScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/account',
              builder: (context, state) => const AccountScreen(),
            ),
          ],
        ),
      ],
    ),
    GoRoute(
      path: '/designs/:id',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => DesignDetailScreen(
        designId: state.pathParameters['id']!,
      ),
    ),
    GoRoute(
      path: '/products/:id',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => ProductDetailScreen(
        productId: state.pathParameters['id']!,
      ),
    ),
    GoRoute(
      path: '/professionals',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => const ProfessionalsScreen(),
    ),
    GoRoute(
      path: '/provider-onboarding',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => const ProviderOnboardingScreen(),
    ),
    GoRoute(
      path: '/subscription',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => SubscriptionScreen(
        initialModelKey: state.uri.queryParameters['model'],
      ),
    ),
    GoRoute(
      path: '/room-scan',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => const RoomScanScreen(),
    ),
    GoRoute(
      path: '/paint-preview',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => WallPaintPreviewScreen(
        initialHex: state.uri.queryParameters['hex'],
      ),
    ),
    GoRoute(
      path: '/projects/:id',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => ProjectDetailScreen(
        projectId: state.pathParameters['id']!,
      ),
    ),
  ],
);
