import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/tokens.dart';
import '../../library/domain/book_format.dart';
import '../../library/data/book_repository.dart';
import '../../library/data/library_providers.dart';
import '../../library/domain/book_details.dart';
import '../application/highlight_draft_builder.dart';
import '../application/reader_progress_controller.dart';
import '../application/reading_session_tracker.dart';
import '../data/epub_document_controller.dart';
import '../data/epub_engine_bridge.dart';
import '../data/pdf_reader_document_controller.dart';
import '../data/reader_preferences_repository.dart';
import '../data/reader_repository.dart';
import '../domain/highlight.dart';
import '../domain/reader_document_controller.dart';
import '../domain/reader_position.dart';
import '../domain/reader_preferences.dart';
import '../domain/reader_selection.dart';
import 'reader_location_label.dart';
import 'reader_providers.dart';
import 'widgets/highlight_sheet.dart';
import 'widgets/reader_bookmarks_panel.dart';
import 'widgets/reader_contents_panel.dart';
import 'widgets/reader_highlights_panel.dart';
import 'widgets/reader_panel.dart';
import 'widgets/reader_search_panel.dart';
import 'widgets/reader_style_panel.dart';

const List<ReaderPanelTabInfo> _baseReaderPanelTabs = [
  ReaderPanelTabInfo(id: 'contents', label: 'Contents', icon: Icons.toc),
  ReaderPanelTabInfo(id: 'search', label: 'Search', icon: Icons.search),
  ReaderPanelTabInfo(
    id: 'bookmarks',
    label: 'Bookmarks',
    icon: Icons.bookmark_border,
  ),
  ReaderPanelTabInfo(
    id: 'highlights',
    label: 'Highlights',
    icon: Icons.format_color_fill,
  ),
];

const ReaderPanelTabInfo _stylePanelTab = ReaderPanelTabInfo(
  id: 'style',
  label: 'Style',
  icon: Icons.format_size,
);

List<ReaderPanelTabInfo> _panelTabsFor(bool isEpub) {
  return [..._baseReaderPanelTabs, if (isEpub) _stylePanelTab];
}

/// Full-screen reader route for `/reader/:bookId`.
class ReaderScreen extends ConsumerWidget {
  const ReaderScreen({super.key, required this.bookId});

  final String bookId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final details = ref.watch(bookDetailsProvider(bookId));
    final storage = ref.watch(bookStorageProvider);

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: details.when(
          skipLoadingOnReload: true,
          loading: () => _ReaderLoading(onBack: () => _goBack(context)),
          error: (error, stackTrace) => _ReaderMessage(
            eyebrow: 'READER / ERROR',
            title: 'The book could not be loaded.',
            message: 'The local library could not be read. Try again from the library.',
            onBack: () => _goBack(context),
          ),
          data: (book) {
            if (book == null) {
              return _ReaderMessage(
                eyebrow: 'READER / NOT FOUND',
                title: 'This book is not in the library.',
                message: 'It may have been removed from this device.',
                onBack: () => _goBack(context),
              );
            }
            return storage.when(
              loading: () => _ReaderLoading(onBack: () => _goBack(context)),
              error: (error, stackTrace) => _ReaderMessage(
                eyebrow: 'READER / ERROR',
                title: 'The book could not be loaded.',
                message: 'The local storage could not be read.',
                onBack: () => _goBack(context),
              ),
              data: (bookStorage) {
                final file = bookStorage.resolve(book.filePath);
                if (!file.existsSync()) {
                  return _ReaderMessage(
                    eyebrow: 'READER / FILE MISSING',
                    title: 'The book file is missing.',
                    message: 'It may have been removed from this device.',
                    onBack: () => _goBack(context),
                  );
                }
                return _ReaderView(
                  key: ValueKey('${book.id}:${book.filePath}'),
                  book: book,
                  filePath: file.path,
                );
              },
            );
          },
        ),
      ),
    );
  }

  void _goBack(BuildContext context) {
    final router = GoRouter.of(context);
    if (router.canPop()) {
      router.pop();
    } else {
      router.go('/library');
    }
  }
}

class _ReaderView extends ConsumerStatefulWidget {
  const _ReaderView({super.key, required this.book, required this.filePath});

  final BookDetails book;
  final String filePath;

  @override
  ConsumerState<_ReaderView> createState() => _ReaderViewState();
}

