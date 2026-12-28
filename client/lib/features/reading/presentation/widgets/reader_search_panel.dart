import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../design/tokens.dart';
import '../../../../design/wise_icons.dart';
import '../../domain/reader_document_controller.dart';
import '../../domain/reader_search_session.dart';

class ReaderSearchPanel extends StatefulWidget {
  const ReaderSearchPanel({
    super.key,
    required this.controller,
    this.compact = false,
    this.onClosePanel,
  });

  final ReaderDocumentController controller;
  final bool compact;
  final VoidCallback? onClosePanel;

  @override
  State<ReaderSearchPanel> createState() => _ReaderSearchPanelState();
}

class _ReaderSearchPanelState extends State<ReaderSearchPanel> {
  final TextEditingController _queryController = TextEditingController();
  ReaderSearchSession? _session;
  StreamSubscription<void>? _changesSubscription;
  Timer? _debounce;
  bool _listeningToController = false;

  @override
  void initState() {
    super.initState();
    _ensureSession(notify: false);
  }

  @override
  void didUpdateWidget(covariant ReaderSearchPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller)) {
      _releaseSession();
      _removeControllerListener();
      _ensureSession(notify: false);
    }
  }

  void _ensureSession({bool notify = true}) {
    if (_session != null || !mounted) return;
    if (!widget.controller.isReady) {
      final controller = widget.controller;
      if (controller is Listenable && !_listeningToController) {
        _listeningToController = true;
        (controller as Listenable).addListener(_handleControllerChanged);
      }
      return;
    }
    _removeControllerListener();
    final session = widget.controller.createSearchSession();
    _session = session;
    _changesSubscription = session.changes.listen((_) {
      if (mounted) setState(() {});
    });
    final query = _queryController.text.trim();
    if (query.isNotEmpty) {
      session.start(query);
    }
    if (notify && mounted) setState(() {});
  }

  void _handleControllerChanged() {
    if (!mounted) return;
    if (_session == null && widget.controller.isReady) {
      _ensureSession();
    }
  }

  void _removeControllerListener() {
    if (!_listeningToController) return;
    final controller = widget.controller;
    if (controller is Listenable) {
      (controller as Listenable).removeListener(_handleControllerChanged);
    }
    _listeningToController = false;
  }

  void _releaseSession() {
    _debounce?.cancel();
    _debounce = null;
    _changesSubscription?.cancel();
    _changesSubscription = null;
    final session = _session;
    _session = null;
    if (session != null) {
      session.clear();
      session.dispose();
    }
  }

  @override
  void dispose() {
    _removeControllerListener();
    _releaseSession();
    _queryController.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    _debounce = null;
    final query = value.trim();
    if (query.isEmpty) {
      _session?.clear();
      setState(() {});
      return;
    }
    setState(() {});
    _debounce = Timer(const Duration(milliseconds: 250), () {
      if (!mounted) return;
      final session = _session;
      if (session != null) {
        session.start(query);
      }
      if (mounted) setState(() {});
    });
  }

  void _submit(String value) {
    _debounce?.cancel();
    _debounce = null;
    final query = value.trim();
    if (query.isEmpty) {
      _session?.clear();
    } else if (_session != null) {
      _session!.start(query);
    }
    if (mounted) setState(() {});
  }

  void _clear() {
    _debounce?.cancel();
    _debounce = null;
    _queryController.clear();
    _session?.clear();
    setState(() {});
  }

  Future<void> _goToOccurrence(ReaderSearchSession session, int index) async {
    session.selectMatch(index);
    await session.goToMatch();
    if (widget.compact) {
      widget.onClosePanel?.call();
    }
  }

  String _occurrenceTitle(ReaderSearchOccurrence occurrence) {
    final chapter = occurrence.chapterLabel?.trim();
    if (chapter != null && chapter.isNotEmpty) return chapter;
    if (occurrence.pageNumber != null) {
      return 'Page ${occurrence.pageNumber}';
    }
    return 'Occurrence ${occurrence.index + 1}';
  }

  Widget _buildOccurrenceList(
    BuildContext context,
    ReaderSearchSession session,
    List<ReaderSearchOccurrence> occurrences,
    int? currentIndex,
  ) {
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;
    final outline = theme.colorScheme.outline;
    return ListView.builder(
      key: const ValueKey('search-occurrences'),
      padding: EdgeInsets.zero,
      itemCount: occurrences.length,
      itemBuilder: (context, position) {
        final occurrence = occurrences[position];
        final selected = currentIndex == occurrence.index;
        final chapter = occurrence.chapterLabel?.trim();
        final hasChapter = chapter != null && chapter.isNotEmpty;
        final pageNumber = occurrence.pageNumber;
        final showPageLine = hasChapter && pageNumber != null;
        final excerpt = occurrence.excerpt.trim();
        final title = _occurrenceTitle(occurrence);
        return Container(
          key: ValueKey('search-occurrence-${occurrence.index}'),
          decoration: BoxDecoration(
            color: selected
                ? foreground.withValues(alpha: 0.08)
                : Colors.transparent,
            border: Border(
              left: BorderSide(
                color: selected ? foreground : Colors.transparent,
                width: AppBorders.width,
              ),
              bottom: BorderSide(color: outline, width: AppBorders.width),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: InkWell(
                  key: ValueKey('search-occurrence-select-${occurrence.index}'),
                  onTap: () => session.selectMatch(occurrence.index),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.space8,
                      vertical: AppSpacing.space8,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          key: ValueKey(
                            'search-occurrence-title-${occurrence.index}',
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.meta.copyWith(
                            color: foreground,
                            letterSpacing: 1.2,
                            fontWeight: selected
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                        ),
                        if (showPageLine) ...[
                          const SizedBox(height: 2),
                          Text(
                            'Page $pageNumber',
                            key: ValueKey(
                              'search-occurrence-page-${occurrence.index}',
                            ),
                            style: AppTypography.meta.copyWith(color: muted),
                          ),
                        ],
                        if (excerpt.isNotEmpty) ...[
                          const SizedBox(height: AppSpacing.space4),
                          Text(
                            excerpt,
                            key: ValueKey(
                              'search-occurrence-excerpt-${occurrence.index}',
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.small.copyWith(color: muted),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              IconButton(
                key: ValueKey('search-occurrence-go-${occurrence.index}'),
                tooltip: 'Go to page',
                onPressed: () =>
                    unawaited(_goToOccurrence(session, occurrence.index)),
                icon: const WiseIcon(WiseIcons.locate, size: 18),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;
    final session = _session;
    if (session == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.space24),
          child: Text(
            'Search becomes available when the book finishes loading.',
            key: const ValueKey('search-not-ready'),
            textAlign: TextAlign.center,
            style: AppTypography.small.copyWith(color: muted),
          ),
        ),
      );
    }

    final query = _queryController.text.trim();
    final error = session.error;
    final unavailable = session.hasUnavailableText;
    final partial = session.hasPartialText;
    final searching = session.isSearching;
    final count = session.matchCount;
    final currentIndex = session.currentIndex;
    final occurrences = session.occurrences;
    final countLabel = currentIndex == null
        ? '– / $count'
        : '${currentIndex + 1} / $count';

    return Padding(
      padding: const EdgeInsets.all(AppSpacing.space12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const ValueKey('search-field'),
            controller: _queryController,
            onChanged: _onQueryChanged,
            onSubmitted: _submit,
            textInputAction: TextInputAction.search,
            style: AppTypography.body.copyWith(color: foreground),
            decoration: InputDecoration(
              hintText: 'Search in book',
              hintStyle: AppTypography.body.copyWith(color: muted),
              prefixIcon: WiseIcon(WiseIcons.search, size: 20, color: muted),
              suffixIcon: query.isEmpty
                  ? null
                  : IconButton(
                      key: const ValueKey('search-clear'),
                      tooltip: 'Clear search',
                      onPressed: _clear,
                      icon: const WiseIcon(WiseIcons.close, size: 18),
                    ),
              isDense: true,
              border: const OutlineInputBorder(
                borderRadius: BorderRadius.all(Radius.circular(AppRadii.none)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: const BorderRadius.all(
                  Radius.circular(AppRadii.none),
                ),
                borderSide: BorderSide(
                  color: theme.colorScheme.outline,
                  width: AppBorders.width,
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.space12),
          if (error != null)
            Expanded(
              child: Align(
                alignment: Alignment.topLeft,
                child: Text(
                  'The search could not be completed: $error',
                  key: const ValueKey('search-error'),
                  style: AppTypography.small.copyWith(color: foreground),
                ),
              ),
            )
          else if (unavailable)
            Expanded(
              child: Align(
                alignment: Alignment.topLeft,
                child: Text(
                  'This book has no searchable text.',
                  key: const ValueKey('search-unavailable'),
                  style: AppTypography.small.copyWith(color: muted),
                ),
              ),
            )
          else ...[
            if (searching) ...[
              Text(
                session.searchingPageNumber != null &&
                        session.totalPageCount != null
                    ? 'Searching page ${session.searchingPageNumber} of '
                          '${session.totalPageCount}…'
                    : session.progress != null &&
                          session.progress!.isFinite &&
                          session.progress! > 0
                    ? 'Searching… ${(session.progress!.clamp(0.0, 1.0) * 100).round()}%'
                    : 'Searching…',
                key: const ValueKey('search-scanning'),
                style: AppTypography.small.copyWith(color: muted),
              ),
              const SizedBox(height: AppSpacing.space8),
            ],
            if (query.isNotEmpty)
              Row(
                children: [
                  IconButton(
                    key: const ValueKey('search-previous'),
                    tooltip: 'Previous match',
                    onPressed: count == 0
                        ? null
                        : () => unawaited(session.goToPrevious()),
                    icon: const WiseIcon(WiseIcons.chevronLeft),
                  ),
                  Expanded(
                    child: Center(
                      child: Text(
                        countLabel,
                        key: const ValueKey('search-count'),
                        style: AppTypography.small.copyWith(color: foreground),
                      ),
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('search-next'),
                    tooltip: 'Next match',
                    onPressed: count == 0
                        ? null
                        : () => unawaited(session.goToNext()),
                    icon: const WiseIcon(WiseIcons.chevronRight),
                  ),
                ],
              ),
            if (query.isNotEmpty && count > 0) ...[
              const SizedBox(height: AppSpacing.space4),
              Expanded(
                child: _buildOccurrenceList(
                  context,
                  session,
                  occurrences,
                  currentIndex,
                ),
              ),
            ],
            if (query.isNotEmpty && !searching && count == 0 && !unavailable)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.space8),
                child: Text(
                  'No matches found in this book.',
                  key: const ValueKey('search-no-results'),
                  style: AppTypography.small.copyWith(color: muted),
                ),
              ),
            if (partial)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.space8),
                child: Text(
                  'Some sections of this book have no extractable text.',
                  key: const ValueKey('search-partial'),
                  style: AppTypography.small.copyWith(color: muted),
                ),
              ),
            if (query.isEmpty && !searching && count == 0)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.space8),
                child: Text(
                  'Type a word or phrase to search this book.',
                  style: AppTypography.small.copyWith(color: muted),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
