import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/tokens.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/section_scaffold.dart';
import '../../library/presentation/widgets/book_cover.dart';
import '../data/statistics_repository.dart';
import '../domain/statistics.dart';
import 'statistics_format.dart';
import 'widgets/journey_slope_chart.dart';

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
      title: 'Statistics',
      child: statistics.when(
        loading: () => const _StatsLoading(),
        error: (error, stackTrace) => _StatsError(onRetry: _retry),
        data: (snapshot) {
          if (!snapshot.hasReadingHistory) {
            return const EmptyState(
              eyebrow: 'LOG / EMPTY',
              title: 'No reading time yet.',
              message: 'Open a book to start counting.',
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
    final padding = wide ? AppSpacing.space24 : AppSpacing.space12;
    final daily = _DailyCard(
      snapshot: snapshot,
      selectedRange: selectedRange,
      onRangeSelected: onRangeSelected,
    );
    final heatmap = _HeatmapCard(snapshot: snapshot);
    final recent = _RecentSessionsCard(snapshot: snapshot);
    final timeOfDay = _TimeOfDayCard(snapshot: snapshot);
    final perBook = _PerBookCard(snapshot: snapshot);

    final journey = Container(
      key: const ValueKey('stats-journey-section'),
      padding: const EdgeInsets.all(AppSpacing.space12),
      decoration: BoxDecoration(
        border: Border.all(
          color: Theme.of(context).colorScheme.outline,
          width: AppBorders.width,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Reading journey',
                  style: AppTypography.meta.copyWith(
                    color: Theme.of(context).colorScheme.onSurface,
                    letterSpacing: 1.4,
                  ),
                ),
              ),
              Text(
                snapshot.range.longLabel,
                style: AppTypography.meta.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.space8),
          JourneySlopeChart(days: snapshot.daily),
        ],
      ),
    );

    Widget bottomPair() {
      return LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= 520) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: recent),
                const SizedBox(width: AppSpacing.space12),
                Expanded(child: timeOfDay),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              recent,
              const SizedBox(height: AppSpacing.space12),
              timeOfDay,
            ],
          );
        },
      );
    }

    return Padding(
      padding: EdgeInsets.all(padding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _HeroStrip(snapshot: snapshot, wide: wide),
          const SizedBox(height: AppSpacing.space16),
          _MetricRow(snapshot: snapshot),
          const SizedBox(height: AppSpacing.space16),
          journey,
          const SizedBox(height: AppSpacing.space16),
          if (wide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      daily,
                      const SizedBox(height: AppSpacing.space16),
                      bottomPair(),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.space16),
                Expanded(
                  flex: 2,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      heatmap,
                      const SizedBox(height: AppSpacing.space16),
                      perBook,
                    ],
                  ),
                ),
              ],
            )
          else ...[
            daily,
            const SizedBox(height: AppSpacing.space12),
            heatmap,
            const SizedBox(height: AppSpacing.space12),
            recent,
            const SizedBox(height: AppSpacing.space12),
            timeOfDay,
            const SizedBox(height: AppSpacing.space12),
            perBook,
          ],
        ],
      ),
    );
  }
}

class _HeroStrip extends StatelessWidget {
  const _HeroStrip({required this.snapshot, required this.wide});

  final StatisticsSnapshot snapshot;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;
    final outline = theme.colorScheme.outline;
    final heroSize = wide ? 68.0 : 46.0;

