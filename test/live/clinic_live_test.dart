// Runs the app's real Supabase code against a local clinic database.
// Skipped unless CLINIC_LIVE_URL and CLINIC_LIVE_KEY are set, e.g. after
// `supabase start && supabase db reset` (see docs/appointments/TESTING.md):
//   CLINIC_LIVE_URL=http://127.0.0.1:54321 CLINIC_LIVE_KEY=<anon key> flutter test test/live
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import 'package:egg_buddy/features/appointments/clinic_api.dart';
import 'package:egg_buddy/features/appointments/clinic_time.dart';
import 'package:egg_buddy/features/appointments/models.dart';

void main() {
  final url = Platform.environment['CLINIC_LIVE_URL'];
  final key = Platform.environment['CLINIC_LIVE_KEY'];
  final skip = url == null || key == null ? 'set CLINIC_LIVE_URL and CLINIC_LIVE_KEY' : null;

  SupabaseClinicApi client() => SupabaseClinicApi(sb.SupabaseClient(url!, key!,
      authOptions: const sb.AuthClientOptions(authFlowType: sb.AuthFlowType.implicit)));

  setUpAll(() => initializeDateFormatting());

  test('patient: sign in, list doctors, free times, book, double booking, cancel, reschedule', skip: skip, () async {
    final p1 = client();
    await p1.signIn('patient1@eggbuddy.test', 'Test1234!');
    final me = await p1.myProfile();
    expect(me?.role, ClinicRole.patient);
    expect(me?.fullName, 'Malee Jaidee');

    final settings = await p1.settings();
    expect(settings.cancelCutoffMinutes, 120);
    expect(await p1.departments(), hasLength(2));
    final doctors = await p1.doctors();
    expect(doctors, hasLength(3));
    final anan = doctors.firstWhere((d) => d.nameEn.contains('Anan'));
    expect(anan.department?.nameEn, 'Orthopedics');
    expect(await p1.workingHours(anan.id), isNotEmpty);

    final mine = await p1.appointments();
    expect(mine.every((a) => a.patientId == me!.id), isTrue);
    expect(mine.first.doctor?.name, isNotEmpty);

    final today = bangkokDate(DateTime.now());
    final free = await p1.freeSlots(anan.id, today.add(const Duration(days: 3)), today.add(const Duration(days: 10)));
    expect(free, isNotEmpty);
    final slot = free.last;
    final booked = await p1.book(anan.id, slot.start, 'Live test');
    expect(booked.status, AppointmentStatus.booked);

    final p2 = client();
    await p2.signIn('patient2@eggbuddy.test', 'Test1234!');
    await expectLater(p2.book(anan.id, slot.start, null),
        throwsA(isA<ClinicException>().having((e) => e.code, 'code', 'SLOT_TAKEN')));
    expect((await p2.appointments()).where((a) => a.id == booked.id), isEmpty, reason: 'RLS');

    final next = await p1.nextFreeSlots(anan.id, slot.start.subtract(const Duration(days: 1)));
    expect(next, hasLength(3));
    final moved = await p1.reschedule(booked.id, next.first.start);
    expect(moved.rescheduledFrom, booked.id);
    await p1.cancel(moved.id);
    expect((await p1.appointment(moved.id))?.status, AppointmentStatus.cancelledByPatient);
    await p1.signOut();
    await p2.signOut();
  });

  test('doctor and admin: schedule, hours, block, override, audit, settings', skip: skip, () async {
    final dr = client();
    await dr.signIn('dr.somchai@eggbuddy.test', 'Test1234!');
    final doc = await dr.myDoctor();
    expect(doc?.nameEn, 'Dr. Somchai Rattanakul');
    final mine = await dr.appointments(doctorId: doc!.id);
    expect(mine, isNotEmpty);
    expect(mine.every((a) => a.doctorId == doc.id), isTrue);
    expect(mine.any((a) => a.patientName != null), isTrue, reason: 'doctors see their patients');

    final hours = await dr.workingHours(doc.id);
    await dr.saveWorkingHours(doc.id, hours, 15);
    await expectLater(
        dr.saveWorkingHours(doc.id, const [
          WorkingPeriod(weekday: 1, startMinute: 540, endMinute: 720),
          WorkingPeriod(weekday: 1, startMinute: 600, endMinute: 660),
        ], 15),
        throwsA(isA<ClinicException>()));
    expect(await dr.workingHours(doc.id), hasLength(hours.length), reason: 'refused change rolled back');

    final day = bangkokDate(DateTime.now()).add(const Duration(days: 20));
    final start = fromBangkok(day.year, day.month, day.day, 9);
    expect(await dr.countBookingsInRange(doc.id, start, start.add(const Duration(hours: 1))), 0);
    await dr.blockTime(doc.id, start, start.add(const Duration(hours: 1)), 'Live test block');
    final blocks = await dr.blocks(doc.id);
    expect(blocks.any((b) => b.reason == 'Live test block'), isTrue);
    await dr.removeBlock(blocks.firstWhere((b) => b.reason == 'Live test block').id);

    final admin = client();
    await admin.signIn('admin@eggbuddy.test', 'Test1234!');
    expect((await admin.myProfile())?.role, ClinicRole.admin);
    final all = await admin.appointments();
    expect(all.map((a) => a.doctorId).toSet().length, 3);
    final target = all.firstWhere((a) => a.isActive && a.start.isAfter(DateTime.now()));
    await admin.adminOverride(target.id, action: 'status', reason: 'Live test', newStatus: AppointmentStatus.noShow);
    final audit = await admin.auditLog(appointmentId: target.id);
    expect(audit.first.note, 'Live test');
    expect(audit.first.actorName, 'Admin Nok');
    expect(audit.first.change, contains('booked → no_show'));
    final s = await admin.settings();
    await admin.saveSettings(s.copyWith(cancelCutoffMinutes: 60));
    expect((await dr.settings()).cancelCutoffMinutes, 60);
    await admin.saveSettings(s);
    await expectLater(admin.deleteDepartment((await admin.departments()).first.id),
        throwsA(isA<ClinicException>().having((e) => e.code, 'code', 'HAS_DOCTORS')));
    await dr.signOut();
    await admin.signOut();
  });
}
