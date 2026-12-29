import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import 'clinic_api.dart';
import 'clinic_time.dart';
import 'models.dart';

/// True when this build connected to a clinic at start-up (see main.dart).
final clinicReadyProvider = Provider<bool>((ref) => false);

/// The clinic, or null when this build has none set up.
final clinicApiProvider = Provider<ClinicApi?>((ref) =>
    ref.watch(clinicReadyProvider) ? SupabaseClinicApi(sb.Supabase.instance.client) : null);

/// The signed-in clinic account (null = not connected).
class ClinicSession extends AsyncNotifier<ClinicProfile?> {
  String? _userId;

  @override
  Future<ClinicProfile?> build() async {
    final api = ref.watch(clinicApiProvider);
    if (api == null) return null;
    _userId = api.userId;
    final sub = api.authChanges.listen((_) {
      if (api.userId != _userId) ref.invalidateSelf();
    });
    ref.onDispose(sub.cancel);
    if (_userId == null) return null;
    return api.myProfile();
  }

  Future<void> reload() async {
    ref.invalidateSelf();
    await future;
  }

  Future<void> signOut() async {
    await ref.read(clinicApiProvider)?.signOut();
    ref.invalidateSelf();
  }
}

final clinicSessionProvider = AsyncNotifierProvider<ClinicSession, ClinicProfile?>(ClinicSession.new);

ClinicApi _api(Ref ref) {
  final api = ref.watch(clinicApiProvider);
  if (api == null) throw ClinicException('OFFLINE');
  return api;
}

/// Re-fetches whenever the signed-in account changes.
String? _who(Ref ref) => ref.watch(clinicSessionProvider).value?.id;

final clinicSettingsProvider = FutureProvider<ClinicSettings>((ref) {
  _who(ref);
  return _api(ref).settings();
});

final departmentsProvider = FutureProvider<List<Department>>((ref) {
  _who(ref);
  return _api(ref).departments();
});

final doctorsProvider = FutureProvider<List<Doctor>>((ref) {
  _who(ref);
  return _api(ref).doctors();
});

/// Admin: hidden doctors too.
final allDoctorsProvider = FutureProvider<List<Doctor>>((ref) {
  _who(ref);
  return _api(ref).doctors(includeHidden: true);
});

/// The signed-in patient's visits (all statuses), soonest first.
final myAppointmentsProvider = FutureProvider<List<Appointment>>((ref) async {
  if (_who(ref) == null) return const [];
  return _api(ref).appointments();
});

final noticesProvider = FutureProvider<List<ClinicNotice>>((ref) async {
  if (_who(ref) == null) return const [];
  return _api(ref).notices();
});

/// Free times for a doctor from today through the booking window.
final freeSlotsProvider = FutureProvider.autoDispose.family<List<Slot>, String>((ref, doctorId) async {
  final settings = await ref.watch(clinicSettingsProvider.future);
  final today = bangkokDate(DateTime.now());
  return _api(ref).freeSlots(doctorId, today, today.add(Duration(days: settings.bookingWindowDays)));
});

/// The next free time of a doctor (doctor list cards).
final nextFreeSlotProvider = FutureProvider.autoDispose.family<Slot?, String>((ref, doctorId) async {
  final list = await _api(ref).nextFreeSlots(doctorId, DateTime.now(), count: 1);
  return list.isEmpty ? null : list.first;
});

/// Three new times offered after the doctor cancelled a visit.
final offeredSlotsProvider = FutureProvider.autoDispose.family<List<Slot>, (String, DateTime)>((ref, key) {
  final (doctorId, after) = key;
  return _api(ref).nextFreeSlots(doctorId, after.isAfter(DateTime.now()) ? after : DateTime.now());
});

/// The doctor record linked to a signed-in doctor.
final myDoctorProvider = FutureProvider<Doctor?>((ref) {
  _who(ref);
  return _api(ref).myDoctor();
});

/// Call after any booking change so every screen shows fresh data.
void refreshClinic(WidgetRef ref) {
  ref.invalidate(myAppointmentsProvider);
  ref.invalidate(noticesProvider);
  ref.invalidate(freeSlotsProvider);
  ref.invalidate(nextFreeSlotProvider);
  ref.invalidate(offeredSlotsProvider);
}

/// A doctor's weekly hours (patients may read them; used to draw the full
/// time grid so taken times can be shown crossed out).
final workingHoursProvider = FutureProvider.autoDispose.family<List<WorkingPeriod>, String>((ref, doctorId) {
  _who(ref);
  return _api(ref).workingHours(doctorId);
});

/// Patient section menu.
enum PatientTab { doctors, visits }

class PatientTabController extends Notifier<PatientTab> {
  @override
  PatientTab build() => PatientTab.doctors;
  void go(PatientTab t) => state = t;
}

final patientTabProvider = NotifierProvider<PatientTabController, PatientTab>(PatientTabController.new);

/// Route name of the Appointments section (to pop back to it after booking).
const appointmentsRoute = '/appointments';
