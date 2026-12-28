import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../design/tokens.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/section_scaffold.dart';
import '../data/book_file_picker.dart';
import '../data/book_import_service.dart';
import '../data/book_repository.dart';
import '../data/library_providers.dart';
import '../domain/library_book.dart';
import '../domain/reading_status.dart';
import 'widgets/continue_reading_card.dart';
import 'widgets/library_book_card.dart';
import 'widgets/library_toolbar.dart';

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen>
    with WidgetsBindingObserver {
  late final TextEditingController _searchController;
  bool _importRunning = false;
  bool _heroCollapsed = false;
  double _shelfOffset = 0;
  int? _shelfPointer;
  double? _shelfPointerY;
  double _shelfGestureDy = 0;
  bool _lastShelfGestureUpward = false;
  Timer? _importReportTimer;
  StreamSubscription<List<PickedBookFile>>? _incomingSubscription;
  final List<List<PickedBookFile>> _incomingQueue = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _searchController = TextEditingController(
      text: ref.read(libraryQueryProvider).search,
    );
    final incoming = ref.read(incomingBookServiceProvider);
    _incomingSubscription = incoming.files.listen(_queueIncoming);
    unawaited(incoming.refresh());
    unawaited(_syncAutomaticStatuses());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _importReportTimer?.cancel();
    unawaited(_incomingSubscription?.cancel());
    _searchController.dispose();
    super.dispose();
  }

  void _queueIncoming(List<PickedBookFile> files) {
    if (files.isEmpty) return;
    _incomingQueue.add(files);
    unawaited(_processIncomingQueue());
  }

  Future<void> _processIncomingQueue() async {
    if (_importRunning || _incomingQueue.isEmpty || !mounted) return;
    final files = _incomingQueue.removeAt(0);
    await _runImport((service) => service.importFiles(files));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_syncAutomaticStatuses());
    }
  }

  Future<void> _syncAutomaticStatuses() async {
    try {
      await ref.read(bookRepositoryProvider).syncAutomaticStatuses();
    } catch (_) {
      // Status maintenance must never block the library shelf.
    }
  }

  Future<void> _startImport() async {
    if (_importRunning) return;
    await _runImport((service) => service.pickAndImport());
  }

  Future<void> _runImport(
    Future<ImportReport> Function(BookImportService service) action,
  ) async {
    if (_importRunning) return;
    _importRunning = true;
    final reports = ref.read(importReportProvider.notifier);
    reports.clear();
    try {
      final service = await ref.read(bookImportServiceProvider.future);
      final report = await action(service);
      if (report.isEmpty) return;
      reports.setReport(report);
    } catch (_) {
      reports.setReport(
        const ImportReport(
          failures: [
            ImportFailure('Import', 'The import could not be completed.'),
          ],
        ),
      );
    } finally {
      _importRunning = false;
      if (_incomingQueue.isNotEmpty && mounted) {
        unawaited(_processIncomingQueue());
      }
    }
  }

  void _clearSearch() {
    _searchController.clear();
    ref.read(libraryQueryProvider.notifier).setSearch('');
  }

  void _resetQuery() {
    _searchController.clear();
    ref.read(libraryQueryProvider.notifier).reset();
  }

  void _retry() {
    ref.invalidate(libraryBooksProvider);
    ref.invalidate(statusCountsProvider);
  }

  void _setHeroCollapsed(bool collapsed) {
    if (!mounted || collapsed == _heroCollapsed) return;
    setState(() => _heroCollapsed = collapsed);
  }

  void _handleScroll(ScrollNotification notification) {
    _shelfOffset = notification.metrics.pixels;
    bool? next;
    if (notification is ScrollUpdateNotification) {
      final delta = notification.scrollDelta ?? 0;
      if (delta > 1 && notification.metrics.pixels > 4) {
        next = true;
      } else if (delta < -1 && notification.metrics.pixels <= 4) {
        next = false;
      }
    } else if (notification is ScrollEndNotification &&
        notification.metrics.pixels <= 0 &&
        !_lastShelfGestureUpward) {
      next = false;
    }
    if (next != null) _setHeroCollapsed(next);
  }

  void _handleShelfPointerDown(PointerDownEvent event) {
    if (_shelfPointer != null) return;
    _shelfPointer = event.pointer;
    _shelfPointerY = event.position.dy;
    _shelfGestureDy = 0;
  }

  void _handleShelfPointerMove(PointerMoveEvent event) {
    if (event.pointer != _shelfPointer || _shelfPointerY == null) return;
    final delta = event.position.dy - _shelfPointerY!;
    _shelfPointerY = event.position.dy;
    _shelfGestureDy += delta;
    if (_shelfGestureDy < -10) {
      _setHeroCollapsed(true);
    } else if (_shelfGestureDy > 10 && _heroCollapsed && _shelfOffset <= 1) {
      _setHeroCollapsed(false);
    }
  }

  void _handleShelfPointerUp(PointerUpEvent event) {
    if (event.pointer != _shelfPointer) return;
    if (_shelfGestureDy.abs() > 10) {
      _lastShelfGestureUpward = _shelfGestureDy < 0;
    }
    if (_shelfGestureDy > 10 && _heroCollapsed && _shelfOffset <= 1) {
      _setHeroCollapsed(false);
    }
    _resetShelfPointer();
  }

  void _handleShelfPointerCancel(PointerCancelEvent event) {
    if (event.pointer == _shelfPointer) _resetShelfPointer();
  }

  void _resetShelfPointer() {
    _shelfPointer = null;
    _shelfPointerY = null;
    _shelfGestureDy = 0;
  }

  @override
  Widget build(BuildContext context) {
    final query = ref.watch(libraryQueryProvider);
    final books = ref.watch(libraryBooksProvider);
    final counts = ref.watch(statusCountsProvider);
    final serviceReady = ref.watch(bookImportServiceProvider).asData != null;
    final progress =
        ref.watch(importProgressProvider).asData?.value ??
        const ImportProgress.idle();
    final report = ref.watch(importReportProvider);
    final lastOpened = ref.watch(lastOpenedBookProvider).asData?.value;
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final heroBook = !keyboardOpen && query.search.trim().isEmpty
        ? lastOpened
        : null;
    final compactLayout =
        MediaQuery.sizeOf(context).width < AppBreakpoints.medium;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final showHero = heroBook != null && screenHeight >= 300;
    final collapsed = _heroCollapsed || screenHeight < 540;

    ref.listen<ImportReport?>(importReportProvider, (previous, next) {
      _importReportTimer?.cancel();
      if (next == null) return;
      _importReportTimer = Timer(const Duration(seconds: 4), () {
        if (!mounted) return;
        ref.read(importReportProvider.notifier).clear();
      });
    });

    final shelf = Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _handleShelfPointerDown,
      onPointerMove: _handleShelfPointerMove,
      onPointerUp: _handleShelfPointerUp,
      onPointerCancel: _handleShelfPointerCancel,
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          _handleScroll(notification);
          return false;
        },
        child: _Shelf(
          books: books,
          counts: counts,
          onImport: _startImport,
          onReset: _resetQuery,
          onRetry: _retry,
          onOpen: (book) => context.push('/library/${book.id}'),
        ),
      ),
    );

    return SectionScaffold(
      title: 'Library',
      scrollable: false,
      aside: _LibraryHeaderAside(counts: counts.asData?.value),
      actions: [
        _ImportButton(
          busy: progress.isBusy,
          enabled: serviceReady,
          onPressed: _startImport,
        ),
      ],
      child: Stack(
        children: [
          Column(
            children: [
              LibraryToolbar(
                searchController: _searchController,
                query: query,
                collapsed: collapsed,
                heroBook: compactLayout && showHero ? heroBook : null,
                onSearchExpand: () => _setHeroCollapsed(false),
                onSearchChanged: (value) {
                  ref.read(libraryQueryProvider.notifier).setSearch(value);
                  if (value.trim().isNotEmpty && _heroCollapsed) {
                    setState(() => _heroCollapsed = false);
                  }
                },
                onClearSearch: _clearSearch,
                onSortChanged: (sort) {
                  ref.read(libraryQueryProvider.notifier).setSort(sort);
                },
                onFilterChanged: (filter) {
                  ref.read(libraryQueryProvider.notifier).setFilter(filter);
                },
              ),
              if (progress.isBusy) _ImportProgressPanel(progress: progress),
              Expanded(
                child: compactLayout
                    ? shelf
                    : LayoutBuilder(
                        builder: (context, constraints) {
                          return Column(
                            children: [
                              if (showHero)
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    AppSpacing.space16,
                                    AppSpacing.space16,
                                    AppSpacing.space16,
                                    0,
                                  ),
                                  child: AnimatedSize(
                                    duration:
                                        MediaQuery.disableAnimationsOf(context)
                                        ? Duration.zero
                                        : AppMotion.normal,
                                    curve: AppMotion.curve,
                                    alignment: Alignment.topCenter,
                                    child: collapsed
                                        ? CompactContinueReadingCard(
                                            book: heroBook,
                                            keyPrefix: 'library',
                                          )
                                        : ContinueReadingCard(
                                            book: heroBook,
                                            keyPrefix: 'library',
                                            buttonLabel: 'Resume',
                                            cardKey: const ValueKey(
                                              'library-continue-card',
                                            ),
                                            buttonKey: const ValueKey(
                                              'library-resume-book',
                                            ),
                                          ),
                                  ),
                                ),
                              Expanded(child: shelf),
                            ],
                          );
                        },
                      ),
              ),
            ],
          ),
          if (report != null)
            Positioned(
              left: AppSpacing.space16,
              right: AppSpacing.space16,
              bottom: AppSpacing.space16,
              child: _ImportResultToast(report: report),
            ),
        ],
      ),
    );
  }
}

