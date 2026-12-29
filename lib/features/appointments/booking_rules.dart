import '../../core/i18n.dart';
import 'clinic_time.dart';
import 'models.dart';

/// Pure booking rules, shared by the screens and unit-tested in
/// test/appointments_rules_test.dart. The database applies the same rules
/// again (supabase/migrations), so a phone with a wrong clock or an old app
/// version can never book a time that isn't free.

/// Free times for one doctor between two Bangkok dates (inclusive):
/// working hours, cut into [slotMinutes] pieces, minus [busy] ranges
/// (blocked time and active bookings), minus times at or before [now],
/// and only up to [windowDays] days ahead.
List<Slot> generateSlots({
  required List<WorkingPeriod> hours,
  required int slotMinutes,
  required DateTime fromDate,
  required DateTime toDate,
  required DateTime now,
  List<Slot> busy = const [],
  int windowDays = 30,
}) {
  final out = <Slot>[];
  final len = Duration(minutes: slotMinutes);
  final limit = now.add(Duration(days: windowDays));
  for (var d = DateTime.utc(fromDate.year, fromDate.month, fromDate.day);
      !d.isAfter(DateTime.utc(toDate.year, toDate.month, toDate.day));
      d = d.add(const Duration(days: 1))) {
    final periods = hours.where((h) => h.weekday == d.weekday).toList()
      ..sort((a, b) => a.startMinute.compareTo(b.startMinute));
    for (final p in periods) {
      for (var m = p.startMinute; m + slotMinutes <= p.endMinute; m += slotMinutes) {
        final start = fromBangkok(d.year, d.month, d.day, m ~/ 60, m % 60);
        final slot = Slot(start, start.add(len));
        if (!start.isAfter(now) || !start.isBefore(limit)) continue;
        if (busy.any((b) => overlaps(b, slot))) continue;
        if (out.isNotEmpty && out.last.start == start) continue; // overlapping periods
        out.add(slot);
      }
    }
  }
  return out;
}

bool overlaps(Slot a, Slot b) => a.start.isBefore(b.end) && b.start.isBefore(a.end);

/// How many visits fit in one day of [hours] (the doctor's Hours preview).
int slotsPerDay(List<WorkingPeriod> hours, int weekday, int slotMinutes) => hours
    .where((h) => h.weekday == weekday)
    .fold(0, (n, h) => n + ((h.endMinute - h.startMinute) ~/ slotMinutes).clamp(0, 1 << 20));

/// The last moment a patient can still cancel or reschedule themself.
DateTime changeDeadline(DateTime start, int cutoffMinutes) =>
    start.subtract(Duration(minutes: cutoffMinutes));

/// Can the patient still change [a] in the app? After the cutoff the app
/// shows "please call the clinic" instead.
bool patientCanChange(Appointment a, DateTime now, int cutoffMinutes) =>
    a.isActive && !now.isAfter(changeDeadline(a.start, cutoffMinutes));

/// Weekly hours must not overlap, start before they end, and fit in a day.
String? validateHours(List<WorkingPeriod> hours) {
  for (final h in hours) {
    if (h.startMinute >= h.endMinute) return tr('Each period must end after it starts.');
    if (h.startMinute < 0 || h.endMinute > 24 * 60) return tr('Times must be within one day.');
  }
  for (var w = 1; w <= 7; w++) {
    final day = hours.where((h) => h.weekday == w).toList()
      ..sort((a, b) => a.startMinute.compareTo(b.startMinute));
    for (var i = 1; i < day.length; i++) {
      if (day[i].startMinute < day[i - 1].endMinute) return tr('Two periods on the same day overlap.');
    }
  }
  return null;
}

/// Slots grouped by Bangkok date, in order.
Map<DateTime, List<Slot>> slotsByDay(Iterable<Slot> slots) {
  final out = <DateTime, List<Slot>>{};
  for (final s in slots) {
    (out[bangkokDate(s.start)] ??= []).add(s);
  }
  return out;
}

/// The reason field: optional, at most 200 characters.
const maxReasonLength = 200;

String? validateReason(String? v) =>
    (v ?? '').trim().length > maxReasonLength ? tr('Please keep it to 200 characters.') : null;

/// Patient's upcoming active visits (soonest first) and everything else
/// (newest first). Visits the doctor cancelled stay in "upcoming" while
/// their notice is unread ([unreadCancelled]), so the patient sees the
/// new times offered.
({List<Appointment> upcoming, List<Appointment> past}) splitAppointments(
    List<Appointment> all, DateTime now, {Set<String> unreadCancelled = const {}}) {
  final upcoming = all
      .where((a) => a.end.isAfter(now) &&
          (a.isActive || (a.status == AppointmentStatus.cancelledByDoctor && unreadCancelled.contains(a.id))))
      .toList()
    ..sort((a, b) => a.start.compareTo(b.start));
  final past = all.where((a) => !upcoming.contains(a)).toList()
    ..sort((a, b) => b.start.compareTo(a.start));
  return (upcoming: upcoming, past: past);
}

/// The next active visit, if any.
Appointment? nextVisit(List<Appointment> all, DateTime now) {
  final active = all.where((a) => a.isActive && a.end.isAfter(now)).toList()
    ..sort((a, b) => a.start.compareTo(b.start));
  return active.isEmpty ? null : active.first;
}
