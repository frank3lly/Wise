const List<String> _weekdayNames = [
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun',
];

const List<String> _monthNames = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// Formats a whole-second reading duration for summary cards and labels.
String formatReadingDuration(int seconds) {
  if (seconds <= 0) return '0m';
  if (seconds < 60) return '<1m';
  final totalMinutes = seconds ~/ 60;
  final hours = totalMinutes ~/ 60;
  final minutes = totalMinutes % 60;
  if (hours == 0) return '${minutes}m';
  if (minutes == 0) return '${hours}h';
  return '${hours}h ${minutes}m';
}

/// Formats a day count with singular and plural labels.
String formatDayCount(int days) {
  return days == 1 ? '1 day' : '$days days';
}

/// Formats a session count with singular and plural labels.
String formatSessionCount(int sessions) {
  return sessions == 1 ? '1 session' : '$sessions sessions';
}

/// Formats a local calendar date as a readable short weekday and date.
String formatStatisticsDate(DateTime date) {
  final local = date.toLocal();
  final weekday =
      _weekdayNames[DateTime(local.year, local.month, local.day).weekday - 1];
  return '$weekday, ${local.day} ${_monthNames[local.month - 1]}';
}

/// Formats a local calendar date as a compact day and month label.
String formatShortDate(DateTime date) {
  final local = date.toLocal();
  return '${local.day} ${_monthNames[local.month - 1]}';
}
