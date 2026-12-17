const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// "12 Mar 2027"
String formatDate(DateTime date) => '${date.day} ${_months[date.month - 1]} ${date.year}';

/// "Mar 2027"
String formatMonthYear(DateTime date) => '${_months[date.month - 1]} ${date.year}';

/// "MAR" — for date badges.
String monthAbbrev(DateTime date) => _months[date.month - 1].toUpperCase();

/// Whole days from today until [date], ignoring time of day. Negative once
/// the date has passed.
int daysFromToday(DateTime date) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  return DateTime(date.year, date.month, date.day).difference(today).inDays;
}

/// "14:05" today, "Mon" within the last week, otherwise "12 Mar".
String formatChatTime(DateTime time) {
  final local = time.toLocal();
  final days = -daysFromToday(local);
  if (days <= 0) {
    return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }
  if (days < 7) {
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return weekdays[local.weekday - 1];
  }
  return '${local.day} ${_months[local.month - 1]}';
}

/// "16 May 2027, 10:30" in Bhutan time (UTC+6, no daylight saving) — flight
/// times are local at Paro, so everyone sees the same clock time.
String formatBhutanTime(DateTime time) {
  final b = time.toUtc().add(const Duration(hours: 6));
  return '${b.day} ${_months[b.month - 1]} ${b.year}, '
      '${b.hour.toString().padLeft(2, '0')}:${b.minute.toString().padLeft(2, '0')}';
}
