import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/tokens.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/section_scaffold.dart';
import '../data/statistics_repository.dart';
import '../domain/statistics.dart';
import 'statistics_format.dart';

class StatsScreen extends ConsumerStatefulWidget {
  const StatsScreen({super.key});

  @override
  ConsumerState<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends ConsumerState<StatsScreen> {
  StatisticsRange _range = StatisticsRange.defaultRange;

  void _selectRange(StatisticsRange range) {
    if (_range == range) return;
    setState(() => _range = range);
  }

  void _retry() {
    ref.invalidate(statisticsProvider(_range));
  }

  @override
  Widget build(BuildContext context) {
    final statistics = ref.watch(statisticsProvider(_range));

    return SectionScaffold(
      index: '03',
      title: 'Statistics',
      description:
          'Reading time is counted on this device. It starts when a book is '
          'open and pauses when you are idle or away.',
      child: statistics.when(
        loading: () => const _StatsLoading(),
        error: (error, stackTrace) => _StatsError(onRetry: _retry),
        data: (snapshot) {
          if (!snapshot.hasReadingHistory) {
            return const EmptyState(
              eyebrow: 'LOG / EMPTY',
              title: 'No reading time yet.',
              message:
                  'Reading sessions are recorded while a book is open and '
                  'stay on this device. Open a book to start counting.',
              footnote: 'Sessions stay local and need no server.',
            );
          }
          return _Dashboard(
            snapshot: snapshot,
            selectedRange: _range,
            onRangeSelected: _selectRange,
          );
        },
      ),
    );
  }
}

class _Dashboard extends StatelessWidget {
  const _Dashboard({
    required this.snapshot,
    required this.selectedRange,
    required this.onRangeSelected,
  });

  final StatisticsSnapshot snapshot;
  final StatisticsRange selectedRange;
  final ValueChanged<StatisticsRange> onRangeSelected;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= AppBreakpoints.medium;
    return Padding(
      padding: EdgeInsets.all(wide ? AppSpacing.space24 : AppSpacing.space16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _RangeSelector(
            selectedRange: selectedRange,
            onSelected: onRangeSelected,
          ),
          const SizedBox(height: AppSpacing.space16),
          _MetricsGrid(snapshot: snapshot, wide: wide),
          const SizedBox(height: AppSpacing.space16),
          _DailyCard(snapshot: snapshot),
          const SizedBox(height: AppSpacing.space16),
          _PerBookCard(snapshot: snapshot),
        ],
      ),
    );
  }
}

class _RangeSelector extends StatelessWidget {
  const _RangeSelector({required this.selectedRange, required this.onSelected});

  final StatisticsRange selectedRange;
  final ValueChanged<StatisticsRange> onSelected;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppSpacing.space8,
      runSpacing: AppSpacing.space8,
      children: [
        for (final range in StatisticsRange.values)
          _RangeButton(
            range: range,
            selected: range == selectedRange,
            onPressed: () => onSelected(range),
          ),
      ],
    );
  }
}

class _RangeButton extends StatelessWidget {
  const _RangeButton({
    required this.range,
    required this.selected,
    required this.onPressed,
  });

  final StatisticsRange range;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final outline = theme.colorScheme.outline;
    return Semantics(
      button: true,
      selected: selected,
      label: range.longLabel,
      child: OutlinedButton(
        key: ValueKey('stats-range-${range.days}'),
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: foreground,
          backgroundColor: selected
              ? foreground.withValues(alpha: 0.16)
              : Colors.transparent,
          side: BorderSide(
            color: selected ? foreground : outline,
            width: AppBorders.width,
          ),
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(AppRadii.none)),
          ),
          minimumSize: const Size(64, 48),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.space16),
          textStyle: AppTypography.small,
        ),
        child: Text(range.shortLabel),
      ),
    );
  }
}

class _MetricsGrid extends StatelessWidget {
  const _MetricsGrid({required this.snapshot, required this.wide});

