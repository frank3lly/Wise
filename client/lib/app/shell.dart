import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../design/brand_marks.dart';
import '../design/sisyphus_motifs.dart';
import '../design/tokens.dart';
import '../features/library/data/library_providers.dart';
import '../features/reading/data/reader_repository.dart';
import '../features/stats/data/statistics_repository.dart';
import '../features/stats/domain/statistics.dart';

class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  static const _labels = ['Library', 'Reading', 'Statistics', 'Settings'];
  static const _icons = [
    Icons.library_books_outlined,
    Icons.chrome_reader_mode_outlined,
    Icons.insights_outlined,
    Icons.settings_outlined,
  ];
  static const _activeIcons = [
    Icons.library_books,
    Icons.chrome_reader_mode,
    Icons.insights,
    Icons.settings,
  ];

  void _selectDestination(
    BuildContext context,
    int index,
    String? lastOpenedBookId,
  ) {
    if (index == 1 && lastOpenedBookId != null) {
      GoRouter.of(context).push('/reader/$lastOpenedBookId?origin=reading');
      return;
    }
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bookCount = ref.watch(activeBookCountProvider) ?? 0;
    final lastOpened = ref.watch(lastOpenedBookProvider).asData?.value;
    double? readingPercent;
    if (lastOpened != null) {
      readingPercent = ref
          .watch(readerProgressProvider(lastOpened.id))
          .asData
          ?.value
          ?.percent;
    }
    final stats = ref
        .watch(statisticsProvider(StatisticsRange.thirty))
        .asData
        ?.value;
    final counts = <String?>[
      bookCount > 0 ? bookCount.toString().padLeft(2, '0') : null,
      readingPercent != null && readingPercent > 0
          ? '${(readingPercent * 100).round()}%'
          : null,
      stats != null && stats.totalSeconds > 0
          ? _compactStatsCount(stats.totalSeconds)
          : null,
      null,
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= AppBreakpoints.medium;
        return isWide
            ? _buildWide(context, counts, lastOpened?.id)
            : _buildCompact(context, counts, lastOpened?.id);
      },
    );
  }

  String _compactStatsCount(int seconds) {
    if (seconds >= 3600) return '${seconds ~/ 3600}h';
    return '${(seconds / 60).round()}m';
  }

  Widget _buildWide(
    BuildContext context,
    List<String?> counts,
    String? lastOpenedBookId,
  ) {
    final theme = Theme.of(context);
    final outline = theme.colorScheme.outline;
    final current = navigationShell.currentIndex;

    return Scaffold(
      body: Row(
        children: [
          Container(
            key: const ValueKey('app-shell-rail'),
            width: 236,
            decoration: BoxDecoration(
              color: theme.scaffoldBackgroundColor,
              border: Border(
                right: BorderSide(color: outline, width: AppBorders.width),
              ),
            ),
            child: SafeArea(
              right: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.space16,
                  AppSpacing.space24,
                  AppSpacing.space16,
                  AppSpacing.space16,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.space4,
                      ),
                      child: Row(
                        children: [
                          const WiseMark(size: 40),
                          const SizedBox(width: AppSpacing.space12),
                          Expanded(
                            child: WiseWordmark(
                              tagline: BoulderTagline(
                                uppercase: true,
                                style: AppTypography.micro.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                  letterSpacing: 1.4,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.space24),
                    Divider(
                      height: AppBorders.width,
                      thickness: AppBorders.width,
                      color: outline,
                    ),
                    for (var index = 0; index < _labels.length; index++)
                      _SidebarNavItem(
                        index: index,
                        label: _labels[index],
                        icon: _icons[index],
                        count: counts[index],
                        selected: current == index,
                        onTap: () => _selectDestination(
                          context,
                          index,
                          lastOpenedBookId,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: Column(
              children: [
                SafeArea(
                  bottom: false,
                  child: _TopBar(section: _labels[current]),
                ),
                Expanded(child: navigationShell),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompact(
    BuildContext context,
    List<String?> counts,
    String? lastOpenedBookId,
  ) {
    final theme = Theme.of(context);
    final outline = theme.colorScheme.outline;
    final current = navigationShell.currentIndex;

    return Scaffold(
      body: Column(
        children: [
          SafeArea(bottom: false, child: _TopBar(section: _labels[current])),
          Expanded(child: navigationShell),
        ],
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: outline, width: AppBorders.width),
          ),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final tabWidth = constraints.maxWidth / _labels.length;
            return Stack(
              children: [
                BottomNavigationBar(
                  currentIndex: current,
                  onTap: (index) =>
                      _selectDestination(context, index, lastOpenedBookId),
                  backgroundColor: theme.scaffoldBackgroundColor,
                  elevation: 0,
                  type: BottomNavigationBarType.fixed,
                  selectedItemColor: theme.colorScheme.onSurface,
                  unselectedItemColor: theme.colorScheme.onSurfaceVariant,
                  selectedFontSize: 10,
                  unselectedFontSize: 10,
                  items: [
                    for (var index = 0; index < _labels.length; index++)
                      BottomNavigationBarItem(
                        icon: Icon(_icons[index], size: 20),
                        activeIcon: Icon(_activeIcons[index], size: 20),
                        label: _labels[index],
                      ),
                  ],
                ),
                Positioned(
                  left: current * tabWidth,
                  top: 0,
                  width: tabWidth,
                  height: 2,
                  child: ColoredBox(color: theme.colorScheme.onSurface),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.section});

  final String section;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final foreground = theme.colorScheme.onSurface;
    return Container(
      key: const ValueKey('app-top-bar'),
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.space16),
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        border: Border(
          bottom: BorderSide(
            color: theme.colorScheme.outline,
            width: AppBorders.width,
          ),
        ),
      ),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: 'WISE / ',
              style: AppTypography.meta.copyWith(
                color: muted,
                letterSpacing: 2,
              ),
            ),
            TextSpan(
              text: section.toUpperCase(),
              style: AppTypography.meta.copyWith(
                color: foreground,
                letterSpacing: 2,
              ),
            ),
          ],
        ),
        key: const ValueKey('shell-breadcrumb'),
      ),
    );
  }
}

class _SidebarNavItem extends StatelessWidget {
  const _SidebarNavItem({
    required this.index,
    required this.label,
    required this.icon,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final int index;
  final String label;
  final IconData icon;
  final String? count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final outline = theme.colorScheme.outline;
    final contentColor = selected
        ? theme.scaffoldBackgroundColor
        : theme.colorScheme.onSurfaceVariant;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Semantics(
        button: true,
        selected: selected,
        label: count == null ? label : '$label $count',
        child: Material(
          color: selected ? foreground : Colors.transparent,
          child: InkWell(
            key: ValueKey('shell-nav-${label.toLowerCase()}'),
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.space12,
                vertical: AppSpacing.space8,
              ),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: selected ? foreground : outline,
                    width: AppBorders.width,
                  ),
                ),
              ),
              child: Row(
                children: [
                  Icon(icon, size: 18, color: contentColor),
                  const SizedBox(width: AppSpacing.space12),
                  Expanded(
                    child: Text(
                      label,
                      style: AppTypography.small.copyWith(
                        color: contentColor,
                        letterSpacing: 1.0,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                  ),
                  if (count != null)
                    Text(
                      count!,
                      style: AppTypography.meta.copyWith(color: contentColor),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