class _ReaderViewState extends ConsumerState<_ReaderView>
    with WidgetsBindingObserver {
  static const MethodChannel _readerKeysChannel = MethodChannel(
    'wise/reader_keys',
  );
  late final ReaderDocumentController _controller;
  late final ReaderProgressController _progress;
  late final ReadingSessionTracker _sessionTracker;
  StreamSubscription<ReaderPosition>? _positionSubscription;
  StreamSubscription<ReaderSelection?>? _selectionSubscription;
  StreamSubscription<Highlight>? _highlightTapSubscription;
  StreamSubscription<String>? _selectionRejectedSubscription;
  List<Highlight>? _lastSyncedHighlights;
  ReaderPosition? _position;
  ReaderSelection? _selection;
  double? _dragPage;
  double? _dragFraction;
  bool _progressLoaded = false;
  int _initialPage = 1;
  bool _panelOpen = false;
  String? _openPanelTabId;
  ReaderPreferences _preferences = ReaderPreferences.defaults;
  final ValueNotifier<ReaderPreferences> _preferencesNotifier = ValueNotifier(
    ReaderPreferences.defaults,
  );
  bool _zenMode = false;
  int? _pageTapPointer;
  Offset? _pageTapStart;
  Duration? _pageTapStartedAt;
  Duration? _lastCenterTapAt;
  Offset? _lastCenterTapPosition;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = ref.read(readerDocumentControllerFactoryProvider)(
      widget.book,
      widget.filePath,
    );
    _progress = ReaderProgressController(
      bookId: widget.book.id,
      repository: ref.read(readerRepositoryProvider),
      document: _controller,
    );
    _sessionTracker = ref.read(readingSessionTrackerFactoryProvider)(
      widget.book.id,
    );
    HardwareKeyboard.instance.addHandler(_onKeyEvent);
    _readerKeysChannel.setMethodCallHandler(_onPlatformKey);
    unawaited(_setPlatformReaderActive(true));
    _position = _controller.position;
    _selection = _controller.selection;
    _positionSubscription = _controller.positionStream.listen(_onPosition);
    _selectionSubscription = _controller.selectionStream.listen(_onSelection);
    final controller = _controller;
    if (controller is Listenable) {
      (controller as Listenable).addListener(_onControllerChanged);
    }
    final epubControls = controller is EpubReaderControls
        ? controller as EpubReaderControls
        : null;
    if (epubControls != null) {
      _highlightTapSubscription = epubControls.highlightTapStream.listen((
        highlight,
      ) {
        if (!mounted) return;
        unawaited(_editHighlight(highlight));
      });
      _selectionRejectedSubscription = epubControls.selectionRejectedStream
          .listen((message) {
            if (!mounted) return;
            _showMessage(message);
          });
    }
    unawaited(_loadProgress());
    unawaited(_markOpened());
    if (widget.book.format == BookFormat.epub) {
      unawaited(_loadPreferences());
    }
  }

  Future<void> _loadProgress() async {
    try {
      await _progress.load();
    } catch (_) {
      // Invalid or unreadable progress starts the reader at page 1.
    }
    if (!mounted) return;
    setState(() {
      _progressLoaded = true;
      _initialPage = _progress.initialPage;
    });
    _progress.start();
    if (!_sessionTracker.isStopped && !_sessionTracker.isDisposed) {
      _sessionTracker.start();
    }
  }

  Future<void> _markOpened() async {
    try {
      await ref.read(bookRepositoryProvider).markOpened(widget.book.id);
      if (mounted) {
        ref.invalidate(bookDetailsProvider(widget.book.id));
      }
    } catch (_) {
      // Recording the open time must never interrupt reading.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _progress.handleAppLifecycleState(state);
    _sessionTracker.handleAppLifecycleState(state);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    HardwareKeyboard.instance.removeHandler(_onKeyEvent);
    _readerKeysChannel.setMethodCallHandler(null);
    unawaited(_setPlatformReaderActive(false));
    _positionSubscription?.cancel();
    _selectionSubscription?.cancel();
    _highlightTapSubscription?.cancel();
    _selectionRejectedSubscription?.cancel();
    final controller = _controller;
    if (controller is Listenable) {
      (controller as Listenable).removeListener(_onControllerChanged);
    }
    unawaited(_progress.dispose());
    unawaited(_sessionTracker.dispose());
    _preferencesNotifier.dispose();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _setPlatformReaderActive(bool active) async {
    try {
      await _readerKeysChannel.invokeMethod<void>('setReaderActive', active);
    } catch (_) {
      // Native volume-key forwarding is Android-only and optional in tests.
    }
  }

  Future<void> _onPlatformKey(MethodCall call) async {
    if (!mounted || call.method != 'onVolumeKey') return;
    _sessionTracker.recordActivity();
    final direction = call.arguments;
    if (direction == 'up') {
      unawaited(_turnPage(next: true));
    } else if (direction == 'down') {
      unawaited(_turnPage(next: false));
    }
  }

  bool _onKeyEvent(KeyEvent event) {
    if (event is KeyDownEvent && mounted) {
      _sessionTracker.recordActivity();
      final routeIsCurrent = ModalRoute.of(context)?.isCurrent ?? true;
      if (routeIsCurrent && !_editingText() && _progressLoaded) {
        final key = event.logicalKey;
        if (key == LogicalKeyboardKey.keyZ) {
          _toggleZen();
        } else if (_zenMode && key == LogicalKeyboardKey.escape) {
          _setZen(false);
        } else if (_isNextPageKey(key)) {
          unawaited(_turnPage(next: true));
        } else if (_isPreviousPageKey(key)) {
          unawaited(_turnPage(next: false));
        }
      }
    }
    return false;
  }

  bool _isNextPageKey(LogicalKeyboardKey key) {
    return key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.pageDown ||
        key == LogicalKeyboardKey.audioVolumeUp;
  }

  bool _isPreviousPageKey(LogicalKeyboardKey key) {
    return key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.pageUp ||
        key == LogicalKeyboardKey.audioVolumeDown;
  }

  Future<void> _turnPage({required bool next}) async {
    if (!mounted || !_progressLoaded) return;
    final controller = _controller;
    if (controller is EpubReaderControls) {
      final controls = controller as EpubReaderControls;
      if (!controls.isReady) return;
      if (next) {
        if (controls.canGoNext) await controls.nextPage();
      } else if (controls.canGoPrevious) {
        await controls.previousPage();
      }
      return;
    }
    if (controller is! PdfReaderControls) return;
    final controls = controller as PdfReaderControls;
    if (!controls.isReady) return;
    final count = controls.pageCount;
    final current = _position?.locator.sortIndex ?? 1;
    final target = next ? current + 1 : current - 1;
    if (count == null || count <= 1 || target < 1 || target > count) return;
    await controls.goToPage(target);
  }

  Widget _withAndroidPageTaps(BuildContext context, Widget child) {
    if (Theme.of(context).platform != TargetPlatform.android) return child;
    return LayoutBuilder(
      builder: (context, constraints) {
        return Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (event) {
            _pageTapPointer = event.pointer;
            _pageTapStart = event.localPosition;
            _pageTapStartedAt = event.timeStamp;
          },
          onPointerUp: (event) {
            if (_pageTapPointer != event.pointer) return;
            final start = _pageTapStart;
            final startedAt = _pageTapStartedAt;
            _clearPageTap();
            if (start == null || startedAt == null) return;
            final delta = event.localPosition - start;
            if (delta.distance > 16) return;
            if (event.timeStamp - startedAt >
                const Duration(milliseconds: 600)) {
              return;
            }
            if (_selection != null && _selection!.isNotEmpty) return;
            if (constraints.maxWidth <= 0 || constraints.maxHeight <= 0) {
              return;
            }
            final pos = event.localPosition;
            final x = pos.dx;
            final width = constraints.maxWidth;
            final inCenterX = x > width * 0.32 && x < width * 0.68;
            final inCenterY =
                pos.dy > constraints.maxHeight * 0.15 &&
                pos.dy < constraints.maxHeight * 0.85;
            if (inCenterX && inCenterY) {
              final lastAt = _lastCenterTapAt;
              final lastPos = _lastCenterTapPosition;
              if (lastAt != null &&
                  lastPos != null &&
                  event.timeStamp - lastAt <=
                      const Duration(milliseconds: 350) &&
                  (pos - lastPos).distance <= 48) {
                _clearCenterTap();
                _toggleZen();
                unawaited(_clearSelectionAfterDoubleTap());
              } else {
                _lastCenterTapAt = event.timeStamp;
                _lastCenterTapPosition = pos;
              }
              return;
            }
            _clearCenterTap();
            if (x >= width * 0.68) {
              unawaited(_turnPage(next: true));
            } else if (x <= width * 0.32) {
              unawaited(_turnPage(next: false));
            }
          },
          onPointerCancel: (event) {
            if (_pageTapPointer == event.pointer) {
              _clearPageTap();
              _clearCenterTap();
            }
          },
          child: child,
        );
      },
    );
  }

  void _clearPageTap() {
    _pageTapPointer = null;
    _pageTapStart = null;
    _pageTapStartedAt = null;
  }

  void _clearCenterTap() {
    _lastCenterTapAt = null;
    _lastCenterTapPosition = null;
  }

  Future<void> _clearSelectionAfterDoubleTap() async {
    unawaited(_controller.clearSelection());
    await Future<void>.delayed(const Duration(milliseconds: 100));
    if (!mounted) return;
    unawaited(_controller.clearSelection());
  }

  bool _editingText() {
    final focusContext = FocusManager.instance.primaryFocus?.context;
    if (focusContext == null) return false;
    return focusContext.widget is EditableText ||
        focusContext.findAncestorWidgetOfExactType<EditableText>() != null ||
        focusContext.findAncestorWidgetOfExactType<TextField>() != null;
  }

  void _toggleZen() {
    _setZen(!_zenMode);
  }

  void _setZen(bool enabled) {
    if (_zenMode == enabled) return;
    _clearCenterTap();
    setState(() {
      _zenMode = enabled;
      if (_zenMode) {
        _panelOpen = false;
        _openPanelTabId = null;
      }
    });
    if (widget.book.format == BookFormat.epub) {
      unawaited(_applyPreferences());
    }
  }

  void _recordActivity() {
    _sessionTracker.recordActivity();
  }

  void _onPosition(ReaderPosition position) {
    if (!mounted) return;
    if (position == _position) return;
    _recordActivity();
    setState(() => _position = position);
  }

  void _onSelection(ReaderSelection? selection) {
    if (!mounted) return;
    _recordActivity();
    setState(() => _selection = selection);
  }

  void _onControllerChanged() {
    if (!mounted) return;
    setState(() {});
  }

  void _syncEpubHighlights(List<Highlight> highlights) {
    final controller = _controller is EpubReaderControls
        ? _controller as EpubReaderControls
        : null;
    if (controller == null) return;
    if (identical(highlights, _lastSyncedHighlights)) return;
    _lastSyncedHighlights = highlights;
    controller.setHighlights(highlights);
  }

  Future<void> _loadPreferences() async {
    try {
      final preferences = await ref
          .read(readerPreferencesRepositoryProvider)
          .getOrDefault();
      if (!mounted) return;
      setState(() => _preferences = preferences);
      _preferencesNotifier.value = preferences;
    } catch (_) {
      if (!mounted) return;
      setState(() => _preferences = ReaderPreferences.defaults);
      _preferencesNotifier.value = ReaderPreferences.defaults;
    }
    if (!mounted) return;
    await _applyPreferences();
  }

  Future<void> _applyPreferences() async {
    final controls = _controller is EpubReaderControls
        ? _controller as EpubReaderControls
        : null;
    if (controls == null) return;
    try {
      await controls.applyStyle(
        EpubReaderStyle.fromPreferences(_preferences, zen: _zenMode),
      );
    } catch (_) {
      // A style failure must never interrupt reading.
    }
  }

  void _changePreferences(ReaderPreferences preferences) {
    if (widget.book.format != BookFormat.epub) return;
    setState(() => _preferences = preferences);
    _preferencesNotifier.value = preferences;
    unawaited(_applyPreferences());
    unawaited(_savePreferences(preferences));
  }

  Future<void> _savePreferences(ReaderPreferences preferences) async {
    try {
      await ref.read(readerPreferencesRepositoryProvider).save(preferences);
    } catch (_) {
      if (!mounted) return;
      _showMessage('Reading preferences could not be saved.');
    }
  }

  Future<void> _goBack() async {
    await _progress.flush();
    await _sessionTracker.stop();
    if (!mounted) return;
    final router = GoRouter.of(context);
    if (router.canPop()) {
      router.pop();
    } else {
      router.go('/library');
    }
  }

  void _togglePanel(String tabId) {
    final wide = MediaQuery.sizeOf(context).width >= AppBreakpoints.medium;
    if (!wide) {
      unawaited(_openCompactPanel(tabId));
      return;
    }
    setState(() {
      if (_panelOpen && _openPanelTabId == tabId) {
        _panelOpen = false;
        _openPanelTabId = null;
      } else {
        _panelOpen = true;
        _openPanelTabId = tabId;
      }
    });
  }

  Future<void> _openCompactPanel(String tabId) async {
    final tabs = _panelTabsFor(widget.book.format == BookFormat.epub);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(AppRadii.none)),
      ),
      builder: (sheetContext) {
        final height = MediaQuery.sizeOf(sheetContext).height * 0.72;
        return SafeArea(
          top: false,
          child: SizedBox(
            height: height,
            child: ValueListenableBuilder<ReaderPreferences>(
              valueListenable: _preferencesNotifier,
              builder: (context, preferences, child) {
                return ReaderPanel(
                  key: const ValueKey('reader-panel-sheet'),
                  showHandle: true,
                  tabs: tabs,
                  initialTabId: tabId,
                  onTabChanged: (id) => _openPanelTabId = id,
                  onClose: () => Navigator.of(sheetContext).pop(),
                  builder: (context, activeTabId) => _buildPanelContent(
                    activeTabId,
                    compact: true,
                    preferences: preferences,
                    onClosePanel: () => Navigator.of(sheetContext).pop(),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }

  Widget _buildPanelContent(
    String tabId, {
    required bool compact,
    VoidCallback? onClosePanel,
    ReaderPreferences? preferences,
  }) {
    return switch (tabId) {
      'contents' => ReaderContentsPanel(controller: _controller),
      'search' => ReaderSearchPanel(controller: _controller),
      'bookmarks' => ReaderBookmarksPanel(
        bookId: widget.book.id,
        controller: _controller,
        compact: compact,
        onClosePanel: onClosePanel,
      ),
      'highlights' => ReaderHighlightsPanel(
        bookId: widget.book.id,
        controller: _controller,
      ),
      'style' => ReaderStylePanel(
        preferences: preferences ?? _preferences,
        onChanged: _changePreferences,
      ),
      _ => const SizedBox.shrink(),
    };
  }

  List<Widget> _panelActions(
    bool wide, {
    required int bookmarkCount,
    required int highlightCount,
    required List<ReaderPanelTabInfo> tabs,
  }) {
    return [
      for (final tab in tabs)
        _ReaderTopBarAction(
          buttonKey: ValueKey('reader-action-${tab.id}'),
          icon: tab.icon,
          label: tab.label,
          showLabel: wide,
          active: wide && _panelOpen && _openPanelTabId == tab.id,
          badgeCount: switch (tab.id) {
            'bookmarks' => bookmarkCount,
            'highlights' => highlightCount,
            _ => null,
          },
          onPressed: () => _togglePanel(tab.id),
        ),
    ];
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _createHighlightFromSelection() async {
    final selection = _selection;
    final controls = _controller is PdfReaderControls
        ? _controller as PdfReaderControls
        : null;
    final baseDrafts = selection == null
        ? const <HighlightDraft>[]
        : highlightDraftsFromSelection(
            selection: selection,
            color: HighlightColor.yellow,
            zoom: controls?.currentZoom,
          );
    if (baseDrafts.isEmpty) {
      _showMessage(
        widget.book.format == BookFormat.epub
            ? 'Select text within one chapter to highlight it.'
            : 'Select text to highlight. Scanned PDFs need OCR, which is not '
                  'available.',
      );
      return;
    }
    final preview = baseDrafts.map((draft) => draft.text ?? '').join(' ');
    final repository = ref.read(readerRepositoryProvider);
    await showHighlightSheet(
      context,
      previewText: preview,
      initialColor: HighlightColor.yellow,
      onSave: (color, note) async {
        final drafts = highlightDraftsFromSelection(
          selection: selection!,
          color: color,
          note: note,
          zoom: controls?.currentZoom,
        );
        await repository.addHighlights(bookId: widget.book.id, drafts: drafts);
      },
    );
    if (!mounted) return;
    unawaited(_controller.clearSelection());
  }

  Future<void> _editHighlight(Highlight highlight) async {
    final repository = ref.read(readerRepositoryProvider);
    await showHighlightSheet(
      context,
      previewText: highlight.text ?? readerLocationLabel(highlight.locator),
      initialColor: highlight.color,
      initialNote: highlight.note,
      allowDelete: true,
      onSave: (color, note) => repository.updateHighlight(
        id: highlight.id,
        color: color,
        note: note,
      ),
      onDelete: () => repository.deleteHighlight(highlight.id),
    );
  }

  Future<void> _openJumpDialog(int pageCount, int currentPage) async {
    final controls = _controller is PdfReaderControls
        ? _controller as PdfReaderControls
        : null;
    if (controls == null) return;
    final page = await showDialog<int>(
      context: context,
      builder: (dialogContext) =>
          _JumpPageDialog(pageCount: pageCount, currentPage: currentPage),
    );
    if (page == null || !mounted) return;
    await controls.goToPage(page);
  }

  @override
  Widget build(BuildContext context) {
    final bookmarkCount =
        ref
            .watch(readerBookmarksProvider(widget.book.id))
            .asData
            ?.value
            .length ??
        0;
    final highlights =
        ref.watch(readerHighlightsProvider(widget.book.id)).asData?.value ??
        const <Highlight>[];
    _syncEpubHighlights(highlights);
    final highlightCount = highlights.length;
    if (!_progressLoaded) {
      return Column(
        children: [
          _ReaderTopBar(
            title: widget.book.title,
            onBack: () => unawaited(_goBack()),
          ),
          const Expanded(
            child: Center(
              key: ValueKey('reader-progress-loading'),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 1.5),
              ),
            ),
          ),
        ],
      );
    }

    final theme = Theme.of(context);
    final wide = MediaQuery.sizeOf(context).width >= AppBreakpoints.medium;
    final pdfControls = _controller is PdfReaderControls
        ? _controller as PdfReaderControls
        : null;
    final epubControls = _controller is EpubReaderControls
        ? _controller as EpubReaderControls
        : null;
    final pageCount = pdfControls?.pageCount ?? _controller.pageCount ?? 0;
    final currentPage = (_position?.locator.sortIndex ?? 1).clamp(
      1,
      pageCount > 0 ? pageCount : 1,
    );
    final percent = _position?.percent ?? 0;
    final surfaceBuilder = ref.watch(readerSurfaceBuilderProvider);
    final isEpubBook = widget.book.format == BookFormat.epub;
    final panelTabs = _panelTabsFor(isEpubBook);

    final surface = surfaceBuilder(
      context: context,
      controller: _controller,
      filePath: widget.filePath,
      initialPageNumber: _initialPage,
      highlights: highlights,
      onHighlightTap: (highlight) => unawaited(_editHighlight(highlight)),
      onCreateHighlight: () => unawaited(_createHighlightFromSelection()),
      onBack: () => unawaited(_goBack()),
    );
    final readerColumn = Column(
      children: [
        Expanded(child: _withAndroidPageTaps(context, surface)),
        if (!_zenMode && epubControls != null)
          _EpubControlsBar(
            controls: epubControls,
            percent: percent,
            dragFraction: _dragFraction,
            chapterFallback: widget.book.title,
            onDragChanged: (value) => setState(() => _dragFraction = value),
            onDragEnd: (value) {
              setState(() => _dragFraction = null);
              unawaited(epubControls.goToFraction(value));
            },
          ),
        if (!_zenMode && pdfControls != null)
          _ReaderControlsBar(
            controls: pdfControls,
            currentPage: currentPage,
            pageCount: pageCount,
            percent: percent,
            dragPage: _dragPage,
            onDragChanged: (value) => setState(() => _dragPage = value),
            onDragEnd: (value) async {
              setState(() => _dragPage = null);
              await pdfControls.goToPage(value.round());
            },
            onJump: () => _openJumpDialog(pageCount, currentPage),
          ),
      ],
    );

    final actions = [
      ..._panelActions(
        wide,
        bookmarkCount: bookmarkCount,
        highlightCount: highlightCount,
        tabs: panelTabs,
      ),
      _ReaderTopBarAction(
        buttonKey: const ValueKey('reader-action-zen'),
        icon: _zenMode ? Icons.fullscreen_exit : Icons.fullscreen,
        label: 'Zen',
        showLabel: wide,
        active: _zenMode,
        onPressed: _toggleZen,
      ),
    ];

    final content = Column(
      children: [
        if (!_zenMode)
          _ReaderTopBar(
            title: widget.book.title,
            onBack: () => unawaited(_goBack()),
            actions: actions,
          ),
        Expanded(
          child: Row(
            children: [
              Expanded(child: readerColumn),
              if (!_zenMode && wide && _panelOpen)
                Container(
                  key: const ValueKey('reader-panel-side'),
                  width: 340,
                  decoration: BoxDecoration(
                    color: theme.scaffoldBackgroundColor,
                    border: Border(
                      left: BorderSide(
                        color: theme.colorScheme.outline,
                        width: AppBorders.width,
                      ),
                    ),
                  ),
                  child: ReaderPanel(
                    tabs: panelTabs,
                    initialTabId: _openPanelTabId ?? 'contents',
                    onTabChanged: (id) {
                      if (mounted) setState(() => _openPanelTabId = id);
                    },
                    onClose: () {
                      setState(() {
                        _panelOpen = false;
                        _openPanelTabId = null;
                      });
                    },
                    builder: (context, tabId) =>
                        _buildPanelContent(tabId, compact: false),
                  ),
                ),
            ],
          ),
        ),
      ],
    );

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _recordActivity(),
      onPointerMove: (_) => _recordActivity(),
      onPointerSignal: (_) => _recordActivity(),
      child: Stack(
        children: [
          Positioned.fill(child: content),
          if (_selection != null && _selection!.isNotEmpty)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: _SelectionHint(
                selection: _selection!,
                onHighlight: () => unawaited(_createHighlightFromSelection()),
                onClear: () => unawaited(_controller.clearSelection()),
              ),
            ),
          if (_zenMode && Theme.of(context).platform != TargetPlatform.android)
            Positioned(
              top: AppSpacing.space8,
              right: AppSpacing.space8,
              child: Semantics(
                button: true,
                label: 'Exit Zen mode',
                child: IconButton(
                  key: const ValueKey('reader-zen-exit'),
                  tooltip: 'Exit Zen mode (Esc)',
                  onPressed: () => _setZen(false),
                  style: IconButton.styleFrom(
                    foregroundColor: theme.colorScheme.onSurface,
                    backgroundColor: theme.scaffoldBackgroundColor,
                    side: BorderSide(
                      color: theme.colorScheme.outline,
                      width: AppBorders.width,
                    ),
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.all(
                        Radius.circular(AppRadii.none),
                      ),
                    ),
                  ),
                  icon: const Icon(Icons.fullscreen_exit, size: 18),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ReaderTopBarAction extends StatelessWidget {
  const _ReaderTopBarAction({
    required this.buttonKey,
    required this.icon,
    required this.label,
    required this.showLabel,
    required this.active,
    this.badgeCount,
    required this.onPressed,
  });

  final Key buttonKey;
  final IconData icon;
  final String label;
  final bool showLabel;
  final bool active;
  final int? badgeCount;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final outline = theme.colorScheme.outline;
    final count = badgeCount;
    if (showLabel) {
      return TextButton(
        key: buttonKey,
        onPressed: onPressed,
        style: TextButton.styleFrom(
          foregroundColor: foreground,
          backgroundColor: active
              ? foreground.withValues(alpha: 0.14)
              : Colors.transparent,
          side: BorderSide(
            color: active ? foreground : Colors.transparent,
            width: AppBorders.width,
          ),
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(AppRadii.none)),
          ),
          minimumSize: const Size(48, 44),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.space4),
          textStyle: AppTypography.meta,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16),
            const SizedBox(width: 4),
            Text(
              count == null ? label : '$label $count',
              style: AppTypography.meta.copyWith(color: foreground),
            ),
          ],
        ),
      );
    }
    Widget iconWidget = Icon(icon, size: 20);
    if (count != null && count > 0) {
      iconWidget = Stack(
        clipBehavior: Clip.none,
        children: [
          iconWidget,
          Positioned(
            right: -8,
            top: -7,
            child: Container(
              constraints: const BoxConstraints(minWidth: 14),
              padding: const EdgeInsets.symmetric(horizontal: 2),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: foreground,
                border: Border.all(
                  color: theme.scaffoldBackgroundColor,
                  width: AppBorders.width,
                ),
              ),
              child: Text(
                '$count',
                style: AppTypography.micro.copyWith(
                  color: theme.scaffoldBackgroundColor,
                  fontSize: 8,
                  height: 1.2,
                ),
              ),
            ),
          ),
        ],
      );
    }
    final semanticsLabel = count == null ? label : '$label $count';
    return Semantics(
      label: semanticsLabel,
      button: true,
      selected: active,
      child: IconButton(
        key: buttonKey,
        tooltip: count == null ? label : '$label ($count)',
        onPressed: onPressed,
        style: IconButton.styleFrom(
          side: BorderSide(
            color: active ? foreground : outline,
            width: AppBorders.width,
          ),
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(AppRadii.none)),
          ),
          minimumSize: const Size(44, 44),
          padding: EdgeInsets.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        icon: iconWidget,
      ),
    );
  }
}

class _ReaderTopBar extends StatelessWidget {
  const _ReaderTopBar({
    required this.title,
    required this.onBack,
    this.actions = const [],
  });

  final String title;
  final VoidCallback onBack;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final outline = theme.colorScheme.outline;
    return Container(
      key: const ValueKey('reader-top-bar'),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.space4,
        vertical: AppSpacing.space4,
      ),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: outline, width: AppBorders.width),
        ),
      ),
      child: Row(
        children: [
          IconButton(
            key: const ValueKey('reader-back'),
            tooltip: 'Back',
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back, size: 20),
          ),
          Container(
            width: AppBorders.width,
            height: AppSpacing.space24,
            color: outline,
          ),
          const SizedBox(width: AppSpacing.space12),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.bookTitle.copyWith(
                fontSize: 18,
                color: theme.colorScheme.onSurface,
              ),
            ),
          ),
          ...actions,
        ],
      ),
    );
  }
}

