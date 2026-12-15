import 'package:material_ui/material_ui.dart';

import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/section_scaffold.dart';

class ReadingScreen extends StatelessWidget {
  const ReadingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const SectionScaffold(
      index: '02',
      title: 'Reading',
      description:
          'The last opened book picks up exactly where you stopped, even '
          'without a connection.',
      child: EmptyState(
        eyebrow: 'DESK / EMPTY',
        title: 'Nothing open.',
        message:
            'The book you are reading will wait here, with its position, '
            'bookmarks and notes ready to resume on this device.',
        footnote: 'The reader arrives after the library.',
      ),
    );
  }
}
