import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../../core/i18n.dart';
import 'models.dart';

/// Where the clinic lives. Read from env/.env (SUPABASE_URL and
/// SUPABASE_ANON_KEY); CI writes that file from GitHub secrets. The anon key
/// is meant to be inside the app: row level security protects the data.
class ClinicConfig {
  const ClinicConfig(this.url, this.anonKey);
  final String url;
  final String anonKey;

  static ClinicConfig? fromEnv() {
    if (kIsWeb || !dotenv.isInitialized) return null;
    final url = dotenv.maybeGet('SUPABASE_URL')?.trim() ?? '';
    final key = dotenv.maybeGet('SUPABASE_ANON_KEY')?.trim() ?? '';
    if (url.isEmpty || key.isEmpty) return null;
    return ClinicConfig(url, key);
  }
}

/// Connects to Supabase if this build has a clinic set up. Safe to call
/// once at start-up; returns false when there is no clinic.
Future<bool> initClinic() async {
  final cfg = ClinicConfig.fromEnv();
  if (cfg == null) return false;
  try {
    await sb.Supabase.initialize(url: cfg.url, publishableKey: cfg.anonKey);
    return true;
  } catch (e) {
    debugPrint('Clinic connection not started: $e');
    return false;
  }
}

/// An error the clinic sent back, with a message ready to show.
class ClinicException implements Exception {
  ClinicException(this.code, [String? message]) : message = message ?? messageFor(code);
  final String code;
  final String message;

  static String messageFor(String code) => switch (code) {
        'SLOT_TAKEN' => tr('Sorry, this time was just booked. Please choose another.'),
        'CUTOFF_PASSED' => tr('It is too late to change this in the app. Please call the clinic.'),
        'CONSENT_REQUIRED' => tr('Please tick the box to agree to the privacy notice.'),
        'NOT_ACTIVE' => tr('This visit has already changed. Please refresh.'),
        'REASON_REQUIRED' => tr('Please write a reason.'),
        'REASON_TOO_LONG' => tr('Please keep it to 200 characters.'),
        'TOO_EARLY' => tr('You can mark a visit from 15 minutes before it starts.'),
        'HAS_DOCTORS' => tr('A department with doctors cannot be deleted. Move the doctors first.'),
        'BAD_LOGIN' => tr('Wrong email or password.'),
        'EMAIL_NOT_CONFIRMED' => tr('Please confirm your email first (check your inbox).'),
        'BAD_CODE' => tr('That code did not work. Check it or ask for a new one.'),
        'EMAIL_TAKEN' => tr('This email already has a clinic account. Please sign in.'),
        'WEAK_PASSWORD' => tr('Please use a password with at least 8 characters.'),
        'TOO_MANY' => tr('Too many tries. Please wait a minute and try again.'),
        'OFFLINE' => tr('Cannot reach the clinic. Check the internet and try again.'),
        'NOT_ALLOWED' || 'NOT_FOUND' || 'PATIENTS_ONLY' || 'STAFF_ACCOUNT' =>
          tr('This account cannot do that.'),
        _ => tr('Something went wrong. Try again.'),
      };

  @override
  String toString() => 'ClinicException($code)';
}

/// Everything the appointments screens need from the clinic. The Supabase
/// version is below; tests use a fake.
abstract class ClinicApi {
  /// Fires on sign-in and sign-out.
  Stream<void> get authChanges;
  String? get userId;

  /// Returns true when the account still needs its email confirmed.
  Future<bool> signUp({
    required String email,
    required String password,
    required String fullName,
    required String phone,
    required bool consent,
  });
  Future<void> signIn(String email, String password);

  /// Sends a 6-digit code by email. New patients pass their details and
  /// consent so the account can be created; staff sign-in never creates one.
  Future<void> sendEmailCode(String email, {Map<String, dynamic>? newPatient});
  Future<void> verifyEmailCode(String email, String code);
  Future<void> signOut();