class _LibraryHeaderAside extends StatelessWidget {
  const _LibraryHeaderAside({required this.counts});

  final Map<ReadingStatus, int>? counts;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final foreground = theme.colorScheme.onSurface;
    final reading = counts?[ReadingStatus.reading] ?? 0;
    final finished = counts?[ReadingStatus.finished] ?? 0;
    if (reading == 0 && finished == 0) return const SizedBox.shrink();

    Widget metric(String label, int value) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label.toUpperCase(),
            style: AppTypography.meta.copyWith(color: muted),
          ),
          const SizedBox(height: 2),
          Text(
            value.toString().padLeft(2, '0'),
            style: AppTypography.small.copyWith(color: foreground),
          ),
        ],
      );
    }

    return Row(
      key: const ValueKey('library-header-aside'),
      mainAxisSize: MainAxisSize.min,
      children: [
        metric('In progress', reading),
        const SizedBox(width: AppSpacing.space24),
        metric('Finished', finished),
      ],
    );
  }
}

class _ImportButton extends StatelessWidget {
  const _ImportButton({
    required this.busy,
    required this.enabled,
    required this.onPressed,
  });

  final bool busy;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FilledButton.icon(
      key: const ValueKey('library-import'),
      onPressed: enabled && !busy ? onPressed : null,
      icon: busy
          ? const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 1.5),
            )
          : const Icon(Icons.add, size: 16),
      label: Text(busy ? 'Importing' : 'Import'),
      style: FilledButton.styleFrom(
        foregroundColor: AppColors.ink,
        backgroundColor: AppColors.paper,
        disabledForegroundColor: theme.colorScheme.onSurfaceVariant,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppRadii.none)),
        ),
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.space16),
        textStyle: AppTypography.small,
      ),
    );
  }
}