class _EpubControlsBar extends StatelessWidget {
  const _EpubControlsBar({
    required this.controls,
    required this.percent,
    required this.dragFraction,
    required this.chapterFallback,
    required this.onDragChanged,
    required this.onDragEnd,
  });

  final EpubReaderControls controls;
  final double percent;
  final double? dragFraction;
  final String chapterFallback;
  final ValueChanged<double> onDragChanged;
  final ValueChanged<double> onDragEnd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;
    final outline = theme.colorScheme.outline;
    final clampedPercent = percent.isFinite ? percent.clamp(0.0, 1.0) : 0.0;
    final label = (controls.currentChapterLabel ?? chapterFallback).trim();
    final chapterLabel = label.isEmpty ? 'EPUB' : label;

    return Container(
      key: const ValueKey('epub-controls'),
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        border: Border(
          top: BorderSide(color: outline, width: AppBorders.width),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.space8,
        AppSpacing.space4,
        AppSpacing.space8,
        AppSpacing.space8,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              IconButton(
                key: const ValueKey('epub-previous-page'),
                tooltip: 'Previous page',
                onPressed: controls.isReady && controls.canGoPrevious
                    ? () => unawaited(controls.previousPage())
                    : null,
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Text(
                  chapterLabel,
                  key: const ValueKey('epub-chapter-label'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: AppTypography.small.copyWith(color: foreground),
                ),
              ),
              IconButton(
                key: const ValueKey('epub-next-page'),
                tooltip: 'Next page',
                onPressed: controls.isReady && controls.canGoNext
                    ? () => unawaited(controls.nextPage())
                    : null,
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.space4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: AppBorders.width,
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 5,
                    ),
                    overlayShape: const RoundSliderOverlayShape(
                      overlayRadius: 14,
                    ),
                    activeTrackColor: foreground,
                    inactiveTrackColor: outline,
                    thumbColor: foreground,
                    overlayColor: foreground.withValues(alpha: 0.12),
                  ),
                  child: Slider(
                    key: const ValueKey('epub-progress-slider'),
                    min: 0,
                    max: 1,
                    value: (dragFraction ?? clampedPercent).clamp(0.0, 1.0),
                    onChanged: onDragChanged,
                    onChangeEnd: onDragEnd,
                  ),
                ),
                Text(
                  '${(clampedPercent * 100).round()}% read',
                  key: const ValueKey('epub-progress-label'),
                  style: AppTypography.meta.copyWith(color: muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ReaderControlsBar extends StatelessWidget {
  const _ReaderControlsBar({
    required this.controls,
    required this.currentPage,
    required this.pageCount,
    required this.percent,
    required this.dragPage,
    required this.onDragChanged,
    required this.onDragEnd,
    required this.onJump,
  });

  final PdfReaderControls controls;
  final int currentPage;
  final int pageCount;
  final double percent;
  final double? dragPage;
  final ValueChanged<double> onDragChanged;
  final ValueChanged<double> onDragEnd;
  final VoidCallback onJump;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final outline = theme.colorScheme.outline;
    final muted = theme.colorScheme.onSurfaceVariant;
    final foreground = theme.colorScheme.onSurface;
    final hasPages = pageCount > 1;
    final zoomPercent = '${(controls.currentZoom * 100).round()}%';

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= AppBreakpoints.medium;
        return Container(
          key: const ValueKey('reader-controls'),
          decoration: BoxDecoration(
            color: theme.scaffoldBackgroundColor,
            border: Border(
              top: BorderSide(color: outline, width: AppBorders.width),
            ),
          ),
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.space8,
            AppSpacing.space4,
            AppSpacing.space8,
            AppSpacing.space8,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (hasPages)
                Row(
                  children: [
                    IconButton(
                      key: const ValueKey('reader-previous-page'),
                      tooltip: 'Previous page',
                      onPressed: currentPage > 1
                          ? () => unawaited(controls.goToPage(currentPage - 1))
                          : null,
                      icon: const Icon(Icons.chevron_left),
                    ),
                    Expanded(
                      child: Center(
                        child: TextButton(
                          key: const ValueKey('reader-page-label'),
                          onPressed: onJump,
                          child: Text(
                            'Page $currentPage / $pageCount',
                            style: AppTypography.small.copyWith(
                              color: foreground,
                            ),
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      key: const ValueKey('reader-next-page'),
                      tooltip: 'Next page',
                      onPressed: currentPage < pageCount
                          ? () => unawaited(controls.goToPage(currentPage + 1))
                          : null,
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
              if (hasPages)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.space4,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: AppBorders.width,
                          thumbShape: const RoundSliderThumbShape(
                            enabledThumbRadius: 5,
                          ),
                          overlayShape: const RoundSliderOverlayShape(
                            overlayRadius: 14,
                          ),
                          activeTrackColor: foreground,
                          inactiveTrackColor: outline,
                          thumbColor: foreground,
                          overlayColor: foreground.withValues(alpha: 0.12),
                        ),
                        child: Slider(
                          key: const ValueKey('reader-page-slider'),
                          min: 1,
                          max: pageCount.toDouble(),
                          divisions: pageCount - 1,
                          value: (dragPage ?? currentPage.toDouble()).clamp(
                            1.0,
                            pageCount.toDouble(),
                          ),
                          onChanged: onDragChanged,
                          onChangeEnd: onDragEnd,
                        ),
                      ),
                      Text(
                        '${(percent * 100).round()}% read',
                        key: const ValueKey('reader-progress-label'),
                        style: AppTypography.meta.copyWith(color: muted),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: AppSpacing.space4),
              if (wide)
                Wrap(
                  spacing: AppSpacing.space8,
                  runSpacing: AppSpacing.space4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    IconButton(
                      key: const ValueKey('reader-zoom-out'),
                      tooltip: 'Zoom out',
                      onPressed: controls.isReady
                          ? () => unawaited(controls.zoomOut())
                          : null,
                      icon: const Icon(Icons.remove),
                    ),
                    Text(
                      zoomPercent,
                      key: const ValueKey('reader-zoom-label'),
                      style: AppTypography.small.copyWith(color: foreground),
                    ),
                    IconButton(
                      key: const ValueKey('reader-zoom-in'),
                      tooltip: 'Zoom in',
                      onPressed: controls.isReady
                          ? () => unawaited(controls.zoomIn())
                          : null,
                      icon: const Icon(Icons.add),
                    ),
                    const SizedBox(width: AppSpacing.space8),
                    for (final mode in PdfReaderFitMode.values)
                      _FitModeButton(
                        mode: mode,
                        selected: controls.fitMode == mode,
                        onPressed: controls.isReady
                            ? () => controls.setFitMode(mode)
                            : null,
                      ),
                  ],
                )
              else
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(
                      zoomPercent,
                      key: const ValueKey('reader-zoom-label'),
                      style: AppTypography.small.copyWith(color: foreground),
                    ),
                    const SizedBox(width: AppSpacing.space8),
                    PopupMenuButton<String>(
                      key: const ValueKey('reader-view-menu'),
                      tooltip: 'View options',
                      icon: const Icon(Icons.tune),
                      onSelected: (value) {
                        switch (value) {
                          case 'zoomIn':
                            unawaited(controls.zoomIn());
                          case 'zoomOut':
                            unawaited(controls.zoomOut());
                          case 'fitWidth':
                            controls.setFitMode(PdfReaderFitMode.fitWidth);
                          case 'fitPage':
                            controls.setFitMode(PdfReaderFitMode.fitPage);
                          case 'actualSize':
                            controls.setFitMode(PdfReaderFitMode.actualSize);
                        }
                      },
                      itemBuilder: (context) => [
                        PopupMenuItem(
                          value: 'zoomOut',
                          enabled: controls.isReady,
                          child: const Text('Zoom out'),
                        ),
                        PopupMenuItem(
                          value: 'zoomIn',
                          enabled: controls.isReady,
                          child: const Text('Zoom in'),
                        ),
                        const PopupMenuDivider(),
                        for (final mode in PdfReaderFitMode.values)
                          PopupMenuItem(
                            value: switch (mode) {
                              PdfReaderFitMode.fitWidth => 'fitWidth',
                              PdfReaderFitMode.fitPage => 'fitPage',
                              PdfReaderFitMode.actualSize => 'actualSize',
                            },
                            enabled: controls.isReady,
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 20,
                                  child: controls.fitMode == mode
                                      ? const Icon(Icons.check, size: 16)
                                      : null,
                                ),
                                const SizedBox(width: AppSpacing.space8),
                                Text(mode.label),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
            ],
          ),
        );
      },
    );
  }
}

class _FitModeButton extends StatelessWidget {
  const _FitModeButton({
    required this.mode,
    required this.selected,
    required this.onPressed,
  });

  final PdfReaderFitMode mode;
  final bool selected;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final outline = theme.colorScheme.outline;
    return OutlinedButton(
      key: ValueKey('reader-fit-${mode.name}'),
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: foreground,
        backgroundColor: selected
            ? foreground.withValues(alpha: 0.14)
            : Colors.transparent,
        side: BorderSide(
          color: selected ? foreground : outline,
          width: AppBorders.width,
        ),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppRadii.none)),
        ),
        minimumSize: const Size(48, 40),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.space12),
        textStyle: AppTypography.small,
      ),
      child: Text(mode.label),
    );
  }
}

