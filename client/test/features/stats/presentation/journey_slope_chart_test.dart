import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wise/design/theme.dart';
import 'package:wise/features/stats/domain/statistics.dart';
import 'package:wise/features/stats/presentation/widgets/journey_slope_chart.dart';

List<DailyStat> _days(List<int> durations) {
  final start = CalendarDay(2026, 12, 4).addDays(-(durations.length - 1));
  return [
    for (var index = 0; index < durations.length; index++)
      DailyStat(
        day: start.addDays(index),
        durationSeconds: durations[index],
        sessionCount: durations[index] > 0 ? 1 : 0,
      ),
  ];
}

void main() {
  test('all-zero range stays flat on the baseline', () {
    final days = _days(List<int>.filled(30, 0));
    final levels = JourneySlopeChart.computeJourneyLevels(days);
    expect(levels, hasLength(30));
    expect(levels.every((level) => level == 0), isTrue);
    expect(levels.every((level) => level.isFinite), isTrue);
  });

  test('active days climb and zero days slip gently within bounds', () {
    final days = _days([0, 600, 1200, 0, 300, 0, 0, 900, 0]);
    final levels = JourneySlopeChart.computeJourneyLevels(days);
    for (var index = 0; index < days.length; index++) {
      expect(levels[index], inInclusiveRange(0.0, 1.0));
      if (index == 0) continue;
      if (days[index].durationSeconds > 0) {
        expect(levels[index], greaterThanOrEqualTo(levels[index - 1]));
      } else if (levels[index - 1] > 0) {
        expect(levels[index], lessThan(levels[index - 1]));
        expect(levels[index - 1] - levels[index], lessThanOrEqualTo(0.05));
      }
    }
  });

  testWidgets(
    'renders 7, 30 and 90 day ranges without overflow and exposes summary',
    (tester) async {
      final semantics = tester.ensureSemantics();
      for (final length in [7, 30, 90]) {
        final days = _days([
          for (var i = 0; i < length; i++) i.isEven ? 0 : 600,
        ]);
        final chart = JourneySlopeChart(days: days, height: 96);
        expect(chart.summaryLabel, contains('Reading journey:'));
        expect(chart.levels, hasLength(length));

        tester.view.physicalSize = Size(length == 90 ? 360 : 800, 600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark,
            home: Scaffold(
              body: Padding(padding: const EdgeInsets.all(12), child: chart),
            ),
          ),
        );
        expect(
          find.bySemanticsLabel(RegExp(r'^Reading journey:')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      }
      semantics.dispose();
    },
  );
}
