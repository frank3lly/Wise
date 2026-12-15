import 'package:material_ui/material_ui.dart';

import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/section_scaffold.dart';

class StatsScreen extends StatelessWidget {
  const StatsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const SectionScaffold(
      index: '03',
      title: 'Statistics',
      description: 'Reading time, counted honestly and kept on this device.',
      child: EmptyState(
        eyebrow: 'LOG / EMPTY',
        title: 'No reading time yet.',
        message:
            'Daily totals, streaks and per-book time will be built from the '
            'reading sessions recorded while a book is open.',
        footnote: 'Sessions are recorded by the reader.',
      ),
    );
  }
}