class _JumpPageDialog extends StatefulWidget {
  const _JumpPageDialog({required this.pageCount, required this.currentPage});

  final int pageCount;
  final int currentPage;

  @override
  State<_JumpPageDialog> createState() => _JumpPageDialogState();
}

class _JumpPageDialogState extends State<_JumpPageDialog> {
  late final TextEditingController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: '${widget.currentPage}');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final value = int.tryParse(_controller.text.trim());
    if (value == null) {
      setState(() => _error = 'Enter a page number.');
      return;
    }
    if (value < 1 || value > widget.pageCount) {
      setState(() => _error = 'Enter a page from 1 to ${widget.pageCount}.');
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(AppRadii.none)),
      ),
      title: const Text('Jump to page'),
      content: SizedBox(
        width: 220,
        child: TextField(
          key: const ValueKey('reader-jump-field'),
          controller: _controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          onSubmitted: (_) => _submit(),
          decoration: InputDecoration(
            labelText: 'Page',
            errorText: _error,
            errorMaxLines: 2,
            border: const OutlineInputBorder(
              borderRadius: BorderRadius.all(Radius.circular(AppRadii.none)),
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(
          key: const ValueKey('reader-jump-go'),
          onPressed: _submit,
          child: const Text('Go'),
        ),
      ],
    );
  }
}

