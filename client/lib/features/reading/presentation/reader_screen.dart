import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/tokens.dart';
import '../../../design/wise_icons.dart';
import '../../library/domain/book_format.dart';
import '../../library/data/book_repository.dart';
import '../../library/data/library_providers.dart';
import '../../library/domain/book_details.dart';
import '../../library/domain/reading_status.dart';
import '../../library/presentation/widgets/book_cover.dart';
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
import '../domain/reading_locator.dart';
import '../domain/reader_preferences.dart';
import '../domain/reader_selection.dart';
import 'highlight_colors.dart';
import 'reader_location_label.dart';
import 'reader_providers.dart';
import 'widgets/dictionary_lookup_dialog.dart';
import 'widgets/highlight_sheet.dart';
import 'widgets/reader_bookmarks_panel.dart';
import 'widgets/reader_contents_panel.dart';
import 'widgets/reader_highlights_panel.dart';
import 'widgets/reader_panel.dart';
import 'widgets/reader_search_panel.dart';
import 'widgets/reader_style_panel.dart';
import 'widgets/translation_dialog.dart';

const List<ReaderPanelTabInfo> _baseReaderPanelTabs = [
  ReaderPanelTabInfo(
    id: 'contents',
    label: 'Contents',
    icon: WiseIcons.contents,
  ),
  ReaderPanelTabInfo(id: 'search', label: 'Search', icon: WiseIcons.search),
  ReaderPanelTabInfo(
    id: 'bookmarks',
    label: 'Bookmarks',
    icon: WiseIcons.bookmark,
  ),
  ReaderPanelTabInfo(
    id: 'highlights',
    label: 'Highlights',
    icon: WiseIcons.highlight,
  ),
];

const ReaderPanelTabInfo _stylePanelTab = ReaderPanelTabInfo(
  id: 'style',
  label: 'Style',
  icon: WiseIcons.type,
);

List<ReaderPanelTabInfo> _panelTabsFor(bool isEpub) {
  return [..._baseReaderPanelTabs, if (isEpub) _stylePanelTab];
}

/// Full-screen reader route for `/reader/:bookId`.
class ReaderScreen extends ConsumerWidget {
  const ReaderScreen({
    super.key,
    required this.bookId,
    this.fromReading = false,
  });

  final String bookId;

  /// True when opened from the Reading tab, so Back returns to the library.
  final bool fromReading;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final details = ref.watch(bookDetailsProvider(bookId));
    final storage = ref.watch(bookStorageProvider);
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      resizeToAvoidBottomInset: false,
      body: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.only(bottom: bottomInset),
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
                    fromReading: fromReading,
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }

  void _goBack(BuildContext context) {
    final router = GoRouter.of(context);
    if (!fromReading && router.canPop()) {
      router.pop();
    } else {
      router.go('/library');
    }
  }
}

class _ReaderView extends ConsumerStatefulWidget {
  const _ReaderView({
    super.key,
    required this.book,
    required this.filePath,
    required this.fromReading,
  });

  final BookDetails book;
  final String filePath;
  final bool fromReading;

  @override
  ConsumerState<_ReaderView> createState() => _ReaderViewState();
}