  Future<ClinicProfile?> myProfile();
  Future<void> updateMyProfile({required String fullName, required String phone});
  Future<void> deleteMyAccount();

  Future<ClinicSettings> settings();
  Future<void> saveSettings(ClinicSettings s);
  Future<List<Department>> departments();
  Future<List<Doctor>> doctors({bool includeHidden = false});

  Future<List<Slot>> freeSlots(String doctorId, DateTime fromDate, DateTime toDate);
  Future<List<Slot>> nextFreeSlots(String doctorId, DateTime after, {int count = 3});

  Future<Appointment> book(String doctorId, DateTime start, String? reason);
  Future<void> cancel(String appointmentId);
  Future<Appointment> reschedule(String appointmentId, DateTime newStart);

  /// Bookings this account may see (RLS): own visits for patients, own
  /// schedule for doctors, all for admins.
  Future<List<Appointment>> appointments({DateTime? from, DateTime? to, String? doctorId, String? status});
  Future<Appointment?> appointment(String id);

  Future<List<ClinicNotice>> notices();
  Future<void> markNoticeRead(String id);

  // Doctor
  Future<Doctor?> myDoctor();
  Future<List<WorkingPeriod>> workingHours(String doctorId);
  Future<void> saveWorkingHours(String doctorId, List<WorkingPeriod> hours, int slotMinutes);
  Future<List<TimeBlock>> blocks(String doctorId);
  Future<int> countBookingsInRange(String doctorId, DateTime start, DateTime end);
  Future<int> blockTime(String doctorId, DateTime start, DateTime end, String reason);
  Future<void> removeBlock(String blockId);
  Future<void> markVisit(String appointmentId, AppointmentStatus status);
  Future<void> doctorCancel(String appointmentId, String reason);

  // Admin
  Future<void> saveDepartment({String? id, required String nameTh, required String nameEn});
  Future<void> deleteDepartment(String id);
  Future<void> saveDoctor({
    String? id,
    required String nameTh,
    required String nameEn,
    required String departmentId,
    required int slotMinutes,
    required bool active,
    String? inviteEmail,
  });
  Future<void> adminOverride(String appointmentId,
      {required String action, required String reason, DateTime? newStart, AppointmentStatus? newStatus});
  Future<List<AuditEntry>> auditLog({String? appointmentId, int limit = 30});

  // Push (STEP 7)
  Future<void> saveDeviceToken(String token, String platform);
}

const _apptSelect =
    '*, doctors(id, department_id, name_th, name_en, slot_minutes, active, departments(id, name_th, name_en)), profiles(full_name, phone)';

class SupabaseClinicApi implements ClinicApi {
  SupabaseClinicApi(this._c);
  final sb.SupabaseClient _c;

  @override
  Stream<void> get authChanges => _c.auth.onAuthStateChange
      .where((s) => s.event != sb.AuthChangeEvent.tokenRefreshed)
      .map((_) {});

  @override
  String? get userId => _c.auth.currentUser?.id;

