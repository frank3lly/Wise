import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdfrx/pdfrx.dart';

import 'app/app.dart';
import 'features/library/data/library_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await pdfrxFlutterInitialize();
  final container = ProviderContainer();
  try {
    final seeder = await container.read(welcomeBookSeederProvider.future);
    await seeder.ensureSeeded();
  } catch (_) {
    // The welcome guide must never stop the app from opening.
  }
  runApp(
    UncontrolledProviderScope(container: container, child: const WiseApp()),
  );
}