class _ImportProgressPanel extends StatelessWidget {
  const _ImportProgressPanel({required this.progress});

  final ImportProgress progress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.space16,
        AppSpacing.space12,
        AppSpacing.space16,
        0,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border.all(
            color: theme.colorScheme.outline,
            width: AppBorders.width,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.space12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'IMPORT / ${_stageLabel(progress.stage)}',
                style: AppTypography.meta.copyWith(color: muted),
              ),
              const SizedBox(height: AppSpacing.space4),
              Text(
                progress.currentFile ?? 'Waiting for the file picker.',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.body.copyWith(color: foreground),
              ),
              const SizedBox(height: AppSpacing.space4),
              Text(
                progress.remaining == 1
                    ? '1 file remaining'
                    : '${progress.remaining} files remaining',
                style: AppTypography.small.copyWith(color: muted),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _stageLabel(ImportStage stage) {
    return switch (stage) {
      ImportStage.picking => 'PICKING FILES',
      ImportStage.copying => 'COPYING',
      ImportStage.saving => 'SAVING',
      ImportStage.idle => 'IDLE',
    };
  }
}

class _ImportResultToast extends StatelessWidget {
  const _ImportResultToast({required this.report});

  final ImportReport report;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;

    return DecoratedBox(
      key: const ValueKey('import-result-toast'),
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        border: Border.all(
          color: theme.colorScheme.outline,
          width: AppBorders.width,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x66000000),
            blurRadius: 18,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.space12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'IMPORT / RESULT',
              style: AppTypography.meta.copyWith(color: muted),
            ),
            _ReportDetails(report: report),
          ],
        ),
      ),
    );
  }
}

class _ReportDetails extends StatelessWidget {
  const _ReportDetails({required this.report});