  Future<T> _guard<T>(Future<T> Function() f) async {
    try {
      return await f();
    } on ClinicException {
      rethrow;
    } on sb.PostgrestException catch (e) {
      final m = RegExp(r'^([A-Z_]+)(:|$)').firstMatch(e.message);
      if (m != null) throw ClinicException(m.group(1)!);
      if (e.code == '23503') throw ClinicException('HAS_DOCTORS');
      if (e.code == '23505' || e.code == '23P01') throw ClinicException('SLOT_TAKEN');
      debugPrint('Clinic error: ${e.code} ${e.message}');
      throw ClinicException('UNKNOWN');
    } on sb.AuthException catch (e) {
      final code = (e.code ?? '').toLowerCase();
      final msg = e.message.toLowerCase();
      if (code == 'invalid_credentials' || msg.contains('invalid login')) throw ClinicException('BAD_LOGIN');
      if (code == 'email_not_confirmed') throw ClinicException('EMAIL_NOT_CONFIRMED');
      if (code == 'otp_expired' || msg.contains('token has expired') || msg.contains('invalid')) {
        throw ClinicException('BAD_CODE');
      }
      if (code == 'user_already_exists' || msg.contains('already registered')) throw ClinicException('EMAIL_TAKEN');
      if (code == 'weak_password') throw ClinicException('WEAK_PASSWORD');
      if (code.contains('rate_limit') || e.statusCode == '429') throw ClinicException('TOO_MANY');
      if (msg.contains('consent_required')) throw ClinicException('CONSENT_REQUIRED');
      debugPrint('Clinic auth error: ${e.code} ${e.message}');
      throw ClinicException('UNKNOWN');
    } on sb.FunctionException catch (e) {
      final details = e.details;
      final code = details is Map ? details['error'] as String? : null;
      throw ClinicException(code ?? 'UNKNOWN');
    } on TimeoutException {
      throw ClinicException('OFFLINE');
    } catch (e) {
      final s = e.toString();
      if (s.contains('SocketException') || s.contains('ClientException') || s.contains('Failed host lookup')) {
        throw ClinicException('OFFLINE');
      }
      debugPrint('Clinic error: $e');
      throw ClinicException('UNKNOWN');
    }
  }

  String get _lang => appLanguage.code;

  @override
  Future<bool> signUp({
    required String email,
    required String password,
    required String fullName,
    required String phone,
    required bool consent,
  }) =>
      _guard(() async {
        if (!consent) throw ClinicException('CONSENT_REQUIRED');
        final r = await _c.auth.signUp(
          email: email.trim(),
          password: password,
          data: {'full_name': fullName.trim(), 'phone': phone.trim(), 'consent': true, 'language': _lang},
        );
        return r.session == null;
      });

  @override
  Future<void> signIn(String email, String password) =>
      _guard(() => _c.auth.signInWithPassword(email: email.trim(), password: password));

  @override
  Future<void> sendEmailCode(String email, {Map<String, dynamic>? newPatient}) => _guard(() => _c.auth.signInWithOtp(
        email: email.trim(),
        shouldCreateUser: newPatient != null,
        data: newPatient == null ? null : {...newPatient, 'consent': true, 'language': _lang},
      ));

  @override
  Future<void> verifyEmailCode(String email, String code) =>
      _guard(() => _c.auth.verifyOTP(type: sb.OtpType.email, email: email.trim(), token: code.trim()));

  @override
  Future<void> signOut() => _guard(() => _c.auth.signOut());

  @override
  Future<ClinicProfile?> myProfile() => _guard(() async {
        final id = userId;
        if (id == null) return null;
        final row = await _c.from('profiles').select().eq('id', id).maybeSingle();
        return row == null ? null : ClinicProfile.fromJson(row);
      });

  @override
  Future<void> updateMyProfile({required String fullName, required String phone}) => _guard(() =>
      _c.from('profiles').update({'full_name': fullName.trim(), 'phone': phone.trim()}).eq('id', userId!));

  @override
  Future<void> deleteMyAccount() => _guard(() async {
        await _c.rpc('delete_my_account');
        await _c.auth.signOut(scope: sb.SignOutScope.local);
      });

  @override
  Future<ClinicSettings> settings() =>
      _guard(() async => ClinicSettings.fromJson(await _c.from('clinic_settings').select().eq('id', 1).single()));

  @override
  Future<void> saveSettings(ClinicSettings s) => _guard(
      () => _c.from('clinic_settings').update({...s.toJson(), 'updated_at': DateTime.now().toUtc().toIso8601String()}).eq('id', 1));

  @override
  Future<List<Department>> departments() => _guard(() async =>
      [for (final r in await _c.from('departments').select().order('name_en')) Department.fromJson(r)]);

  @override
  Future<List<Doctor>> doctors({bool includeHidden = false}) => _guard(() async {
        var q = _c.from('doctors').select('*, departments(id, name_th, name_en)');
        if (!includeHidden) q = q.eq('active', true);
        return [for (final r in await q.order('name_en')) Doctor.fromJson(r)];
      });

