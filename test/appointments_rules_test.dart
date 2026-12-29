import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:egg_buddy/core/i18n.dart';
import 'package:egg_buddy/features/appointments/booking_rules.dart';
import 'package:egg_buddy/features/appointments/clinic_api.dart';
import 'package:egg_buddy/features/appointments/clinic_time.dart';
import 'package:egg_buddy/features/appointments/models.dart';

/// Tue 5 Jan 2027, 08:00 Bangkok.
final now = fromBangkok(2027, 1, 5, 8);
final tue = DateTime.utc(2027, 1, 5);

final weekdayHours = [
  for (var d = 1; d <= 5; d++) ...const <({int a, int b})>[(a: 540, b: 720), (a: 780, b: 960)].map(
        (p) => WorkingPeriod(weekday: d, startMinute: p.a, endMinute: p.b),
      ),
];

Appointment visit(DateTime start, {AppointmentStatus status = AppointmentStatus.booked, String id = 'a'}) =>
    Appointment(id: id, doctorId: 'd', patientId: 'p', start: start, end: start.add(const Duration(minutes: 15)), status: status);

void main() {
  setUpAll(() => initializeDateFormatting());

  group('time zone', () {
    test('stored in UTC, shown in Bangkok time (UTC+7)', () {
      final t = DateTime.utc(2026, 12, 30, 3, 30);
      expect(fmtTime(t), '10:30');
      expect(bangkokDate(DateTime.utc(2026, 12, 30, 18)), DateTime.utc(2026, 12, 31)); // 01:00 next day
      expect(fromBangkok(2026, 12, 30, 10, 30), t);
    });

    test('Today / Tomorrow wording', () {
      expect(fmtWhen(fromBangkok(2027, 1, 5, 10), now: now), 'Today · 10:00');
      expect(fmtWhen(fromBangkok(2027, 1, 6, 9, 15), now: now), 'Tomorrow · 09:15');
    });
  });

  group('slot generation', () {
    test('working hours are cut into visit-length slots', () {
      final s = generateSlots(hours: weekdayHours, slotMinutes: 15, fromDate: tue, toDate: tue, now: now);
      expect(s.length, 24); // 2 periods × 3 h × 4
      expect(s.first.start, fromBangkok(2027, 1, 5, 9));
      expect(s.last.start, fromBangkok(2027, 1, 5, 15, 45));
      expect(s.last.end, fromBangkok(2027, 1, 5, 16));
      expect(s.any((x) => toBangkok(x.start).hour == 12), isFalse, reason: 'lunch break');
    });

    test('per-doctor visit length', () {
      expect(generateSlots(hours: weekdayHours, slotMinutes: 20, fromDate: tue, toDate: tue, now: now).length, 18);
      expect(generateSlots(hours: weekdayHours, slotMinutes: 30, fromDate: tue, toDate: tue, now: now).length, 12);
    });

    test('a slot that does not fit before the end of the period is left out', () {
      const odd = [WorkingPeriod(weekday: 2, startMinute: 9 * 60, endMinute: 9 * 60 + 50)];
      final s = generateSlots(hours: odd, slotMinutes: 20, fromDate: tue, toDate: tue, now: now);
      expect(s.map((x) => fmtTime(x.start)), ['09:00', '09:20']);
    });

    test('blocked time and bookings are removed (any overlap)', () {
      final busy = [
        Slot(fromBangkok(2027, 1, 5, 10), fromBangkok(2027, 1, 5, 11)), // blocked hour
        Slot(fromBangkok(2027, 1, 5, 13, 10), fromBangkok(2027, 1, 5, 13, 30)), // 20-min booking
      ];
      final s = generateSlots(hours: weekdayHours, slotMinutes: 15, fromDate: tue, toDate: tue, now: now, busy: busy);
      final times = s.map((x) => fmtTime(x.start)).toSet();
      expect(times.containsAll(['09:45', '11:00', '13:30']), isTrue);
      expect(times.intersection({'10:00', '10:15', '10:30', '10:45', '13:00', '13:15'}), isEmpty);
      expect(s.length, 24 - 4 - 2);
    });

    test('no slots in the past', () {
      final late = fromBangkok(2027, 1, 5, 14, 5);
      final s = generateSlots(hours: weekdayHours, slotMinutes: 15, fromDate: tue, toDate: tue, now: late);
      expect(s.first.start, fromBangkok(2027, 1, 5, 14, 15));
    });

    test('days off and the booking window', () {
      final s = generateSlots(
          hours: weekdayHours, slotMinutes: 15, fromDate: tue, toDate: tue.add(const Duration(days: 60)), now: now);
      expect(s.any((x) => toBangkok(x.start).weekday >= 6), isFalse, reason: 'weekend off');
      expect(s.last.start.isBefore(now.add(const Duration(days: 30))), isTrue);
      expect(slotsByDay(s).length, 22); // weekdays in the next 30 days
    });

    test('hours preview: visits per day', () {
      expect(slotsPerDay(weekdayHours, 1, 15), 24);
      expect(slotsPerDay(weekdayHours, 6, 15), 0);
    });

    test('weekly hours must not overlap', () {
      expect(validateHours(weekdayHours), isNull);
      expect(validateHours(const [
        WorkingPeriod(weekday: 1, startMinute: 540, endMinute: 720),
        WorkingPeriod(weekday: 1, startMinute: 700, endMinute: 800),
      ]), isNotNull);
      expect(validateHours(const [WorkingPeriod(weekday: 1, startMinute: 720, endMinute: 540)]), isNotNull);
    });
  });

  group('cancel / reschedule cutoff', () {
    test('2 hours before is the last moment the patient can change it', () {
      final start = fromBangkok(2027, 1, 5, 11);
      final a = visit(start);
      expect(patientCanChange(a, fromBangkok(2027, 1, 5, 8, 59), 120), isTrue);
      expect(patientCanChange(a, fromBangkok(2027, 1, 5, 9), 120), isTrue);
      expect(patientCanChange(a, fromBangkok(2027, 1, 5, 9, 1), 120), isFalse);
      expect(changeDeadline(start, 120), fromBangkok(2027, 1, 5, 9));
    });

    test('the admin setting changes the cutoff', () {
      final a = visit(fromBangkok(2027, 1, 5, 11));
      expect(patientCanChange(a, fromBangkok(2027, 1, 5, 9, 30), 120), isFalse);
      expect(patientCanChange(a, fromBangkok(2027, 1, 5, 9, 30), 60), isTrue);
    });

    test('only active bookings can be changed', () {
      final a = visit(fromBangkok(2027, 1, 9, 11), status: AppointmentStatus.cancelledByDoctor);
      expect(patientCanChange(a, now, 120), isFalse);
    });
  });

  group('my visits', () {
    test('upcoming first, past newest first, next visit for the Home card', () {
      final all = [
        visit(fromBangkok(2027, 1, 9, 9), id: 'later'),
        visit(fromBangkok(2027, 1, 6, 9), id: 'soon'),
        visit(fromBangkok(2027, 1, 2, 9), id: 'old', status: AppointmentStatus.completed),
        visit(fromBangkok(2027, 1, 7, 9), id: 'cancelled', status: AppointmentStatus.cancelledByDoctor),
        visit(fromBangkok(2027, 1, 8, 9), id: 'moved', status: AppointmentStatus.rescheduled),
      ];
      final split = splitAppointments(all, now, unreadCancelled: {'cancelled'});
      expect(split.upcoming.map((a) => a.id), ['soon', 'cancelled', 'later']);
      expect(split.past.map((a) => a.id), ['moved', 'old']);
      expect(splitAppointments(all, now).upcoming.map((a) => a.id), ['soon', 'later']);
      expect(nextVisit(all, now)?.id, 'soon');
    });

    test('reason is at most 200 characters', () {
      expect(validateReason('a' * 200), isNull);
      expect(validateReason('a' * 201), isNotNull);
    });
  });

  test('database errors become friendly messages', () {
    appLanguage = AppLanguage.en;
    expect(ClinicException('SLOT_TAKEN').message, 'Sorry, this time was just booked. Please choose another.');
    expect(ClinicException('CUTOFF_PASSED').message, contains('call the clinic'));
    expect(ClinicException('SOMETHING_NEW').message, 'Something went wrong. Try again.');
  });

  test('short patient names and deleted patients', () {
    final a = Appointment(
        id: 'x', doctorId: 'd', patientId: 'p', start: now, end: now, status: AppointmentStatus.booked, patientName: 'Malee Jaidee');
    expect(a.shortPatientName, 'Malee J.');
    final gone = Appointment(id: 'y', doctorId: 'd', start: now, end: now, status: AppointmentStatus.completed);
    expect(gone.shownPatientName, 'Deleted patient');
    expect(const Doctor(id: 'd', departmentId: 'x', nameTh: 'อนันต์', nameEn: 'Dr. Anan Chaiyaporn').initials, 'AC');
  });
}
