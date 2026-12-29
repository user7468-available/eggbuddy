import '../../core/i18n.dart';
import 'clinic_time.dart';

/// Clinic account role. Patients are EggBuddy users; doctors and admins
/// are clinic staff.
enum ClinicRole {
  patient,
  doctor,
  admin;

  static ClinicRole fromName(String? s) =>
      ClinicRole.values.firstWhere((r) => r.name == s, orElse: () => ClinicRole.patient);
}

class ClinicProfile {
  const ClinicProfile({
    required this.id,
    required this.role,
    required this.fullName,
    this.phone,
    this.email,
    this.language = 'th',
  });

  final String id;
  final ClinicRole role;
  final String fullName;
  final String? phone;
  final String? email;
  final String language;

  factory ClinicProfile.fromJson(Map<String, dynamic> j) => ClinicProfile(
        id: j['id'] as String,
        role: ClinicRole.fromName(j['role'] as String?),
        fullName: (j['full_name'] as String?) ?? '',
        phone: j['phone'] as String?,
        email: j['email'] as String?,
        language: (j['language'] as String?) ?? 'th',
      );
}

/// A name kept in Thai and English; shown in the app's language.
String pickName(String th, String en) => appLanguage == AppLanguage.th ? th : en;

class Department {
  const Department({required this.id, required this.nameTh, required this.nameEn});
  final String id;
  final String nameTh;
  final String nameEn;
  String get name => pickName(nameTh, nameEn);

  factory Department.fromJson(Map<String, dynamic> j) => Department(
        id: j['id'] as String,
        nameTh: j['name_th'] as String,
        nameEn: j['name_en'] as String,
      );
}

class Doctor {
  const Doctor({
    required this.id,
    required this.departmentId,
    required this.nameTh,
    required this.nameEn,
    this.slotMinutes = 15,
    this.active = true,
    this.profileId,
    this.department,
  });

  final String id;
  final String departmentId;
  final String nameTh;
  final String nameEn;
  final int slotMinutes;
  final bool active;
  final String? profileId;
  final Department? department;

  String get name => pickName(nameTh, nameEn);

  /// "AC" for Dr. Anan Chaiyaporn: the first letters of the last two words.
  String get initials {
    final words = nameEn.replaceAll(RegExp(r'^(Dr\.?|Prof\.?)\s+'), '').split(RegExp(r'\s+'));
    return words.where((w) => w.isNotEmpty).take(2).map((w) => w[0].toUpperCase()).join();
  }

  factory Doctor.fromJson(Map<String, dynamic> j) => Doctor(
        id: j['id'] as String,
        departmentId: j['department_id'] as String,
        nameTh: j['name_th'] as String,
        nameEn: j['name_en'] as String,
        slotMinutes: (j['slot_minutes'] as num?)?.toInt() ?? 15,
        active: (j['active'] as bool?) ?? true,
        profileId: j['profile_id'] as String?,
        department: j['departments'] is Map<String, dynamic>
            ? Department.fromJson(j['departments'] as Map<String, dynamic>)
            : null,
      );
}

enum AppointmentStatus {
  booked('booked'),
  completed('completed'),
  noShow('no_show'),
  cancelledByPatient('cancelled_by_patient'),
  cancelledByDoctor('cancelled_by_doctor'),
  rescheduled('rescheduled');

  const AppointmentStatus(this.db);

  /// Value stored in the database.
  final String db;

  static AppointmentStatus fromDb(String s) =>
      AppointmentStatus.values.firstWhere((v) => v.db == s, orElse: () => AppointmentStatus.booked);

  String get label => switch (this) {
        AppointmentStatus.booked => tr('Booked'),
        AppointmentStatus.completed => tr('Completed'),
        AppointmentStatus.noShow => tr('No-show'),
        AppointmentStatus.cancelledByPatient => tr('Cancelled (patient)'),
        AppointmentStatus.cancelledByDoctor => tr('Cancelled by doctor'),
        AppointmentStatus.rescheduled => tr('Rescheduled'),
      };

  bool get isCancelled =>
      this == AppointmentStatus.cancelledByPatient || this == AppointmentStatus.cancelledByDoctor;
}

class Appointment {
  const Appointment({
    required this.id,
    required this.doctorId,
    required this.start,
    required this.end,
    required this.status,
    this.patientId,
    this.reason,
    this.cancelReason,
    this.rescheduledFrom,
    this.rescheduledTo,
    this.doctor,
    this.patientName,
    this.patientPhone,
  });

  final String id;
  final String doctorId;
  final String? patientId;
  final DateTime start;
  final DateTime end;
  final AppointmentStatus status;
  final String? reason;
  final String? cancelReason;
  final String? rescheduledFrom;
  final String? rescheduledTo;
  final Doctor? doctor;