    final total = Column(
      key: const ValueKey('stats-total-time'),
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Total reading time',
          style: AppTypography.meta.copyWith(color: muted),
        ),
        const SizedBox(height: AppSpacing.space4),
        Text(
          snapshot.range.longLabel,
          style: AppTypography.meta.copyWith(color: muted),
        ),
        const SizedBox(height: AppSpacing.space8),
        Text.rich(
          TextSpan(
            children: _durationSpans(
              snapshot.totalSeconds,
              heroSize,
              foreground,
              muted,
            ),
          ),
          style: AppTypography.displayHero(fontSize: heroSize)
              .copyWith(color: foreground),
        ),
        if (snapshot.totalSeconds > 0 ||
            snapshot.previousPeriodSeconds > 0) ...[
          const SizedBox(height: AppSpacing.space8),
          Text(
            _deltaLabel(snapshot),
            key: const ValueKey('stats-delta'),
            style: AppTypography.small.copyWith(color: muted),
          ),
        ],
      ],
    );

    final streak = Column(
      key: const ValueKey('stats-current-streak'),
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Current streak',
          style: AppTypography.meta.copyWith(color: muted),
        ),
        const SizedBox(height: AppSpacing.space8),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: '${snapshot.currentStreakDays}',
                style: AppTypography.displayHero(fontSize: wide ? 44 : 30)
                    .copyWith(color: foreground),
              ),
              TextSpan(
                text: ' ${snapshot.currentStreakDays == 1 ? 'day' : 'days'}',
                style: AppTypography.small.copyWith(color: muted),
              ),
            ],
          ),
          style: AppTypography.small.copyWith(color: foreground),
        ),
        const SizedBox(height: AppSpacing.space12),
        KeyedSubtree(
          key: const ValueKey('stats-streak-days'),
          child: _StreakStrip(days: snapshot.streakDays),
        ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (wide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: total),
              Container(width: 1, height: 150, color: outline),
              const SizedBox(width: AppSpacing.space24),
              Expanded(child: streak),
            ],
          )
        else ...[
          total,
          const SizedBox(height: AppSpacing.space16),
          streak,
        ],
        const SizedBox(height: AppSpacing.space16),
        Divider(height: 1, color: outline),
      ],
    );
  }

  List<TextSpan> _durationSpans(
    int seconds,
    double heroSize,
    Color foreground,
    Color muted,
  ) {
    final text = formatReadingDuration(seconds);
    final unitStyle = AppTypography.displayHero(fontSize: heroSize * 0.36)
        .copyWith(color: muted, fontWeight: FontWeight.w400, letterSpacing: 0);
    final bigStyle = AppTypography.displayHero(fontSize: heroSize)
        .copyWith(color: foreground);
    final spans = <TextSpan>[];
    final buffer = StringBuffer();
    bool? digits;
    void flush() {
      if (buffer.isEmpty) return;
      final segment = buffer.toString();
      spans.add(
        TextSpan(text: segment, style: digits == true ? bigStyle : unitStyle),
      );
      buffer.clear();
    }

    for (final rune in text.runes) {
      final char = String.fromCharCode(rune);
      final isDigit = RegExp(r'[0-9]').hasMatch(char);
      if (digits != null && isDigit != digits) flush();
      digits = isDigit;
      buffer.write(char);
    }
    flush();
    return spans;
  }

  String _deltaLabel(StatisticsSnapshot snapshot) {
    final delta = snapshot.deltaSeconds;
    if (delta == 0) return '0m vs previous ${snapshot.range.days}d';
    final sign = delta > 0 ? '+' : '-';
    return '$sign${formatReadingDuration(delta.abs())} vs previous '
        '${snapshot.range.days}d';
  }
}

class _StreakStrip extends StatelessWidget {
  const _StreakStrip({required this.days});

  final List<StreakDay> days;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final outline = theme.colorScheme.outline;
    return Semantics(
      label: 'Last 14 days',
      child: Container(
        key: const ValueKey('streak-days'),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var index = 0; index < days.length; index++) ...[
              if (index > 0) const SizedBox(width: 3),
              Container(
                key: ValueKey('streak-day-${days[index].day}'),
                width: 14,
                height: 14,
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  border: Border.all(
                    color: days[index].isToday ? foreground : outline,
                    width: days[index].isToday ? 2 : AppBorders.width,
                  ),
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: days[index].hasReading
                        ? foreground
                        : Colors.transparent,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MetricRow extends StatelessWidget {
  const _MetricRow({required this.snapshot});

  final StatisticsSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final bestDay = snapshot.bestDay;
    final metrics = <Widget>[
      _MetricStat(
        statKey: const ValueKey('stats-session-count'),
        label: 'Sessions',
        value: formatSessionCount(snapshot.sessionCount),
      ),
      _MetricStat(
        statKey: const ValueKey('stats-average-session'),
        label: 'Avg. session',
        value: formatReadingDuration(snapshot.averageSessionSeconds),
      ),
      _MetricStat(
        statKey: const ValueKey('stats-best-day'),
        label: 'Best day',
        value: bestDay == null
            ? 'None'
            : formatStatisticsDate(bestDay.day.toLocalDateTime()),
        detail: bestDay == null
            ? null
            : formatReadingDuration(bestDay.durationSeconds),
      ),
      _MetricStat(
        statKey: const ValueKey('stats-longest-streak'),
        label: 'Longest streak',
        value: formatDayCount(snapshot.longestStreakDays),
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 620 ? 4 : 2;
        const spacing = AppSpacing.space12;
        final width =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final metric in metrics) SizedBox(width: width, child: metric),
          ],
        );
      },
    );
  }
}

