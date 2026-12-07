import 'package:material_ui/material_ui.dart';

import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/section_scaffold.dart';

class LibraryScreen extends StatelessWidget {
  const LibraryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const SectionScaffold(
      index: '01',
      title: 'Library',
      description:
          'Every book you import stays on this device, with its cover, '
          'metadata and reading status.',
      child: EmptyState(
        eyebrow: 'SHELF / EMPTY',
        title: 'No books yet.',
        message:
            'Imported PDF and EPUB files will appear here. Each one keeps its '
            'file, its metadata and the position where you stopped reading.',
        footnote: 'Import arrives with the local library.',
      ),
    );
  }
}