  /// Only filled for staff (RLS lets doctors see their own patients).
  final String? patientName;
  final String? patientPhone;

  bool get isActive => status == AppointmentStatus.booked;

  /// Shown when the patient deleted their clinic account.
  String get shownPatientName =>
      patientId == null ? tr('Deleted patient') : (patientName?.isNotEmpty ?? false) ? patientName! : '—';

  /// "Malee J." (doctor and admin lists keep names short).
  String get shortPatientName {
    final full = shownPatientName;
    final parts = full.split(RegExp(r'\s+'));
    if (patientId == null || parts.length < 2) return full;
    return '${parts.first} ${String.fromCharCode(parts[1].runes.first)}.';
  }

  factory Appointment.fromJson(Map<String, dynamic> j) {
    final p = j['profiles'];
    return Appointment(
      id: j['id'] as String,
      doctorId: j['doctor_id'] as String,
      patientId: j['patient_id'] as String?,
      start: DateTime.parse(j['start_time'] as String).toUtc(),
      end: DateTime.parse(j['end_time'] as String).toUtc(),
      status: AppointmentStatus.fromDb(j['status'] as String),
      reason: j['reason'] as String?,
      cancelReason: j['cancel_reason'] as String?,
      rescheduledFrom: j['rescheduled_from'] as String?,
      rescheduledTo: j['rescheduled_to'] as String?,
      doctor: j['doctors'] is Map<String, dynamic> ? Doctor.fromJson(j['doctors'] as Map<String, dynamic>) : null,
      patientName: p is Map<String, dynamic> ? p['full_name'] as String? : null,
      patientPhone: p is Map<String, dynamic> ? p['phone'] as String? : null,
    );
  }
}

class ClinicSettings {
  const ClinicSettings({
    this.cancelCutoffMinutes = 120,
    this.bookingWindowDays = 30,
    this.defaultSlotMinutes = 15,
    this.reminder24h = true,
    this.reminder1h = true,
    this.emailFallback = true,
    this.clinicName = 'Sukjai Clinic',
    this.clinicPhone = '02-123-4567',
    this.defaultLanguage = 'th',
  });

  final int cancelCutoffMinutes;
  final int bookingWindowDays;
  final int defaultSlotMinutes;
  final bool reminder24h;
  final bool reminder1h;
  final bool emailFallback;
  final String clinicName;
  final String clinicPhone;
  final String defaultLanguage;

  factory ClinicSettings.fromJson(Map<String, dynamic> j) => ClinicSettings(
        cancelCutoffMinutes: (j['cancel_cutoff_minutes'] as num).toInt(),
        bookingWindowDays: (j['booking_window_days'] as num).toInt(),
        defaultSlotMinutes: (j['default_slot_minutes'] as num).toInt(),
        reminder24h: j['reminder_24h'] as bool,
        reminder1h: j['reminder_1h'] as bool,
        emailFallback: j['email_fallback'] as bool,
        clinicName: j['clinic_name'] as String,
        clinicPhone: j['clinic_phone'] as String,
        defaultLanguage: j['default_language'] as String,
      );

  Map<String, dynamic> toJson() => {
        'cancel_cutoff_minutes': cancelCutoffMinutes,
        'booking_window_days': bookingWindowDays,
        'default_slot_minutes': defaultSlotMinutes,
        'reminder_24h': reminder24h,
        'reminder_1h': reminder1h,
        'email_fallback': emailFallback,
        'clinic_name': clinicName,
        'clinic_phone': clinicPhone,
        'default_language': defaultLanguage,
      };

  ClinicSettings copyWith({
    int? cancelCutoffMinutes,
    int? bookingWindowDays,
    int? defaultSlotMinutes,
    bool? reminder24h,
    bool? reminder1h,
    bool? emailFallback,
    String? clinicName,
    String? clinicPhone,
    String? defaultLanguage,
  }) =>
      ClinicSettings(
        cancelCutoffMinutes: cancelCutoffMinutes ?? this.cancelCutoffMinutes,
        bookingWindowDays: bookingWindowDays ?? this.bookingWindowDays,
        defaultSlotMinutes: defaultSlotMinutes ?? this.defaultSlotMinutes,
        reminder24h: reminder24h ?? this.reminder24h,
        reminder1h: reminder1h ?? this.reminder1h,
        emailFallback: emailFallback ?? this.emailFallback,
        clinicName: clinicName ?? this.clinicName,
        clinicPhone: clinicPhone ?? this.clinicPhone,
        defaultLanguage: defaultLanguage ?? this.defaultLanguage,
      );
}

