import 'dart:async';

import 'package:egg_buddy/features/appointments/booking_rules.dart';
import 'package:egg_buddy/features/appointments/clinic_api.dart';
import 'package:egg_buddy/features/appointments/clinic_time.dart';
import 'package:egg_buddy/features/appointments/models.dart';

/// In-memory clinic for widget tests: same rules as the database, enough
/// to drive the screens.
class FakeClinic implements ClinicApi {
  FakeClinic({ClinicProfile? me}) : _me = me; // ignore: prefer_initializing_formals

  ClinicProfile? _me;
  final _auth = StreamController<void>.broadcast();
  final store = <Appointment>[];
  final noticesList = <ClinicNotice>[];
  var settingsValue = const ClinicSettings();
  final calls = <String>[];

  /// Next booking fails as if someone else took the time first.
  bool loseNextRace = false;

  static const dept = Department(id: 'dep1', nameTh: 'ออร์โธปิดิกส์', nameEn: 'Orthopedics');
  static const anan = Doctor(
      id: 'doc1', departmentId: 'dep1', nameTh: 'นพ.อนันต์ ชัยพร', nameEn: 'Dr. Anan Chaiyaporn', department: dept, profileId: 'drUser');
  static final hours = [
    for (var d = 1; d <= 7; d++) WorkingPeriod(weekday: d, startMinute: 9 * 60, endMinute: 16 * 60),
  ];

  static const patient = ClinicProfile(id: 'p1', role: ClinicRole.patient, fullName: 'Malee Jaidee', email: 'p1@test');
  static const doctorProfile = ClinicProfile(id: 'drUser', role: ClinicRole.doctor, fullName: 'Dr. Anan Chaiyaporn');
  static const adminProfile = ClinicProfile(id: 'adm', role: ClinicRole.admin, fullName: 'Admin Nok');

  void _signIn(ClinicProfile p) {
    _me = p;
    _auth.add(null);
  }

  @override
  Stream<void> get authChanges => _auth.stream;
  @override
  String? get userId => _me?.id;

  @override
  Future<bool> signUp({required String email, required String password, required String fullName, required String phone, required bool consent}) async {
    calls.add('signUp:$consent');
    if (!consent) throw ClinicException('CONSENT_REQUIRED');
    _signIn(ClinicProfile(id: 'new', role: ClinicRole.patient, fullName: fullName, email: email));
    return false;
  }

  @override
  Future<void> signIn(String email, String password) async {
    calls.add('signIn:$email');
    if (password != 'Test1234!') throw ClinicException('BAD_LOGIN');
    _signIn(email.startsWith('dr') ? doctorProfile : email.startsWith('admin') ? adminProfile : patient);
  }

  @override
  Future<void> sendEmailCode(String email, {Map<String, dynamic>? newPatient}) async => calls.add('code:$email');
  @override
  Future<void> verifyEmailCode(String email, String code) async => _signIn(patient);
  @override
  Future<void> signOut() async {
    _me = null;
    _auth.add(null);
  }

  @override
  Future<ClinicProfile?> myProfile() async => _me;
  @override
  Future<void> updateMyProfile({required String fullName, required String phone}) async {}
  @override
  Future<void> deleteMyAccount() async {
    calls.add('delete');
    await signOut();
  }

  @override
  Future<ClinicSettings> settings() async => settingsValue;
  @override
  Future<void> saveSettings(ClinicSettings s) async => settingsValue = s;
  @override
  Future<List<Department>> departments() async => [dept];
  @override
  Future<List<Doctor>> doctors({bool includeHidden = false}) async => [anan];

  List<Slot> _free(DateTime from, DateTime to) => generateSlots(
        hours: hours,
        slotMinutes: 15,
        fromDate: from,
        toDate: to,
        now: DateTime.now(),
        busy: [for (final a in store.where((a) => a.isActive)) Slot(a.start, a.end)],
      );

  @override
  Future<List<Slot>> freeSlots(String doctorId, DateTime fromDate, DateTime toDate) async => _free(fromDate, toDate);

  @override
  Future<List<Slot>> nextFreeSlots(String doctorId, DateTime after, {int count = 3}) async {
    final today = bangkokDate(after);
    return _free(today, today.add(const Duration(days: 30))).where((s) => !s.start.isBefore(after)).take(count).toList();
  }

