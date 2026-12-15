import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../../../design/tokens.dart';
import '../../data/pdf_reader_document_controller.dart';

/// Hosts the native pdfrx viewer and wires it to a document controller.
class PdfReaderSurface extends StatefulWidget {
  const PdfReaderSurface({
    super.key,
    required this.controller,
    required this.filePath,
    required this.onBack,
    this.initialPageNumber = 1,
  });

  final PdfReaderDocumentController controller;
  final String filePath;
  final VoidCallback onBack;
  final int initialPageNumber;

  @override
  State<PdfReaderSurface> createState() => _PdfReaderSurfaceState();
}

class _PdfReaderSurfaceState extends State<PdfReaderSurface> {
  final PdfViewerController _viewer = PdfViewerController();
  late PdfViewerParams _params;
  late PdfReaderFitMode _lastFitMode;
  late int _lastPaintRevision;

  @override
  void initState() {
    super.initState();
    _lastFitMode = widget.controller.fitMode;
    _lastPaintRevision = widget.controller.paintRevision;
    widget.controller.attach(_viewer);
    widget.controller.addListener(_handleControllerChanged);
    _params = _buildParams();
  }

  @override
  void didUpdateWidget(covariant PdfReaderSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller)) {
      oldWidget.controller.removeListener(_handleControllerChanged);
      widget.controller.attach(_viewer);
      widget.controller.addListener(_handleControllerChanged);
      _lastFitMode = widget.controller.fitMode;
      _lastPaintRevision = widget.controller.paintRevision;
      _params = _buildParams();
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_handleControllerChanged);
    super.dispose();
  }

  void _handleControllerChanged() {
    if (!mounted) return;
    final mode = widget.controller.fitMode;
    final revision = widget.controller.paintRevision;
    if (mode == _lastFitMode && revision == _lastPaintRevision) return;
    setState(() {
      _lastFitMode = mode;
      _lastPaintRevision = revision;
      _params = _buildParams();
    });
  }

  PdfViewerParams _buildParams() {
    final paintCallbacks = widget.controller.pagePaintCallbacks;
    return PdfViewerParams(
      backgroundColor: AppColors.surfaceDark,
      layoutStrategy: SequentialPagesLayout(
        scrollDirection: Axis.vertical,
        spacing: AppSpacing.space12,
        margin: AppSpacing.space12,
        fitMode: pdfFitModeFor(widget.controller.fitMode),
      ),
      pageDropShadow: null,
      limitRenderingCache: true,
      maxImageBytesCachedOnMemory: 100 * 1024 * 1024,
      matchTextColor: AppColors.highlightYellow.withValues(alpha: 0.42),
      activeMatchTextColor: AppColors.highlightYellow.withValues(alpha: 0.8),
      pagePaintCallbacks: paintCallbacks.isEmpty ? null : paintCallbacks,
      textSelectionParams: PdfTextSelectionParams(
        enabled: true,
        onTextSelectionChange: _handleSelectionChanged,
      ),
      onViewerReady: _handleViewerReady,
      onPageChanged: _handlePageChanged,
      onInteractionEnd: _handleInteractionEnd,
      loadingBannerBuilder: _buildLoadingBanner,
      errorBannerBuilder: _buildErrorBanner,
    );
  }

  void _handleSelectionChanged(PdfTextSelection selection) {
    unawaited(widget.controller.handleTextSelectionChanged(selection));
  }

  void _handleViewerReady(
    PdfDocument document,
    PdfViewerController controller,
  ) {
    widget.controller.handleViewerReady();
  }

  void _handlePageChanged(int? pageNumber) {
    widget.controller.notifyPageChanged();
  }

  void _handleInteractionEnd(ScaleEndDetails details) {
    widget.controller.notifyInteractionEnd();
  }

  Widget _buildLoadingBanner(
    BuildContext context,
    int bytesDownloaded,
    int? totalBytes,
  ) {
    return Center(
      child: Text(
        'Loading PDF…',
        style: AppTypography.small.copyWith(color: AppColors.muted),
      ),
    );
  }

  Widget _buildErrorBanner(
    BuildContext context,
    Object error,
    StackTrace? stackTrace,
    PdfDocumentRef documentRef,
  ) {
    final isPassword = error is PdfPasswordException;
    final message = isPassword
        ? 'This PDF is password protected and cannot be opened.'
        : 'The PDF could not be opened.';
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.space24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'PDF / ERROR',
              style: AppTypography.meta.copyWith(
                color: AppColors.muted,
                letterSpacing: 2,
              ),
            ),
            const SizedBox(height: AppSpacing.space16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: AppTypography.body.copyWith(color: AppColors.paper),
            ),
            const SizedBox(height: AppSpacing.space16),
            OutlinedButton.icon(
              onPressed: widget.onBack,
              icon: const Icon(Icons.arrow_back, size: 16),
              label: const Text('Back'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PdfViewer.file(
      widget.filePath,
      key: ValueKey(widget.filePath),
      controller: _viewer,
      params: _params,
      initialPageNumber: widget.initialPageNumber < 1
          ? 1
          : widget.initialPageNumber,
      useProgressiveLoading: true,
    );
  }
}