/// One working period on one weekday, in clinic local (Bangkok) time.
class WorkingPeriod {
  const WorkingPeriod({required this.weekday, required this.startMinute, required this.endMinute});

  /// 1 = Monday … 7 = Sunday.
  final int weekday;
  final int startMinute;
  final int endMinute;

  factory WorkingPeriod.fromJson(Map<String, dynamic> j) => WorkingPeriod(
        weekday: (j['weekday'] as num).toInt(),
        startMinute: parseClock(j['start_time'] as String),
        endMinute: parseClock(j['end_time'] as String),
      );

  Map<String, dynamic> toJson(String doctorId) => {
        'doctor_id': doctorId,
        'weekday': weekday,
        'start_time': clock(startMinute),
        'end_time': clock(endMinute),
      };

  WorkingPeriod copyWith({int? startMinute, int? endMinute}) => WorkingPeriod(
        weekday: weekday,
        startMinute: startMinute ?? this.startMinute,
        endMinute: endMinute ?? this.endMinute,
      );
}

class TimeBlock {
  const TimeBlock({required this.id, required this.doctorId, required this.start, required this.end, this.reason = ''});
  final String id;
  final String doctorId;
  final DateTime start;
  final DateTime end;
  final String reason;

  factory TimeBlock.fromJson(Map<String, dynamic> j) => TimeBlock(
        id: j['id'] as String,
        doctorId: j['doctor_id'] as String,
        start: DateTime.parse(j['starts_at'] as String).toUtc(),
        end: DateTime.parse(j['ends_at'] as String).toUtc(),
        reason: (j['reason'] as String?) ?? '',
      );
}

/// A bookable time.
class Slot {
  const Slot(this.start, this.end);
  final DateTime start;
  final DateTime end;

  factory Slot.fromJson(Map<String, dynamic> j) => Slot(
        DateTime.parse(j['start_time'] as String).toUtc(),
        DateTime.parse(j['end_time'] as String).toUtc(),
      );

  @override
  bool operator ==(Object other) => other is Slot && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);

  @override
  String toString() => 'Slot(${start.toIso8601String()})';
}

class AuditEntry {
  const AuditEntry({
    required this.at,
    required this.action,
    this.actorRole,
    this.actorName,
    this.patientName,
    this.appointmentId,
    this.oldValue,
    this.newValue,
    this.note,
  });

  final DateTime at;
  final String action;
  final String? actorRole;
  final String? actorName;
  final String? patientName;
  final String? appointmentId;
  final Map<String, dynamic>? oldValue;
  final Map<String, dynamic>? newValue;
  final String? note;

  factory AuditEntry.fromJson(Map<String, dynamic> j) => AuditEntry(
        at: DateTime.parse(j['at'] as String).toUtc(),
        action: j['action'] as String,
        actorRole: j['actor_role'] as String?,
        actorName: j['actor_name'] as String?,
        patientName: j['patient_name'] as String?,
        appointmentId: j['appointment_id'] as String?,
        oldValue: j['old_value'] as Map<String, dynamic>?,
        newValue: j['new_value'] as Map<String, dynamic>?,
        note: j['note'] as String?,
      );

  /// "booked → no_show" or "09:45 → 10:00".
  String get change {
    final o = oldValue, n = newValue;
    if (o == null || n == null) return n?['status'] as String? ?? action;
    final parts = <String>[];
    if (o['start_time'] != n['start_time']) {
      parts.add('${fmtTime(DateTime.parse(o['start_time'] as String))} → '
          '${fmtTime(DateTime.parse(n['start_time'] as String))}');
    }
    if (o['status'] != n['status']) parts.add('${o['status']} → ${n['status']}');
    return parts.isEmpty ? action : parts.join(', ');
  }
}

class ClinicNotice {
  const ClinicNotice({
    required this.id,
    required this.kind,
    required this.createdAt,
    this.appointmentId,
    this.data = const {},
    this.readAt,
  });

  final String id;
  final String kind;
  final DateTime createdAt;
  final String? appointmentId;
  final Map<String, dynamic> data;
  final DateTime? readAt;

  factory ClinicNotice.fromJson(Map<String, dynamic> j) => ClinicNotice(
        id: j['id'] as String,
        kind: j['kind'] as String,
        createdAt: DateTime.parse(j['created_at'] as String).toUtc(),
        appointmentId: j['appointment_id'] as String?,
        data: (j['data'] as Map<String, dynamic>?) ?? const {},
        readAt: j['read_at'] == null ? null : DateTime.parse(j['read_at'] as String),
      );
}