  @override
  Future<Appointment> book(String doctorId, DateTime start, String? reason) async {
    calls.add('book:${start.toIso8601String()}');
    if (loseNextRace) {
      loseNextRace = false;
      throw ClinicException('SLOT_TAKEN');
    }
    final a = Appointment(
      id: 'a${store.length + 1}',
      doctorId: doctorId,
      patientId: _me!.id,
      start: start,
      end: start.add(const Duration(minutes: 15)),
      status: AppointmentStatus.booked,
      reason: reason,
      doctor: anan,
    );
    store.add(a);
    return a;
  }

  Appointment _replace(String id, AppointmentStatus status, {String? cancelReason}) {
    final i = store.indexWhere((a) => a.id == id);
    final o = store[i];
    final n = Appointment(
      id: o.id,
      doctorId: o.doctorId,
      patientId: o.patientId,
      start: o.start,
      end: o.end,
      status: status,
      reason: o.reason,
      cancelReason: cancelReason ?? o.cancelReason,
      doctor: o.doctor,
      patientName: o.patientName,
    );
    store[i] = n;
    return n;
  }

  @override
  Future<void> cancel(String appointmentId) async {
    final a = store.firstWhere((a) => a.id == appointmentId);
    if (!patientCanChange(a, DateTime.now(), settingsValue.cancelCutoffMinutes)) throw ClinicException('CUTOFF_PASSED');
    calls.add('cancel:$appointmentId');
    _replace(appointmentId, AppointmentStatus.cancelledByPatient);
  }

  @override
  Future<Appointment> reschedule(String appointmentId, DateTime newStart) async {
    calls.add('reschedule:$appointmentId');
    _replace(appointmentId, AppointmentStatus.rescheduled);
    return book('doc1', newStart, null);
  }

  @override
  Future<List<Appointment>> appointments({DateTime? from, DateTime? to, String? doctorId, String? status}) async =>
      appointmentsListFor(from: from, to: to);

  List<Appointment> appointmentsListFor({DateTime? from, DateTime? to}) => [
        for (final a in store)
          if ((from == null || !a.start.isBefore(from)) && (to == null || a.start.isBefore(to))) a,
      ];

  @override
  Future<Appointment?> appointment(String id) async => store.where((a) => a.id == id).firstOrNull;
  @override
  Future<List<ClinicNotice>> notices() async => noticesList;
  @override
  Future<void> markNoticeRead(String id) async => calls.add('read:$id');
  @override
  Future<Doctor?> myDoctor() async => _me?.role == ClinicRole.doctor ? anan : null;
  @override
  Future<List<WorkingPeriod>> workingHours(String doctorId) async => hours;
  @override
  Future<void> saveWorkingHours(String doctorId, List<WorkingPeriod> h, int slotMinutes) async => calls.add('hours:${h.length}');
  @override
  Future<List<TimeBlock>> blocks(String doctorId) async => const [];
  @override
  Future<int> countBookingsInRange(String doctorId, DateTime start, DateTime end) async => 0;
  @override
  Future<int> blockTime(String doctorId, DateTime start, DateTime end, String reason) async => 0;
  @override
  Future<void> removeBlock(String blockId) async {}
  @override
  Future<void> markVisit(String appointmentId, AppointmentStatus status) async {
    calls.add('mark:${status.db}');
    _replace(appointmentId, status);
  }

  @override
  Future<void> doctorCancel(String appointmentId, String reason) async {
    calls.add('doctorCancel:$reason');
    _replace(appointmentId, AppointmentStatus.cancelledByDoctor, cancelReason: reason);
  }

  @override
  Future<void> saveDepartment({String? id, required String nameTh, required String nameEn}) async {}
  @override
  Future<void> deleteDepartment(String id) async => throw ClinicException('HAS_DOCTORS');
  @override
  Future<void> saveDoctor({String? id, required String nameTh, required String nameEn, required String departmentId, required int slotMinutes, required bool active, String? inviteEmail}) async {}
  @override
  Future<void> adminOverride(String appointmentId, {required String action, required String reason, DateTime? newStart, AppointmentStatus? newStatus}) async =>
      calls.add('override:$action:$reason');
  @override
  Future<List<AuditEntry>> auditLog({String? appointmentId, int limit = 30}) async => const [];
  @override
  Future<void> saveDeviceToken(String token, String platform) async {}
}