  final ImportReport report;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final failures = report.failures;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 140),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: AppSpacing.space4),
            Text(
              '${report.imported.length} imported  /  '
              '${report.duplicates.length} duplicate  /  '
              '${report.failures.length} failed',
              style: AppTypography.body.copyWith(
                color: theme.colorScheme.onSurface,
              ),
            ),
            if (report.duplicates.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.space8),
              Text(
                'Already in the library: '
                '${report.duplicates.map((book) => book.title).join(', ')}',
                style: AppTypography.small.copyWith(color: muted),
              ),
            ],
            if (failures.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.space8),
              for (final failure in failures)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.space4),
                  child: Text(
                    '${failure.displayName}: ${failure.message}',
                    style: AppTypography.small.copyWith(color: muted),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Shelf extends StatelessWidget {
  const _Shelf({
    required this.books,
    required this.counts,
    required this.onImport,
    required this.onReset,
    required this.onRetry,
    required this.onOpen,
  });

  final AsyncValue<List<LibraryBook>> books;
  final AsyncValue<Map<ReadingStatus, int>> counts;
  final VoidCallback onImport;
  final VoidCallback onReset;
  final VoidCallback onRetry;
  final ValueChanged<LibraryBook> onOpen;

  @override
  Widget build(BuildContext context) {
    return books.when(
      skipLoadingOnReload: true,
      data: (items) {
        if (items.isEmpty) {
          final total = counts.asData?.value.values.fold<int>(
            0,
            (sum, count) => sum + count,
          );
          if (counts.isLoading && total == null) {
            return const _LoadingShelf();
          }
          if ((total ?? 0) == 0) {
            return _EmptyShelf(onImport: onImport);
          }
          return _NoResultsShelf(onReset: onReset);
        }

        return LayoutBuilder(
          builder: (context, constraints) {
            final columns = _columnsFor(MediaQuery.sizeOf(context).width);
            if (columns == 1) {
              return ListView.separated(
                padding: const EdgeInsets.symmetric(
                  vertical: AppSpacing.space8,
                ),
                itemCount: items.length,
                separatorBuilder: (context, index) => Divider(
                  height: AppBorders.width,
                  color: Theme.of(context).colorScheme.outline,
                ),
                itemBuilder: (context, index) {
                  return LibraryBookRow(
                    book: items[index],
                    onTap: () => onOpen(items[index]),
                  );
                },
              );
            }

            const spacing = AppSpacing.space16;
            final available = constraints.maxWidth - AppSpacing.space32;
            final cellWidth = (available - spacing * (columns - 1)) / columns;
            return GridView.builder(
              padding: const EdgeInsets.all(AppSpacing.space16),
              itemCount: items.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                mainAxisSpacing: spacing,
                crossAxisSpacing: spacing,
                mainAxisExtent: cellWidth * 1.5 + 124,
              ),
              itemBuilder: (context, index) {
                return LibraryBookGridCard(
                  book: items[index],
                  onTap: () => onOpen(items[index]),
                );
              },
            );
          },
        );
      },
      loading: () => const _LoadingShelf(),
      error: (error, stackTrace) => _ErrorShelf(onRetry: onRetry),
    );
  }

  int _columnsFor(double width) {
    if (width >= AppBreakpoints.wide) return 6;
    if (width >= AppBreakpoints.medium) return 4;
    return 1;
  }
}

class _EmptyShelf extends StatelessWidget {
  const _EmptyShelf({required this.onImport});

  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const EmptyState(
            eyebrow: 'SHELF / EMPTY',
            title: 'No books yet.',
            message: 'Import a PDF or EPUB to begin.',
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.space24,
              0,
              AppSpacing.space24,
              AppSpacing.space24,
            ),
            child: OutlinedButton.icon(
              onPressed: onImport,
              icon: const Icon(Icons.add, size: 16),
              label: const Text('Import a book'),
              style: OutlinedButton.styleFrom(
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.all(
                    Radius.circular(AppRadii.none),
                  ),
                ),
                minimumSize: const Size(48, 44),
                textStyle: AppTypography.small,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NoResultsShelf extends StatelessWidget {
  const _NoResultsShelf({required this.onReset});

  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const EmptyState(
            eyebrow: 'SHELF / NO MATCHES',
            title: 'Nothing matches.',
            message: 'No matches. Try another search or clear filters.',
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.space24,
              0,
              AppSpacing.space24,
              AppSpacing.space24,
            ),
            child: TextButton(
              onPressed: onReset,
              child: const Text('Reset search and filters'),
            ),
          ),
        ],
      ),
    );
  }
}

class _LoadingShelf extends StatelessWidget {
  const _LoadingShelf();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(strokeWidth: 1.5),
      ),
    );
  }
}

class _ErrorShelf extends StatelessWidget {
  const _ErrorShelf({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.space24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'The library could not be read.',
              style: AppTypography.h2.copyWith(
                color: theme.colorScheme.onSurface,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.space8),
            Text(
              'The local database did not answer. Try again.',
              style: AppTypography.small.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.space16),
            OutlinedButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}