class _MetricStat extends StatelessWidget {
  const _MetricStat({
    required this.statKey,
    required this.label,
    required this.value,
    this.detail,
  });

  final Key statKey;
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
      key: statKey,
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
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.meta.copyWith(color: muted),
          ),
          const SizedBox(height: AppSpacing.space4),
          SizedBox(
            height: 24,
            width: double.infinity,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                maxLines: 1,
                style: AppTypography.h3.copyWith(color: foreground),
              ),
            ),
          ),
          const SizedBox(height: 2),
          SizedBox(
            height: 18,
            width: double.infinity,
            child: detail == null
                ? null
                : Text(
                    detail!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.small.copyWith(color: muted),
                  ),
          ),
        ],
      ),
    );
  }
}

class _DailyCard extends StatelessWidget {
  const _DailyCard({
    required this.snapshot,
    required this.selectedRange,
    required this.onRangeSelected,
  });

  final StatisticsSnapshot snapshot;
  final StatisticsRange selectedRange;
  final ValueChanged<StatisticsRange> onRangeSelected;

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
          const SizedBox(height: AppSpacing.space12),
          Align(
            alignment: Alignment.centerLeft,
            child: _RangeSelector(
              selectedRange: selectedRange,
              onSelected: onRangeSelected,
            ),
          ),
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
    final theme = Theme.of(context);
    final outline = theme.colorScheme.outline;
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: outline, width: AppBorders.width),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var index = 0; index < StatisticsRange.values.length; index++)
            _RangeSegment(
              range: StatisticsRange.values[index],
              selected: StatisticsRange.values[index] == selectedRange,
              showLeadingBorder: index > 0,
              onTap: () => onSelected(StatisticsRange.values[index]),
            ),
        ],
      ),
    );
  }
}

class _RangeSegment extends StatelessWidget {
  const _RangeSegment({
    required this.range,
    required this.selected,
    required this.showLeadingBorder,
    required this.onTap,
  });

  final StatisticsRange range;
  final bool selected;
  final bool showLeadingBorder;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;
    final outline = theme.colorScheme.outline;
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      label: range.longLabel,
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: selected ? foreground : Colors.transparent,
        child: InkWell(
          key: ValueKey('stats-range-${range.days}'),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minWidth: 56, minHeight: 48),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              border: Border(
                left: BorderSide(
                  color: showLeadingBorder ? outline : Colors.transparent,
                  width: showLeadingBorder ? AppBorders.width : 0,
                ),
              ),
            ),
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.space12),
            child: Text(
              range.shortLabel,
              style: AppTypography.small.copyWith(
                color: selected ? theme.scaffoldBackgroundColor : muted,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HeatmapCard extends StatelessWidget {
  const _HeatmapCard({required this.snapshot});

  final StatisticsSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;
    final outline = theme.colorScheme.outline;
    final cells = snapshot.heatmap;
    final activeDays = cells.where((cell) => cell.level > 0).length;

    Color colorFor(int level) {
      return switch (level) {
        0 => AppColors.lineDark,
        1 => foreground.withValues(alpha: 0.20),
        2 => foreground.withValues(alpha: 0.38),
        3 => foreground.withValues(alpha: 0.62),
        _ => foreground,
      };
    }

    final grid = cells.length == 112
        ? Column(
            children: [
              for (var row = 0; row < 7; row++) ...[
                if (row > 0) const SizedBox(height: 2),
                Row(
                  children: [
                    for (var column = 0; column < 16; column++) ...[
                      if (column > 0) const SizedBox(width: 2),
                      Expanded(
                        child: AspectRatio(
                          aspectRatio: 1,
                          child: Container(
                            key: ValueKey(
                              'heatmap-cell-${cells[column * 7 + row].day}',
                            ),
                            color: colorFor(cells[column * 7 + row].level),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ],
          )
        : const SizedBox.shrink();

    return Container(
      key: const ValueKey('stats-heatmap-section'),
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
                  'Reading days',
                  style: AppTypography.h3.copyWith(color: foreground),
                ),
              ),
              const SizedBox(width: AppSpacing.space8),
              Text(
                '16 weeks',
                style: AppTypography.meta.copyWith(color: muted),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.space12),
          Semantics(
            label: 'Reading days heatmap, $activeDays active days in 16 weeks',
            child: grid,
          ),
          const SizedBox(height: AppSpacing.space8),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Text('Less', style: AppTypography.micro.copyWith(color: muted)),
              const SizedBox(width: AppSpacing.space4),
              for (var level = 0; level <= 4; level++) ...[
                Container(width: 9, height: 9, color: colorFor(level)),
                if (level < 4) const SizedBox(width: 2),
              ],
              const SizedBox(width: AppSpacing.space4),
              Text('More', style: AppTypography.micro.copyWith(color: muted)),
            ],
          ),
        ],
      ),
    );
  }
}

class _RecentSessionsCard extends StatelessWidget {
  const _RecentSessionsCard({required this.snapshot});

  static const int _visibleSessions = 4;

  final StatisticsSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;
    final outline = theme.colorScheme.outline;
    final sessions = snapshot.recentSessions
        .take(_visibleSessions)
        .toList(growable: false);

    return Container(
      key: const ValueKey('stats-recent-sessions'),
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
                  'Recent sessions',
                  style: AppTypography.h3.copyWith(color: foreground),
                ),
              ),
              Text('Latest', style: AppTypography.meta.copyWith(color: muted)),
            ],
          ),
          const SizedBox(height: AppSpacing.space12),
          if (sessions.isEmpty)
            Text(
              'No sessions recorded.',
              style: AppTypography.small.copyWith(color: muted),
            )
          else
            for (var index = 0; index < sessions.length; index++) ...[
              if (index > 0) const SizedBox(height: AppSpacing.space12),
              _RecentSessionRow(session: sessions[index]),
            ],
        ],
      ),
    );
  }
}

