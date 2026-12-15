import 'dart:async';

/// Optional capability for document controllers that emit discrete commits
/// such as a page change or the end of a pan, zoom or scroll gesture.
abstract interface class ReaderPositionCommitNotifier {
  Stream<void> get positionCommitStream;
}
