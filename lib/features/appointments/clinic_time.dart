import 'package:intl/intl.dart';

import '../../core/i18n.dart';

/// Clinic times are stored in UTC and always shown in Bangkok time
/// (UTC+7, no daylight saving), whatever time zone the phone is set to.
const bangkokOffset = Duration(hours: 7);

/// The Bangkok wall-clock time of [t]. The result's fields (year … minute)
/// read as Bangkok time; only use it for display and day grouping.
DateTime toBangkok(DateTime t) => t.toUtc().add(bangkokOffset);

/// The UTC instant of a Bangkok wall-clock time.
DateTime fromBangkok(int year, int month, int day, [int hour = 0, int minute = 0]) =>
    DateTime.utc(year, month, day, hour, minute).subtract(bangkokOffset);

/// Midnight (Bangkok) of the Bangkok day that [t] falls on, as a UTC instant.
DateTime bangkokDayStart(DateTime t) {
  final b = toBangkok(t);
  return fromBangkok(b.year, b.month, b.day);
}

/// Bangkok calendar date of [t] (time fields zero, UTC so no DST surprises).
DateTime bangkokDate(DateTime t) {
  final b = toBangkok(t);
  return DateTime.utc(b.year, b.month, b.day);
}

String _locale() => appLanguage.code;

/// 10:30
String fmtTime(DateTime t) => DateFormat('HH:mm', _locale()).format(toBangkok(t));

/// Wed 30 Dec
String fmtDay(DateTime t) => DateFormat('EEE d MMM', _locale()).format(toBangkok(t));

/// Wed 30 Dec 2026
String fmtDayYear(DateTime t) => DateFormat('EEE d MMM y', _locale()).format(toBangkok(t));

/// Wed 30 Dec · 10:30, or "Today · 10:30" / "Tomorrow · 10:30".
String fmtWhen(DateTime t, {DateTime? now}) {
  final day = bangkokDate(t);
  final today = bangkokDate(now ?? DateTime.now());
  final diff = day.difference(today).inDays;
  final dayText = switch (diff) {
    0 => tr('Today'),
    1 => tr('Tomorrow'),
    _ => fmtDay(t),
  };
  return '$dayText · ${fmtTime(t)}';
}

/// "in 3 days", "in 2 hours", "in 15 minutes".
String fmtCountdown(DateTime t, {DateTime? now}) {
  final d = t.difference(now ?? DateTime.now());
  if (d.isNegative) return tr('now');
  if (d.inDays >= 1) {
    final n = bangkokDate(t).difference(bangkokDate(now ?? DateTime.now())).inDays;
    return n == 1 ? tr('in 1 day') : tr('in {n} days', {'n': n});
  }
  if (d.inHours >= 1) return d.inHours == 1 ? tr('in 1 hour') : tr('in {n} hours', {'n': d.inHours});
  return tr('in {n} minutes', {'n': d.inMinutes.clamp(1, 59)});
}

/// "09:00" ↔ minutes after midnight (working hours are clinic local times).
int parseClock(String hhmm) {
  final p = hhmm.split(':');
  return int.parse(p[0]) * 60 + int.parse(p[1]);
}

String clock(int minutes) =>
    '${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}';