class _SelectionHint extends StatelessWidget {
  const _SelectionHint({
    required this.selection,
    required this.onHighlight,
    required this.onClear,
  });

  final ReaderSelection selection;
  final VoidCallback onHighlight;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.space12,
        vertical: AppSpacing.space4,
      ),
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        border: Border(
          top: BorderSide(
            color: theme.colorScheme.outline,
            width: AppBorders.width,
          ),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '${selection.text.trim().length} characters selected',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.small.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.space8),
          TextButton(
            key: const ValueKey('reader-clear-selection'),
            onPressed: onClear,
            child: const Text('Clear'),
          ),
          const SizedBox(width: AppSpacing.space4),
          FilledButton(
            key: const ValueKey('reader-highlight-selection'),
            onPressed: onHighlight,
            style: FilledButton.styleFrom(
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.all(Radius.circular(AppRadii.none)),
              ),
              minimumSize: const Size(48, 44),
              textStyle: AppTypography.small,
            ),
            child: const Text('Highlight'),
          ),
        ],
      ),
    );
  }
}

class _ReaderLoading extends StatelessWidget {
  const _ReaderLoading({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _ReaderTopBar(title: 'Reader', onBack: onBack),
        const Expanded(
          child: Center(
            key: ValueKey('reader-loading'),
            child: SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 1.5),
            ),
          ),
        ),
      ],
    );
  }
}

class _ReaderMessage extends StatelessWidget {
  const _ReaderMessage({
    required this.eyebrow,
    required this.title,
    required this.message,
    required this.onBack,
  });

  final String eyebrow;
  final String title;
  final String message;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        _ReaderTopBar(title: 'Reader', onBack: onBack, actions: const []),
        Expanded(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.space24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      eyebrow,
                      style: AppTypography.meta.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        letterSpacing: 2,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.space16),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: AppTypography.h2.copyWith(
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.space8),
                    Text(
                      message,
                      textAlign: TextAlign.center,
                      style: AppTypography.small.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.space24),
                    OutlinedButton.icon(
                      onPressed: onBack,
                      icon: const Icon(Icons.arrow_back, size: 16),
                      label: const Text('Back to the library'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