  final StatisticsSnapshot snapshot;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final bestDay = snapshot.bestDay;
    final cards = <Widget>[
      _MetricCard(
        cardKey: const ValueKey('stats-total-time'),
        label: 'Total reading time',
        value: formatReadingDuration(snapshot.totalSeconds),
        detail: snapshot.range.longLabel,
      ),
      _MetricCard(
        cardKey: const ValueKey('stats-session-count'),
        label: 'Sessions',
        value: formatSessionCount(snapshot.sessionCount),
      ),
      _MetricCard(
        cardKey: const ValueKey('stats-average-session'),
        label: 'Avg. session',
        value: formatReadingDuration(snapshot.averageSessionSeconds),
      ),
      _MetricCard(
        cardKey: const ValueKey('stats-best-day'),
        label: 'Best day',
        value: bestDay == null
            ? 'None'
            : formatStatisticsDate(bestDay.day.toLocalDateTime()),
        detail: bestDay == null
            ? null
            : formatReadingDuration(bestDay.durationSeconds),
      ),
      _MetricCard(
        cardKey: const ValueKey('stats-current-streak'),
        label: 'Current streak',
        value: formatDayCount(snapshot.currentStreakDays),
        detail: 'Across all reading history',
      ),
      _MetricCard(
        cardKey: const ValueKey('stats-longest-streak'),
        label: 'Longest streak',
        value: formatDayCount(snapshot.longestStreakDays),
        detail: 'Across all reading history',
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        const spacing = AppSpacing.space12;
        final columns = wide ? 2 : 1;
        final available = constraints.maxWidth;
        final cardWidth = columns == 1
            ? available
            : ((available - spacing) / 2).clamp(0.0, available);
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final card in cards) SizedBox(width: cardWidth, child: card),
          ],
        );
      },
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.cardKey,
    required this.label,
    required this.value,
    this.detail,
  });

  final Key cardKey;
  final String label;
  final String value;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;
    final outline = theme.colorScheme.outline;
    return Container(
      key: cardKey,
      padding: const EdgeInsets.all(AppSpacing.space12),
      decoration: BoxDecoration(
        border: Border.all(color: outline, width: AppBorders.width),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: AppTypography.meta.copyWith(
              color: muted,
              letterSpacing: AppTypography.meta.letterSpacing,
            ),
          ),
          const SizedBox(height: AppSpacing.space8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: AppTypography.h2.copyWith(color: foreground),
            ),
          ),
          if (detail != null) ...[
            const SizedBox(height: AppSpacing.space4),
            Text(
              detail!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.small.copyWith(color: muted),
            ),
          ],
        ],
      ),
    );
  }
}

class _DailyCard extends StatelessWidget {
  const _DailyCard({required this.snapshot});

  final StatisticsSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final foreground = theme.colorScheme.onSurface;
    final outline = theme.colorScheme.outline;
    return Container(
      key: const ValueKey('stats-daily-section'),
      padding: const EdgeInsets.all(AppSpacing.space12),
      decoration: BoxDecoration(
        border: Border.all(color: outline, width: AppBorders.width),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Daily reading',
                  style: AppTypography.h3.copyWith(color: foreground),
                ),
              ),
              const SizedBox(width: AppSpacing.space8),
              Text(
                snapshot.range.longLabel,
                style: AppTypography.meta.copyWith(color: muted),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.space12),
          if (snapshot.totalSeconds == 0) ...[
            Text(
              'No reading time in this range.',
              key: const ValueKey('stats-daily-empty'),
              style: AppTypography.body.copyWith(color: muted),
            ),
            const SizedBox(height: AppSpacing.space12),
          ],
          StatsBarChart(days: snapshot.daily),
        ],
      ),
    );
  }
}

/// Daily reading bar chart with accessible bars for every day in a range.
class StatsBarChart extends StatelessWidget {
  const StatsBarChart({
    super.key,
    required this.days,
    this.barAreaHeight = 140,
  });

  final List<DailyStat> days;
  final double barAreaHeight;

  /// Every calendar day in chart order, exposed for tests.
  List<CalendarDay> get dates => [for (final day in days) day.day];