class _RecentSessionRow extends StatelessWidget {
  const _RecentSessionRow({required this.session});

  final RecentReadingSession session;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;

    return Row(
      key: ValueKey('stats-recent-session-${session.id}'),
      children: [
        SizedBox(
          width: 28,
          height: 42,
          child: BookCover(
            title: session.title,
            author: null,
            coverPath: session.coverPath,
            seed: session.bookId,
          ),
        ),
        const SizedBox(width: AppSpacing.space12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                session.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.bookTitle.copyWith(
                  fontSize: 14,
                  color: foreground,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                formatShortDate(session.startedAt.toLocal()),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.meta.copyWith(color: muted),
              ),
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.space8),
        Text(
          formatReadingDuration(session.durationSeconds),
          style: AppTypography.small.copyWith(color: foreground),
        ),
      ],
    );
  }
}

class _TimeOfDayCard extends StatelessWidget {
  const _TimeOfDayCard({required this.snapshot});

  final StatisticsSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;
    final outline = theme.colorScheme.outline;

    return Container(
      key: const ValueKey('stats-time-of-day'),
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
                  'Time of day',
                  style: AppTypography.h3.copyWith(color: foreground),
                ),
              ),
              Text(
                snapshot.range.longLabel,
                style: AppTypography.meta.copyWith(color: muted),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.space12),
          for (final bucket in snapshot.timeOfDay) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${bucket.label} ${bucket.rangeLabel}',
                    style: AppTypography.small.copyWith(color: foreground),
                  ),
                ),
                Text(
                  '${(bucket.share * 100).round()}%',
                  key: ValueKey(
                    'stats-time-of-day-${bucket.label.toLowerCase()}',
                  ),
                  style: AppTypography.small.copyWith(color: muted),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.space4),
            LayoutBuilder(
              builder: (context, constraints) {
                final width =
                    constraints.maxWidth * bucket.share.clamp(0.0, 1.0);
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
                          child: ColoredBox(color: foreground),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: AppSpacing.space8),
          ],
        ],
      ),
    );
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

    return Row(
      key: ValueKey('stats-book-row-${book.bookId}'),
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          flex: 5,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                book.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.bookTitle.copyWith(
                  fontSize: 15,
                  color: foreground,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                formatSessionCount(book.sessionCount),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.micro.copyWith(color: muted),
              ),
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.space8),
        Expanded(
          flex: 4,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth * ratio;
              return SizedBox(
                height: 3,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(color: outline),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: SizedBox(
                        width: width.isFinite ? width : 0,
                        height: 3,
                        child: ColoredBox(color: foreground),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        const SizedBox(width: AppSpacing.space8),
        Text(
          formatReadingDuration(book.durationSeconds),
          style: AppTypography.small.copyWith(color: foreground),
        ),
      ],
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
          child: Stack(
            fit: StackFit.expand,
            children: [
              Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (var index = 0; index < 4; index++)
                    Divider(height: 1, color: outline.withValues(alpha: 0.35)),
                ],
              ),
              Row(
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
    return math.max(baseline, proportional);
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
