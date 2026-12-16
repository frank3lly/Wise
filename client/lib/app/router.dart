import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/library/presentation/book_details_screen.dart';
import '../features/library/presentation/library_screen.dart';
import '../features/reading/presentation/reader_screen.dart';
import '../features/reading/presentation/reading_screen.dart';
import '../features/reading/spike/epub_spike_config.dart';
import '../features/reading/spike/epub_spike_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
import '../features/stats/presentation/stats_screen.dart';
import 'shell.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: '/library',
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return AppShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/library',
                builder: (context, state) => const LibraryScreen(),
                routes: [
                  GoRoute(
                    path: ':bookId',
                    builder: (context, state) => BookDetailsScreen(
                      bookId: state.pathParameters['bookId']!,
                    ),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/reading',
                builder: (context, state) => const ReadingScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/stats',
                builder: (context, state) => const StatsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/settings',
                builder: (context, state) => const SettingsScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/reader/:bookId',
        builder: (context, state) =>
            ReaderScreen(bookId: state.pathParameters['bookId']!),
      ),
      if (kEpubSpikeEnabled)
        GoRoute(
          path: '/debug/epub-spike/:bookId',
          builder: (context, state) =>
              EpubSpikeScreen(bookId: state.pathParameters['bookId']!),
        ),
    ],
  );

  ref.onDispose(router.dispose);
  return router;
});