class _ReaderViewState extends ConsumerState<_ReaderView>
    with WidgetsBindingObserver {
  static const MethodChannel _readerKeysChannel = MethodChannel(
    'wise/reader_keys',
  );
  static const Duration _controlsAutoHide = Duration(seconds: 3);
  static const double _controlsRevealTopEdge = 72;
  static const double _controlsRevealBottomEdge = 96;
  late final ReaderDocumentController _controller;
  late final ReaderProgressController _progress;
  late final ReadingSessionTracker _sessionTracker;
  StreamSubscription<ReaderPosition>? _positionSubscription;
  StreamSubscription<ReaderSelection?>? _selectionSubscription;
  StreamSubscription<Highlight>? _highlightTapSubscription;
  StreamSubscription<String>? _selectionRejectedSubscription;
  StreamSubscription<EpubEnginePointerEdge>? _pointerEdgeSubscription;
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
  bool _controlsVisible = true;
  Timer? _controlsHideTimer;
  bool _compactPanelOpen = false;
  bool _savingHighlight = false;
  bool _adjustingSelection = false;
  bool _finishedMarked = false;
  bool _pageCountSettled = false;
  bool _savingPageCount = false;
  int? _pageTapPointer;
  Offset? _pageTapStart;
  Duration? _pageTapStartedAt;
  bool _pageTapHadSelection = false;
  final GlobalKey _rootKey = GlobalKey();
  final GlobalKey _surfaceAreaKey = GlobalKey();
  final GlobalKey _topBarKey = GlobalKey();
  final GlobalKey _bottomControlsKey = GlobalKey();
  bool _desktopHoverHold = false;
  Offset? _lastPointerPosition;
  Offset? _selectionAnchor;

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
      _pointerEdgeSubscription = epubControls.pointerEdgeStream.listen((event) {
        if (!mounted || !_progressLoaded) return;
        if (Theme.of(context).platform == TargetPlatform.android) return;
        _recordActivity();
        if (event.edge == 'none') {
          _desktopHoverHold = false;
          if (_controlsVisible) _scheduleControlsHide();
        } else {
          _desktopHoverHold = true;
          _showControls();
        }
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
    _scheduleControlsHide();
    final initialPosition = _position;
    if (initialPosition != null) {
      unawaited(_markFinishedIfNeeded(initialPosition));
    }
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
    _pointerEdgeSubscription?.cancel();
    _controlsHideTimer?.cancel();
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
      unawaited(_turnPage(next: false));
    } else if (direction == 'down') {
      unawaited(_turnPage(next: true));
    }
  }

  bool _onKeyEvent(KeyEvent event) {
    if (event is KeyDownEvent && mounted) {
      _sessionTracker.recordActivity();
      final routeIsCurrent = ModalRoute.of(context)?.isCurrent ?? true;
      if (routeIsCurrent && !_editingText() && _progressLoaded) {
        final key = event.logicalKey;
        if (_isNextPageKey(key)) {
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
        key == LogicalKeyboardKey.audioVolumeDown;
  }

  bool _isPreviousPageKey(LogicalKeyboardKey key) {
    return key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.pageUp ||
        key == LogicalKeyboardKey.audioVolumeUp;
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

  Widget _withReaderTaps(BuildContext context, Widget child) {
    final isAndroid = Theme.of(context).platform == TargetPlatform.android;
    return LayoutBuilder(
      builder: (context, constraints) {
        return Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (event) {
            _pageTapPointer = event.pointer;
            _pageTapStart = event.localPosition;
            _pageTapStartedAt = event.timeStamp;
            _pageTapHadSelection = _selection != null && _selection!.isNotEmpty;
          },
          onPointerUp: (event) {
            if (_pageTapPointer != event.pointer) return;
            final hadSelection = _pageTapHadSelection;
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
            if (hadSelection) {
              // Dismissing the selection popup must never turn a page.
              // Real PDF selections are dismissed by pdfrx's general tap
              // handler so its selection handles keep working while dragging.
              if (_controller is! PdfReaderDocumentController) {
                unawaited(_controller.clearSelection());
              }
              return;
            }
            if (_selection != null && _selection!.isNotEmpty) return;
            if (!isAndroid) return;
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
              _toggleControls();
              return;
            }
            if (x >= width * 0.68) {
              unawaited(_turnPage(next: true));
            } else if (x <= width * 0.32) {
              unawaited(_turnPage(next: false));
            }
          },
          onPointerCancel: (event) {
            if (_pageTapPointer == event.pointer) {
              _clearPageTap();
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
    _pageTapHadSelection = false;
  }

  bool _editingText() {
    final focusContext = FocusManager.instance.primaryFocus?.context;
    if (focusContext == null) return false;
    return focusContext.widget is EditableText ||
        focusContext.findAncestorWidgetOfExactType<EditableText>() != null ||
        focusContext.findAncestorWidgetOfExactType<TextField>() != null;
  }

  bool _isDesktop(BuildContext context) {
    final platform = Theme.of(context).platform;
    return platform == TargetPlatform.windows ||
        platform == TargetPlatform.macOS ||
        platform == TargetPlatform.linux;
  }

  bool get _anyPanelOpen => _panelOpen || _compactPanelOpen;

  void _scheduleControlsHide() {
    _controlsHideTimer?.cancel();
    if (!mounted || !_progressLoaded || _anyPanelOpen) return;
    _controlsHideTimer = Timer(_controlsAutoHide, () {
      if (!mounted) return;
      if (_anyPanelOpen) return;
      if (_desktopHoverHold) {
        _scheduleControlsHide();
        return;
      }
      if (_controlsVisible) {
        setState(() => _controlsVisible = false);
      }
    });
  }

  void _showControls({bool scheduleHide = true}) {
    if (!mounted || !_progressLoaded) return;
    _controlsHideTimer?.cancel();
    if (!_controlsVisible) {
      setState(() => _controlsVisible = true);
    }
    if (scheduleHide) _scheduleControlsHide();
  }

  void _hideControls() {
    _controlsHideTimer?.cancel();
    _desktopHoverHold = false;
    if (_controlsVisible && mounted) {
      setState(() => _controlsVisible = false);
    }
  }

  void _toggleControls() {
    if (_anyPanelOpen) return;
    if (_controlsVisible) {
      _hideControls();
    } else {
      _showControls();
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
    unawaited(_markFinishedIfNeeded(position));
    unawaited(_saveEpubPageCountIfNeeded(position));
  }

  Future<void> _saveEpubPageCountIfNeeded(ReaderPosition position) async {
    if (widget.book.format != BookFormat.epub) return;
    if (_pageCountSettled || widget.book.pageCount != null) {
      _pageCountSettled = true;
      return;
    }
    final count = position.pageCount;
    if (count == null || count < 1) return;
    if (_savingPageCount) return;
    _savingPageCount = true;
    try {
      final updated = await ref
          .read(bookRepositoryProvider)
          .updatePageCountIfMissing(widget.book.id, count);
      _pageCountSettled = true;
      if (updated && mounted) {
        ref.invalidate(bookDetailsProvider(widget.book.id));
      }
    } catch (_) {
      // A failed page-count persistence must never interrupt reading.
    } finally {
      _savingPageCount = false;
    }
  }

  bool _isCompletedPosition(ReaderPosition position) {
    final locator = position.locator;
    if (locator is PdfLocator) {
      final count =
          (_controller is PdfReaderControls
              ? (_controller as PdfReaderControls).pageCount
              : _controller.pageCount) ??
          widget.book.pageCount;
      if (count != null && count > 0) {
        return locator.page >= count;
      }
    }
    return position.percent >= 1 - 1e-6;
  }

  Future<void> _markFinishedIfNeeded(ReaderPosition position) async {
    if (_finishedMarked) return;
    if (!_isCompletedPosition(position)) return;
    if (widget.book.status == ReadingStatus.finished) {
      _finishedMarked = true;
      return;
    }
    _finishedMarked = true;
    try {
      await ref.read(bookRepositoryProvider).markFinished(widget.book.id);
      if (!mounted) return;
      ref.invalidate(bookDetailsProvider(widget.book.id));
    } catch (_) {
      _finishedMarked = false;
    }
  }

  void _onSelection(ReaderSelection? selection) {
    if (!mounted) return;
    _recordActivity();
    setState(() {
      _selection = selection;
      if (selection == null || selection.isEmpty) {
        _adjustingSelection = false;
        _selectionAnchor = null;
      } else if (selection.layout == null) {
        _selectionAnchor = _lastPointerPosition;
      } else {
        _selectionAnchor = null;
      }
    });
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
      await controls.applyStyle(EpubReaderStyle.fromPreferences(_preferences));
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

  Future<void> _finishReadingSession() async {
    if (_selection != null && _selection!.isNotEmpty) {
      unawaited(_controller.clearSelection());
    }
    await _progress.flush();
    await _sessionTracker.stop();
  }

  Future<void> _goBack() async {
    await _finishReadingSession();
    if (!mounted) return;
    final router = GoRouter.of(context);
    if (!widget.fromReading && router.canPop()) {
      router.pop();
    } else {
      router.go('/library');
    }
  }

  Future<void> _openBookDetails() async {
    await _finishReadingSession();
    if (!mounted) return;
    GoRouter.of(context).go('/library/${widget.book.id}');
  }

  void _togglePanel(String tabId) {
    if (_selection != null && _selection!.isNotEmpty) {
      unawaited(_controller.clearSelection());
    }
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
    if (_panelOpen) {
      _controlsHideTimer?.cancel();
      _showControls(scheduleHide: false);
    } else {
      _scheduleControlsHide();
    }
  }

  Future<void> _openCompactPanel(String tabId) async {
    final tabs = _panelTabsFor(widget.book.format == BookFormat.epub);
    _controlsHideTimer?.cancel();
    _compactPanelOpen = true;
    if (!_controlsVisible && mounted) {
      setState(() => _controlsVisible = true);
    }
    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppRadii.none)),
        ),
        builder: (sheetContext) {
          var activeTab = tabId;
          return StatefulBuilder(
            builder: (context, setSheetState) {
              final mediaQuery = MediaQuery.of(context);
              final screenHeight = mediaQuery.size.height;
              final keyboardInset = mediaQuery.viewInsets.bottom;
              final availableHeight = math.max(
                0.0,
                screenHeight - keyboardInset - AppSpacing.space24,
              );
              final height = math.min(screenHeight * 0.72, availableHeight);
              return Padding(
                padding: EdgeInsets.only(bottom: mediaQuery.viewInsets.bottom),
                child: SafeArea(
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
                          onTabChanged: (id) {
                            _openPanelTabId = id;
                            if (id != activeTab) {
                              setSheetState(() => activeTab = id);
                            }
                          },
                          onClose: () => Navigator.of(sheetContext).pop(),
                          builder: (context, activeTabId) => _buildPanelContent(
                            activeTabId,
                            compact: true,
                            preferences: preferences,
                            onClosePanel: () =>
                                Navigator.of(sheetContext).pop(),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              );
            },
          );
        },
      );
    } finally {
      _compactPanelOpen = false;
      _scheduleControlsHide();
    }
  }

  Widget _buildPanelContent(
    String tabId, {
    required bool compact,
    VoidCallback? onClosePanel,
    ReaderPreferences? preferences,
  }) {
    return switch (tabId) {
      'contents' => ReaderContentsPanel(controller: _controller),
      'search' => ReaderSearchPanel(
        controller: _controller,
        compact: compact,
        onClosePanel: onClosePanel,
      ),
      'bookmarks' => ReaderBookmarksPanel(
        bookId: widget.book.id,
        controller: _controller,
        compact: compact,
        onClosePanel: onClosePanel,
      ),
      'highlights' => ReaderHighlightsPanel(
        bookId: widget.book.id,
        controller: _controller,
        compact: compact,
        onClosePanel: onClosePanel,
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

  Future<void> _createHighlightFromSelection(
    HighlightColor color, {
    String? note,
  }) async {
    if (_savingHighlight) return;
    final selection = _selection;
    final controls = _controller is PdfReaderControls
        ? _controller as PdfReaderControls
        : null;
    final normalizedNote = note?.trim();
    final drafts = selection == null
        ? const <HighlightDraft>[]
        : highlightDraftsFromSelection(
            selection: selection,
            color: color,
            note: normalizedNote == null || normalizedNote.isEmpty
                ? null
                : normalizedNote,
            zoom: controls?.currentZoom,
          );
    if (drafts.isEmpty) {
      _showMessage(
        widget.book.format == BookFormat.epub
            ? 'Select text within one chapter to highlight it.'
            : 'Select text to highlight. Scanned PDFs need OCR, which is not '
                  'available.',
      );
      return;
    }
    setState(() => _savingHighlight = true);
    try {
      await ref
          .read(readerRepositoryProvider)
          .addHighlights(bookId: widget.book.id, drafts: drafts);
      if (!mounted) return;
      await _controller.clearSelection();
    } catch (_) {
      if (mounted) _showMessage('The highlight could not be saved.');
    } finally {
      if (mounted) setState(() => _savingHighlight = false);
    }
  }

  Future<void> _copySelection() async {
    final text = _selection?.text ?? '';
    if (text.trim().isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    _showMessage('Copied');
  }

  Future<void> _openDictionary() async {
    final selection = _selection;
    if (selection == null || selection.isEmpty) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final controller = _controller;
    final language = controller is EpubReaderControls
        ? (controller as EpubReaderControls).language
        : null;
    await showDictionaryLookupDialog(
      context,
      service: ref.read(dictionaryServiceProvider),
      selectionText: selection.text,
      languageHint: language,
    );
  }

  Future<void> _openTranslate() async {
    final selection = _selection;
    if (selection == null || selection.isEmpty) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final controller = _controller;
    final language = controller is EpubReaderControls
        ? (controller as EpubReaderControls).language
        : null;
    await showTranslateDialog(
      context,
      service: ref.read(translationServiceProvider),
      selectionText: selection.text,
      languageHint: language,
    );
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
    _controlsHideTimer?.cancel();
    final page = await showDialog<int>(
      context: context,
      builder: (dialogContext) =>
          _JumpPageDialog(pageCount: pageCount, currentPage: currentPage),
    );
    if (!mounted) return;
    _scheduleControlsHide();
    if (page == null) return;
    await controls.goToPage(page);
  }

  void _clearDesktopHoverHold() {
    if (!mounted) return;
    _desktopHoverHold = false;
    if (_controlsVisible) _scheduleControlsHide();
  }

  bool _isPointerOverVisibleControls(Offset localPosition) {
    final rootObject = _rootKey.currentContext?.findRenderObject();
    if (rootObject is! RenderBox || !rootObject.hasSize) return false;
    bool containsKey(GlobalKey key) {
      final object = key.currentContext?.findRenderObject();
      if (object is! RenderBox || !object.hasSize) return false;
      final topLeft = rootObject.globalToLocal(
        object.localToGlobal(Offset.zero),
      );
      return (topLeft & object.size).inflate(4).contains(localPosition);
    }

    return containsKey(_topBarKey) || containsKey(_bottomControlsKey);
  }

  void _maybeRevealControls(BuildContext context, Offset localPosition) {
    if (!_progressLoaded || !_isDesktop(context)) return;
    final rootObject = _rootKey.currentContext?.findRenderObject();
    if (rootObject is! RenderBox || !rootObject.hasSize) return;
    final height = rootObject.size.height;
    final nearEdge =
        localPosition.dy <= _controlsRevealTopEdge ||
        localPosition.dy >= height - _controlsRevealBottomEdge;
    final overControls =
        _controlsVisible && _isPointerOverVisibleControls(localPosition);
    if (nearEdge || overControls) {
      _desktopHoverHold = true;
      _showControls();
      return;
    }
    final wasHolding = _desktopHoverHold;
    _desktopHoverHold = false;
    if (wasHolding && _controlsVisible) {
      _scheduleControlsHide();
    }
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
      onCreateHighlight: () =>
          unawaited(_createHighlightFromSelection(HighlightColor.yellow)),
      onBack: () => unawaited(_goBack()),
    );
    final selectionLayout = _selection?.layout;
    final showCustomHandles =
        selectionLayout != null &&
        selectionLayout.customSelection &&
        epubControls != null;
    final sidePanelOpen = wide && _panelOpen;
    const sidePanelWidth = 340.0;

    final actions = _panelActions(
      wide,
      bookmarkCount: bookmarkCount,
      highlightCount: highlightCount,
      tabs: panelTabs,
    );

    final selection = _selection;
    Offset? popupAnchor;
    Rect? popupSelectionBounds;
    Rect? popupBounds;
    var popupWidth = 300.0;
    final rootObject = _rootKey.currentContext?.findRenderObject();
    final surfaceObject = _surfaceAreaKey.currentContext?.findRenderObject();
    final rootBox = rootObject is RenderBox && rootObject.hasSize
        ? rootObject
        : null;
    final surfaceBox = surfaceObject is RenderBox && surfaceObject.hasSize
        ? surfaceObject
        : null;
    Rect? surfaceRect;
    if (rootBox != null && surfaceBox != null) {
      final topLeft = rootBox.globalToLocal(
        surfaceBox.localToGlobal(Offset.zero),
      );
      surfaceRect = topLeft & surfaceBox.size;
    }
    if (selection != null && selection.isNotEmpty) {
      final layout = selection.layout;
      if (surfaceRect != null &&
          layout != null &&
          layout.viewportWidth > 0 &&
          layout.viewportHeight > 0) {
        final scaleX = surfaceRect.width / layout.viewportWidth;
        final scaleY = surfaceRect.height / layout.viewportHeight;
        Rect? union;
        for (final box in layout.boxes) {
          final rect = Rect.fromLTWH(
            surfaceRect.left + box.left * scaleX,
            surfaceRect.top + box.top * scaleY,
            box.width * scaleX,
            box.height * scaleY,
          );
          union = union == null ? rect : union.expandToInclude(rect);
        }
        if (union != null) {
          popupSelectionBounds = union;
          final anchorX = surfaceRect.left + layout.end.x * scaleX;
          popupAnchor = Offset(
            anchorX.clamp(union.left, union.right),
            union.bottom,
          );
        }
      }
      popupAnchor ??= _selectionAnchor;
      final mediaQuery = MediaQuery.of(context);
      final rootWidth = rootBox?.size.width ?? mediaQuery.size.width;
      final rootHeight = rootBox?.size.height ?? mediaQuery.size.height;
      final rootTopGlobal =
          rootBox?.localToGlobal(Offset.zero).dy ?? mediaQuery.padding.top;
      final keyboardTop = mediaQuery.size.height - mediaQuery.viewInsets.bottom;
      final visibleBottom = math.max(
        0.0,
        math.min(rootHeight, keyboardTop - rootTopGlobal),
      );
      final area = surfaceRect ?? Rect.fromLTWH(0, 0, rootWidth, rootHeight);
      final left = area.left + AppSpacing.space12;
      final right = area.right - AppSpacing.space12;
      final top = area.top + AppSpacing.space12;
      final bottom = math.max(
        top,
        math.min(area.bottom, visibleBottom) - AppSpacing.space12,
      );
      popupBounds = Rect.fromLTRB(left, top, math.max(left, right), bottom);
      popupAnchor ??= Offset(
        (popupBounds.left + popupBounds.right) / 2,
        popupBounds.bottom - 40,
      );
      final availableWidth =
          (surfaceRect?.width ?? rootWidth) - AppSpacing.space24;
      popupWidth = availableWidth.clamp(220.0, 340.0).toDouble();
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        unawaited(_goBack());
      },
      child: Listener(
        key: _rootKey,
        behavior: HitTestBehavior.translucent,
        onPointerDown: (event) {
          _recordActivity();
          _lastPointerPosition = event.localPosition;
          if (_controlsVisible) {
            _scheduleControlsHide();
          } else {
            _maybeRevealControls(context, event.localPosition);
          }
        },
        onPointerHover: (event) {
          _recordActivity();
          _lastPointerPosition = event.localPosition;
          _maybeRevealControls(context, event.localPosition);
        },
        onPointerMove: (event) {
          _recordActivity();
          _lastPointerPosition = event.localPosition;
          _maybeRevealControls(context, event.localPosition);
        },
        onPointerUp: (event) {
          _lastPointerPosition = event.localPosition;
        },
        onPointerSignal: (_) => _recordActivity(),
        child: Stack(
          children: [
            Positioned.fill(
              child: Stack(
                key: _surfaceAreaKey,
                fit: StackFit.expand,
                children: [
                  _withReaderTaps(context, surface),
                  if (showCustomHandles)
                    Positioned.fill(
                      child: _EpubSelectionOverlay(
                        key: const ValueKey('epub-selection-overlay'),
                        layout: selectionLayout,
                        onAdjust: (handle, point, allowPageTurn) => unawaited(
                          epubControls.adjustSelection(
                            handle.name,
                            point.dx,
                            point.dy,
                            allowPageTurn: allowPageTurn,
                          ),
                        ),
                        onAdjustingChanged: (adjusting) {
                          if (_adjustingSelection == adjusting || !mounted) {
                            return;
                          }
                          setState(() => _adjustingSelection = adjusting);
                        },
                      ),
                    ),
                ],
              ),
            ),
            if (sidePanelOpen)
              Positioned(
                top: _ReaderTopBar.height,
                right: 0,
                bottom: 0,
                width: sidePanelWidth,
                child: Container(
                  key: const ValueKey('reader-panel-side'),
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
                      _scheduleControlsHide();
                    },
                    builder: (context, tabId) =>
                        _buildPanelContent(tabId, compact: false),
                  ),
                ),
              ),
            if (_controlsVisible)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: MouseRegion(
                  onExit: (_) => _clearDesktopHoverHold(),
                  child: KeyedSubtree(
                    key: _topBarKey,
                    child: _ReaderTopBar(
                      title: widget.book.title,
                      book: widget.book,
                      onBack: () => unawaited(_goBack()),
                      onCoverTap: () => unawaited(_openBookDetails()),
                      actions: actions,
                    ),
                  ),
                ),
              ),
            if (_controlsVisible && epubControls != null)
              Positioned(
                left: 0,
                right: sidePanelOpen ? sidePanelWidth : 0,
                bottom: 0,
                child: MouseRegion(
                  onExit: (_) => _clearDesktopHoverHold(),
                  child: KeyedSubtree(
                    key: _bottomControlsKey,
                    child: _EpubControlsBar(
                      controls: epubControls,
                      percent: percent,
                      currentPage: _position?.page,
                      pageCount: _position?.pageCount,
                      dragFraction: _dragFraction,
                      chapterFallback: widget.book.title,
                      onDragChanged: (value) =>
                          setState(() => _dragFraction = value),
                      onDragEnd: (value) {
                        setState(() => _dragFraction = null);
                        unawaited(epubControls.goToFraction(value));
                      },
                    ),
                  ),
                ),
              ),
            if (_controlsVisible && pdfControls != null)
              Positioned(
                left: 0,
                right: sidePanelOpen ? sidePanelWidth : 0,
                bottom: 0,
                child: MouseRegion(
                  onExit: (_) => _clearDesktopHoverHold(),
                  child: KeyedSubtree(
                    key: _bottomControlsKey,
                    child: _ReaderControlsBar(
                      controls: pdfControls,
                      currentPage: currentPage,
                      pageCount: pageCount,
                      percent: percent,
                      dragPage: _dragPage,
                      onDragChanged: (value) =>
                          setState(() => _dragPage = value),
                      onDragEnd: (value) async {
                        setState(() => _dragPage = null);
                        await pdfControls.goToPage(value.round());
                      },
                      onJump: () => _openJumpDialog(pageCount, currentPage),
                    ),
                  ),
                ),
              ),
            if (!_adjustingSelection &&
                selection != null &&
                selection.isNotEmpty &&
                popupAnchor != null &&
                popupBounds != null)
              Positioned.fill(
                child: CustomSingleChildLayout(
                  delegate: _SelectionPopupLayoutDelegate(
                    anchor: popupAnchor,
                    selectionBounds: popupSelectionBounds,
                    bounds: popupBounds,
                  ),
                  child: SizedBox(
                    width: popupWidth,
                    child: _SelectionPopup(
                      selection: selection,
                      busy: _savingHighlight,
                      onColor: (color, note) => unawaited(
                        _createHighlightFromSelection(color, note: note),
                      ),
                      onCopy: () => unawaited(_copySelection()),
                      onDictionary: () => unawaited(_openDictionary()),
                      onTranslate: () => unawaited(_openTranslate()),
                    ),
                  ),
                ),
              ),
          ],
        ),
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
  final WiseIcons icon;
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
            WiseIcon(icon, size: 16),
            const SizedBox(width: 4),
            Text(
              count == null ? label : '$label $count',
              style: AppTypography.meta.copyWith(color: foreground),
            ),
          ],
        ),
      );
    }
    Widget iconWidget = WiseIcon(icon, size: 20);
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
    this.book,
    this.onCoverTap,
    this.actions = const [],
  });

  static const double height = 56;

  final String title;
  final BookDetails? book;
  final VoidCallback onBack;
  final VoidCallback? onCoverTap;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final outline = theme.colorScheme.outline;
    final book = this.book;
    final isAndroid = theme.platform == TargetPlatform.android;
    return Container(
      key: const ValueKey('reader-top-bar'),
      height: height,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.space4,
        vertical: AppSpacing.space4,
      ),
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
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
            icon: const WiseIcon(WiseIcons.arrowLeft, size: 20),
          ),
          if (book != null) ...[
            const SizedBox(width: AppSpacing.space4),
            Tooltip(
              message: 'Book details',
              child: Semantics(
                button: true,
                label: 'Open book details',
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    key: const ValueKey('reader-cover-button'),
                    onTap: onCoverTap,
                    child: SizedBox(
                      key: const ValueKey('reader-cover-thumbnail'),
                      width: 32,
                      height: 44,
                      child: ExcludeSemantics(
                        child: BookCover(
                          title: book.title,
                          author: book.authorLine,
                          coverPath: book.coverPath,
                          seed: book.id,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (isAndroid)
              const Spacer()
            else ...[
              const SizedBox(width: AppSpacing.space12),
              Expanded(
                child: Text(
                  title,
                  key: const ValueKey('reader-book-title'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bookTitle.copyWith(
                    fontSize: 18,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ),
            ],
          ] else ...[
            Container(
              width: AppBorders.width,
              height: AppSpacing.space24,
              color: outline,
            ),
            const SizedBox(width: AppSpacing.space12),
            Expanded(
              child: Text(
                title,
                key: const ValueKey('reader-book-title'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.bookTitle.copyWith(
                  fontSize: 18,
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ),
          ],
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
    required this.currentPage,
    required this.pageCount,
    required this.dragFraction,
    required this.chapterFallback,
    required this.onDragChanged,
    required this.onDragEnd,
  });

  final EpubReaderControls controls;
  final double percent;
  final int? currentPage;
  final int? pageCount;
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
    final showsPageNumbers =
        currentPage != null && pageCount != null && pageCount! > 0;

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
                icon: const WiseIcon(WiseIcons.chevronLeft),
              ),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      chapterLabel,
                      key: const ValueKey('epub-chapter-label'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: AppTypography.small.copyWith(color: foreground),
                    ),
                    if (showsPageNumbers)
                      Text(
                        'Page $currentPage / $pageCount',
                        key: const ValueKey('epub-page-label'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: AppTypography.meta.copyWith(color: muted),
                      ),
                  ],
                ),
              ),
              IconButton(
                key: const ValueKey('epub-next-page'),
                tooltip: 'Next page',
                onPressed: controls.isReady && controls.canGoNext
                    ? () => unawaited(controls.nextPage())
                    : null,
                icon: const WiseIcon(WiseIcons.chevronRight),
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
                      icon: const WiseIcon(WiseIcons.chevronLeft),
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
                      icon: const WiseIcon(WiseIcons.chevronRight),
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
                      icon: const WiseIcon(WiseIcons.minus),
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
                      icon: const WiseIcon(WiseIcons.plus),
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
                      icon: const WiseIcon(WiseIcons.settings),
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
                                      ? const WiseIcon(
                                          WiseIcons.check,
                                          size: 16,
                                        )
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

class _EpubSelectionOverlay extends StatefulWidget {
  const _EpubSelectionOverlay({
    super.key,
    required this.layout,
    required this.onAdjust,
    required this.onAdjustingChanged,
  });

  final ReaderSelectionLayout layout;
  final void Function(
    ReaderSelectionHandle handle,
    Offset cssPoint,
    bool allowPageTurn,
  )
  onAdjust;
  final ValueChanged<bool> onAdjustingChanged;

  @override
  State<_EpubSelectionOverlay> createState() => _EpubSelectionOverlayState();
}

class _EpubSelectionOverlayState extends State<_EpubSelectionOverlay> {
  final GlobalKey _rootKey = GlobalKey();
  static const double _handleXOffset = 10;
  static const double _handleYOffset = 12;

  void _adjust(
    ReaderSelectionHandle handle,
    Offset globalPosition, {
    required bool allowPageTurn,
  }) {
    final renderObject = _rootKey.currentContext?.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.hasSize) return;
    final layout = widget.layout;
    if (layout.viewportWidth <= 0 || layout.viewportHeight <= 0) return;
    final local = renderObject.globalToLocal(globalPosition);
    final scaleX = renderObject.size.width / layout.viewportWidth;
    final scaleY = renderObject.size.height / layout.viewportHeight;
    if (scaleX <= 0 || scaleY <= 0) return;
    final offset = handle == ReaderSelectionHandle.start
        ? const Offset(-_handleXOffset, _handleYOffset)
        : const Offset(_handleXOffset, _handleYOffset);
    final anchor = local - offset;
    widget.onAdjust(
      handle,
      Offset(anchor.dx / scaleX, anchor.dy / scaleY),
      allowPageTurn,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final layout = widget.layout;
    return LayoutBuilder(
      builder: (context, constraints) {
        final scaleX = layout.viewportWidth > 0
            ? constraints.maxWidth / layout.viewportWidth
            : 1.0;
        final scaleY = layout.viewportHeight > 0
            ? constraints.maxHeight / layout.viewportHeight
            : 1.0;
        Offset toLocal(ReaderSelectionPoint point) =>
            Offset(point.x * scaleX, point.y * scaleY);
        final startCenter =
            toLocal(layout.start) +
            const Offset(-_handleXOffset, _handleYOffset);
        final endCenter =
            toLocal(layout.end) + const Offset(_handleXOffset, _handleYOffset);

        Widget handle(ReaderSelectionHandle which, Offset center) {
          return Positioned(
            left: center.dx - 24,
            top: center.dy - 24,
            width: 48,
            height: 48,
            child: Semantics(
              button: true,
              label: which == ReaderSelectionHandle.start
                  ? 'Drag selection start'
                  : 'Drag selection end',
              child: Listener(
                key: ValueKey('epub-selection-handle-${which.name}'),
                behavior: HitTestBehavior.opaque,
                onPointerDown: (event) {
                  widget.onAdjustingChanged(true);
                  _adjust(which, event.position, allowPageTurn: false);
                },
                onPointerMove: (event) =>
                    _adjust(which, event.position, allowPageTurn: true),
                onPointerUp: (event) {
                  _adjust(which, event.position, allowPageTurn: false);
                  widget.onAdjustingChanged(false);
                },
                onPointerCancel: (event) {
                  _adjust(which, event.position, allowPageTurn: false);
                  widget.onAdjustingChanged(false);
                },
                child: Center(
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.onSurface,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: theme.scaffoldBackgroundColor,
                        width: 2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.45),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                        BoxShadow(
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.9,
                          ),
                          blurRadius: 0,
                          spreadRadius: 1,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        return SizedBox.expand(
          key: _rootKey,
          child: Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              for (final box in layout.boxes)
                Positioned(
                  left: box.left * scaleX,
                  top: box.top * scaleY,
                  width: box.width * scaleX,
                  height: box.height * scaleY,
                  child: IgnorePointer(
                    child: ColoredBox(
                      color: AppColors.highlightYellow.withValues(alpha: 0.42),
                    ),
                  ),
                ),
              handle(ReaderSelectionHandle.start, startCenter),
              handle(ReaderSelectionHandle.end, endCenter),
            ],
          ),
        );
      },
    );
  }
}

class _SelectionPopupLayoutDelegate extends SingleChildLayoutDelegate {
  const _SelectionPopupLayoutDelegate({
    required this.anchor,
    required this.selectionBounds,
    required this.bounds,
  });

  static const double gap = 12;
  final Offset anchor;
  final Rect? selectionBounds;
  final Rect bounds;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    return BoxConstraints.loose(constraints.biggest);
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final maxLeft = math.max(bounds.left, bounds.right - childSize.width);
    final left = (anchor.dx - childSize.width / 2).clamp(bounds.left, maxLeft);
    final aboveAnchor = selectionBounds?.top ?? anchor.dy;
    final belowAnchor = selectionBounds?.bottom ?? anchor.dy;
    final aboveTop = aboveAnchor - gap - childSize.height;
    final belowTop = belowAnchor + (selectionBounds != null ? 40 : gap);
    final maxTop = math.max(bounds.top, bounds.bottom - childSize.height);
    double top;
    if (aboveTop >= bounds.top) {
      top = math.min(aboveTop, maxTop);
    } else if (belowTop + childSize.height <= bounds.bottom) {
      top = belowTop;
    } else {
      top = maxTop;
    }
    top = top.clamp(bounds.top, maxTop);
    return Offset(left, top);
  }

  @override
  bool shouldRelayout(_SelectionPopupLayoutDelegate oldDelegate) {
    return anchor != oldDelegate.anchor ||
        selectionBounds != oldDelegate.selectionBounds ||
        bounds != oldDelegate.bounds;
  }
}

class _SelectionPopup extends StatefulWidget {
  const _SelectionPopup({
    required this.selection,
    required this.busy,
    required this.onColor,
    required this.onCopy,
    required this.onDictionary,
    required this.onTranslate,
  });

  final ReaderSelection selection;
  final bool busy;
  final void Function(HighlightColor color, String? note) onColor;
  final VoidCallback onCopy;
  final VoidCallback onDictionary;
  final VoidCallback onTranslate;

  @override
  State<_SelectionPopup> createState() => _SelectionPopupState();
}

class _SelectionPopupState extends State<_SelectionPopup> {
  late final TextEditingController _noteController;

  @override
  void initState() {
    super.initState();
    _noteController = TextEditingController();
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  String? get _note {
    final text = _noteController.text.trim();
    return text.isEmpty ? null : text;
  }

  void _chooseColor(HighlightColor color) {
    FocusManager.instance.primaryFocus?.unfocus();
    widget.onColor(color, _note);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;
    final outline = theme.colorScheme.outline;
    final count = widget.selection.text.trim().length;
    final busy = widget.busy;

    return Semantics(
      container: true,
      label: '$count characters selected',
      child: DecoratedBox(
        key: const ValueKey('reader-selection-popup'),
        decoration: BoxDecoration(
          color: theme.scaffoldBackgroundColor,
          border: Border.all(color: outline, width: AppBorders.width),
          boxShadow: const [
            BoxShadow(
              color: Color(0x66000000),
              blurRadius: 18,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.space8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const ValueKey('reader-selection-note-field'),
                controller: _noteController,
                enabled: !busy,
                minLines: 1,
                maxLines: 2,
                style: AppTypography.small.copyWith(color: foreground),
                decoration: InputDecoration(
                  hintText: 'Add a note (optional)',
                  hintStyle: AppTypography.small.copyWith(color: muted),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.space8,
                    vertical: AppSpacing.space8,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.zero,
                    borderSide: BorderSide(
                      color: outline,
                      width: AppBorders.width,
                    ),
                  ),
                  disabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.zero,
                    borderSide: BorderSide(
                      color: outline,
                      width: AppBorders.width,
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.zero,
                    borderSide: BorderSide(
                      color: foreground,
                      width: AppBorders.width,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.space8),
              Row(
                children: [
                  IconButton(
                    key: const ValueKey('reader-copy-selection'),
                    tooltip: 'Copy',
                    onPressed: busy ? null : widget.onCopy,
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(
                      minWidth: 38,
                      minHeight: 40,
                    ),
                    padding: EdgeInsets.zero,
                    icon: Icon(Icons.copy, size: 18, color: foreground),
                  ),
                  const SizedBox(width: AppSpacing.space4),
                  IconButton(
                    key: const ValueKey('reader-dictionary-selection'),
                    tooltip: 'Dictionary',
                    onPressed: busy ? null : widget.onDictionary,
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(
                      minWidth: 38,
                      minHeight: 40,
                    ),
                    padding: EdgeInsets.zero,
                    icon: Icon(
                      Icons.menu_book_outlined,
                      size: 19,
                      color: foreground,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.space4),
                  IconButton(
                    key: const ValueKey('reader-translate-selection'),
                    tooltip: 'Translate',
                    onPressed: busy ? null : widget.onTranslate,
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(
                      minWidth: 38,
                      minHeight: 40,
                    ),
                    padding: EdgeInsets.zero,
                    icon: Icon(Icons.translate, size: 19, color: foreground),
                  ),
                  const Spacer(),
                  for (final color in HighlightColor.values)
                    _SelectionColorButton(
                      color: color,
                      busy: busy,
                      onTap: () => _chooseColor(color),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SelectionColorButton extends StatelessWidget {
  const _SelectionColorButton({
    required this.color,
    required this.busy,
    required this.onTap,
  });

  final HighlightColor color;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final label = '${color.label} highlight';
    return Semantics(
      button: true,
      enabled: !busy,
      label: label,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        child: InkResponse(
          key: ValueKey('reader-highlight-${color.wireValue}'),
          onTap: busy ? null : onTap,
          radius: 20,
          child: SizedBox(
            width: 34,
            height: 40,
            child: Center(
              child: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: highlightColorFor(color),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: theme.colorScheme.onSurface,
                    width: AppBorders.width,
                  ),
                ),
              ),
            ),
          ),
        ),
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
                      icon: const WiseIcon(WiseIcons.arrowLeft, size: 16),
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