  String _date(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  Future<List<Slot>> freeSlots(String doctorId, DateTime fromDate, DateTime toDate) => _guard(() async {
        final rows = await _c.rpc('free_slots',
            params: {'p_doctor': doctorId, 'p_from': _date(fromDate), 'p_to': _date(toDate)}) as List;
        return [for (final r in rows) Slot.fromJson(r as Map<String, dynamic>)];
      });

  @override
  Future<List<Slot>> nextFreeSlots(String doctorId, DateTime after, {int count = 3}) => _guard(() async {
        final rows = await _c.rpc('next_free_slots', params: {
          'p_doctor': doctorId,
          'p_after': after.toUtc().toIso8601String(),
          'p_count': count,
        }) as List;
        return [for (final r in rows) Slot.fromJson(r as Map<String, dynamic>)];
      });

  @override
  Future<Appointment> book(String doctorId, DateTime start, String? reason) => _guard(() async {
        final row = await _c.rpc('book_appointment', params: {
          'p_doctor': doctorId,
          'p_start': start.toUtc().toIso8601String(),
          'p_reason': (reason ?? '').trim().isEmpty ? null : reason!.trim(),
        }) as Map<String, dynamic>;
        return Appointment.fromJson(row);
      });

  @override
  Future<void> cancel(String appointmentId) =>
      _guard(() => _c.rpc('cancel_my_appointment', params: {'p_id': appointmentId}));

  @override
  Future<Appointment> reschedule(String appointmentId, DateTime newStart) => _guard(() async {
        final row = await _c.rpc('reschedule_my_appointment',
            params: {'p_id': appointmentId, 'p_new_start': newStart.toUtc().toIso8601String()}) as Map<String, dynamic>;
        return Appointment.fromJson(row);
      });

  @override
  Future<List<Appointment>> appointments({DateTime? from, DateTime? to, String? doctorId, String? status}) =>
      _guard(() async {
        var q = _c.from('appointments').select(_apptSelect);
        if (from != null) q = q.gte('start_time', from.toUtc().toIso8601String());
        if (to != null) q = q.lt('start_time', to.toUtc().toIso8601String());
        if (doctorId != null) q = q.eq('doctor_id', doctorId);
        if (status != null) q = q.eq('status', status);
        return [for (final r in await q.order('start_time').limit(500)) Appointment.fromJson(r)];
      });

  @override
  Future<Appointment?> appointment(String id) => _guard(() async {
        final r = await _c.from('appointments').select(_apptSelect).eq('id', id).maybeSingle();
        return r == null ? null : Appointment.fromJson(r);
      });

  @override
  Future<List<ClinicNotice>> notices() => _guard(() async => [
        for (final r in await _c.from('notifications').select().order('created_at', ascending: false).limit(50))
          ClinicNotice.fromJson(r)
      ]);

  @override
  Future<void> markNoticeRead(String id) => _guard(() =>
      _c.from('notifications').update({'read_at': DateTime.now().toUtc().toIso8601String()}).eq('id', id));

  @override
  Future<Doctor?> myDoctor() => _guard(() async {
        final id = userId;
        if (id == null) return null;
        final r = await _c.from('doctors').select('*, departments(id, name_th, name_en)').eq('profile_id', id).maybeSingle();
        return r == null ? null : Doctor.fromJson(r);
      });

  @override
  Future<List<WorkingPeriod>> workingHours(String doctorId) => _guard(() async => [
        for (final r in await _c.from('working_hours').select().eq('doctor_id', doctorId).order('weekday').order('start_time'))
          WorkingPeriod.fromJson(r)
      ]);

  @override
  Future<void> saveWorkingHours(String doctorId, List<WorkingPeriod> hours, int slotMinutes) => _guard(() => _c.rpc(
        'set_working_hours',
        params: {
          'p_doctor': doctorId,
          'p_slot_minutes': slotMinutes,
          'p_hours': [for (final h in hours) h.toJson(doctorId)],
        },
      ));

  @override
  Future<List<TimeBlock>> blocks(String doctorId) => _guard(() async => [
        for (final r in await _c
            .from('time_blocks')
            .select()
            .eq('doctor_id', doctorId)
            .gte('ends_at', DateTime.now().toUtc().toIso8601String())
            .order('starts_at'))
          TimeBlock.fromJson(r)
      ]);

  @override
  Future<int> countBookingsInRange(String doctorId, DateTime start, DateTime end) => _guard(() async =>
      (await _c.rpc('count_bookings_in_range', params: {
        'p_doctor': doctorId,
        'p_starts': start.toUtc().toIso8601String(),
        'p_ends': end.toUtc().toIso8601String(),
      }) as num)
          .toInt());

  @override
  Future<int> blockTime(String doctorId, DateTime start, DateTime end, String reason) => _guard(() async =>
      (await _c.rpc('block_time', params: {
        'p_doctor': doctorId,
        'p_starts': start.toUtc().toIso8601String(),
        'p_ends': end.toUtc().toIso8601String(),
        'p_reason': reason,
      }) as num)
          .toInt());

  @override
  Future<void> removeBlock(String blockId) => _guard(() => _c.from('time_blocks').delete().eq('id', blockId));

  @override
  Future<void> markVisit(String appointmentId, AppointmentStatus status) =>
      _guard(() => _c.rpc('mark_appointment', params: {'p_id': appointmentId, 'p_status': status.db}));

  @override
  Future<void> doctorCancel(String appointmentId, String reason) =>
      _guard(() => _c.rpc('doctor_cancel_appointment', params: {'p_id': appointmentId, 'p_reason': reason}));

  @override
  Future<void> saveDepartment({String? id, required String nameTh, required String nameEn}) => _guard(() async {
        final row = {'name_th': nameTh.trim(), 'name_en': nameEn.trim()};
        if (id == null) {
          await _c.from('departments').insert(row);
        } else {
          await _c.from('departments').update(row).eq('id', id);
        }
      });

  @override
  Future<void> deleteDepartment(String id) => _guard(() => _c.from('departments').delete().eq('id', id));

  @override
  Future<void> saveDoctor({
    String? id,
    required String nameTh,
    required String nameEn,
    required String departmentId,
    required int slotMinutes,
    required bool active,
    String? inviteEmail,
  }) =>
      _guard(() async {
        final row = {
          'name_th': nameTh.trim(),
          'name_en': nameEn.trim(),
          'department_id': departmentId,
          'slot_minutes': slotMinutes,
          'active': active,
        };
        final saved = id == null
            ? await _c.from('doctors').insert(row).select().single()
            : await _c.from('doctors').update(row).eq('id', id).select().single();
        final email = inviteEmail?.trim() ?? '';
        if (email.isNotEmpty) {
          await _c.functions.invoke('invite-staff', body: {
            'email': email,
            'role': 'doctor',
            'doctor_id': saved['id'],
            'full_name': nameEn.trim(),
          });
        }
      });

  @override
  Future<void> adminOverride(String appointmentId,
          {required String action, required String reason, DateTime? newStart, AppointmentStatus? newStatus}) =>
      _guard(() => _c.rpc('admin_override', params: {
            'p_id': appointmentId,
            'p_action': action,
            'p_reason': reason,
            'p_new_start': newStart?.toUtc().toIso8601String(),
            'p_new_status': newStatus?.db,
          }));

  @override
  Future<List<AuditEntry>> auditLog({String? appointmentId, int limit = 30}) => _guard(() async {
        final rows = await _c.rpc('audit_feed', params: {'p_appointment': appointmentId, 'p_limit': limit}) as List;
        return [for (final r in rows) AuditEntry.fromJson(r as Map<String, dynamic>)];
      });

  @override
  Future<void> saveDeviceToken(String token, String platform) => _guard(() => _c.from('device_tokens').upsert({
        'token': token,
        'user_id': userId!,
        'platform': platform,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }));
}
