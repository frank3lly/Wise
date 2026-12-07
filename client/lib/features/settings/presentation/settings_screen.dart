import 'package:material_ui/material_ui.dart';

import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/section_scaffold.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const SectionScaffold(
      index: '04',
      title: 'Settings',
      description:
          'Device, reading and sync preferences live here. The defaults '
          'stay out of the way.',
      child: EmptyState(
        eyebrow: 'PANEL / EMPTY',
        title: 'Defaults for now.',
        message:
            'Reading surface, type size, storage and sync preferences will '
            'appear here as the application grows.',
        footnote: 'Sync arrives late; reading never waits for it.',
      ),
    );
  }
}