  /// Every day duration in chart order, exposed for tests.
  List<int> get values => [for (final day in days) day.durationSeconds];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final outline = theme.colorScheme.outline;
    final muted = theme.colorScheme.onSurfaceVariant;
    var maxDuration = 0;
    for (final day in days) {
      if (day.durationSeconds > maxDuration) maxDuration = day.durationSeconds;
    }
    final gap = days.length > 30 ? 0.5 : 1.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: barAreaHeight,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final stat in days)
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: gap),
                    child: Semantics(
                      label:
                          '${formatStatisticsDate(stat.day.toLocalDateTime())}: '
                          '${stat.durationSeconds > 0 ? formatReadingDuration(stat.durationSeconds) : 'no reading'}',
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(
                            key: ValueKey('stats-bar-${stat.day}'),
                            height: _barHeight(
                              stat.durationSeconds,
                              maxDuration,
                              barAreaHeight,
                            ),
                            color: stat.durationSeconds > 0
                                ? foreground
                                : outline,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (days.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.space8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                formatShortDate(days.first.day.toLocalDateTime()),
                key: const ValueKey('stats-chart-start'),
                style: AppTypography.meta.copyWith(color: muted),
              ),
              Text(
                formatShortDate(days.last.day.toLocalDateTime()),
                key: const ValueKey('stats-chart-end'),
                style: AppTypography.meta.copyWith(color: muted),
              ),
            ],
          ),
        ],
      ],
    );
  }

  double _barHeight(int durationSeconds, int maxDuration, double maxHeight) {
    const baseline = 2.0;
    if (durationSeconds <= 0 || maxDuration <= 0) return baseline;
    final proportional = maxHeight * (durationSeconds / maxDuration);
    return proportional < baseline ? baseline : proportional;
  }
}

class _PerBookCard extends StatelessWidget {
  const _PerBookCard({required this.snapshot});

  final StatisticsSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final foreground = theme.colorScheme.onSurface;
    final outline = theme.colorScheme.outline;
    var maxDuration = 0;
    for (final book in snapshot.books) {
      if (book.durationSeconds > maxDuration) {
        maxDuration = book.durationSeconds;
      }
    }
    return Container(
      key: const ValueKey('stats-per-book-section'),
      padding: const EdgeInsets.all(AppSpacing.space12),
      decoration: BoxDecoration(
        border: Border.all(color: outline, width: AppBorders.width),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Per book',
                  style: AppTypography.h3.copyWith(color: foreground),
                ),
              ),
              const SizedBox(width: AppSpacing.space8),
              Text(
                snapshot.range.longLabel,
                style: AppTypography.meta.copyWith(color: muted),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.space12),
          if (snapshot.books.isEmpty)
            Text(
              'No books recorded in this range.',
              key: const ValueKey('stats-per-book-empty'),
              style: AppTypography.body.copyWith(color: muted),
            )
          else
            for (var index = 0; index < snapshot.books.length; index++) ...[
              if (index > 0) const SizedBox(height: AppSpacing.space12),
              _BookRow(book: snapshot.books[index], maxDuration: maxDuration),
            ],
        ],
      ),
    );
  }
}

class _BookRow extends StatelessWidget {
  const _BookRow({required this.book, required this.maxDuration});

  final BookStat book;
  final int maxDuration;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;
    final outline = theme.colorScheme.outline;
    final ratio = maxDuration <= 0
        ? 0.0
        : (book.durationSeconds / maxDuration).clamp(0.0, 1.0);

    return Column(
      key: ValueKey('stats-book-row-${book.bookId}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                book.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.bookTitle.copyWith(color: foreground),
              ),
            ),
            const SizedBox(width: AppSpacing.space8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  formatReadingDuration(book.durationSeconds),
                  style: AppTypography.small.copyWith(color: foreground),
                ),
                const SizedBox(height: AppSpacing.space4),
                Text(
                  formatSessionCount(book.sessionCount),
                  style: AppTypography.meta.copyWith(color: muted),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.space8),
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth * ratio;
            return SizedBox(
              height: 4,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(color: outline),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: SizedBox(
                      width: width.isFinite ? width : 0,
                      height: 4,
                      child: const ColoredBox(color: AppColors.muted),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

class _StatsLoading extends StatelessWidget {
  const _StatsLoading();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      height: 320,
      child: Center(
        key: ValueKey('stats-loading'),
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(strokeWidth: 1.5),
        ),
      ),
    );
  }
}

class _StatsError extends StatelessWidget {
  const _StatsError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.space24),
      child: Column(
        key: const ValueKey('stats-error'),
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Statistics could not be loaded.',
            style: AppTypography.h2.copyWith(color: foreground),
          ),
          const SizedBox(height: AppSpacing.space8),
          Text(
            'The local reading sessions could not be read. Try again.',
            style: AppTypography.body.copyWith(color: muted),
          ),
          const SizedBox(height: AppSpacing.space24),
          OutlinedButton(
            key: const ValueKey('stats-retry'),
            onPressed: onRetry,
            style: OutlinedButton.styleFrom(
              foregroundColor: foreground,
              side: BorderSide(color: theme.colorScheme.outline),
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.all(Radius.circular(AppRadii.none)),
              ),
              minimumSize: const Size(48, 48),
              textStyle: AppTypography.small,
            ),
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}
