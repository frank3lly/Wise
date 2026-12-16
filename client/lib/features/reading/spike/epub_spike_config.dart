import 'package:flutter/foundation.dart';

/// Enables the temporary EPUB engine spike route in debug builds only.
///
/// Run with `--dart-define=ENABLE_EPUB_SPIKE=true` on a device or emulator.
/// Release builds and normal debug builds never register the spike route.
const bool kEpubSpikeEnabled =
    kDebugMode && bool.fromEnvironment('ENABLE_EPUB_SPIKE');
