import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n.dart';
import '../../../core/theme.dart';
import '../booking_rules.dart';
import '../clinic_providers.dart';
import '../clinic_time.dart';
import '../models.dart';
import '../visit_log.dart';
import '../widgets/clinic_widgets.dart';
import 'confirm_booking_page.dart';
import 'doctor_times_page.dart';

/// Upcoming and past visits of the signed-in patient.
class MyVisitsView extends ConsumerStatefulWidget {
  const MyVisitsView({super.key, this.highlightId});
  final String? highlightId;

  @override
  ConsumerState<MyVisitsView> createState() => _MyVisitsViewState();
}

class _MyVisitsViewState extends ConsumerState<MyVisitsView> {
  bool _past = false;

  @override
  Widget build(BuildContext context) {
    final visits = ref.watch(myAppointmentsProvider);
    final notices = ref.watch(noticesProvider).value ?? const <ClinicNotice>[];
    final settings = ref.watch(clinicSettingsProvider).value ?? const ClinicSettings();
    final unread = {
      for (final n in notices)
        if (n.kind == 'doctor_cancelled' && n.readAt == null && n.appointmentId != null) n.appointmentId!: n.id,
    };
    // Newest unread reminder / clinic change per visit (shown on its card).
    final otherNotices = <String, ClinicNotice>{};
    for (final n in notices) {
      if (n.kind == 'doctor_cancelled' || n.readAt != null || n.appointmentId == null) continue;
      final seen = otherNotices[n.appointmentId!];
      if (seen == null || n.createdAt.isAfter(seen.createdAt)) otherNotices[n.appointmentId!] = n;
    }
    return AsyncBody(
      visits,
      onRetry: () => ref.invalidate(myAppointmentsProvider),
      data: (all) {
        final now = DateTime.now();
        final split = splitAppointments(all, now, unreadCancelled: unread.keys.toSet());
        final list = _past ? split.past : split.upcoming;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SegmentedButton<bool>(
            showSelectedIcon: false,
            style: SegmentedButton.styleFrom(minimumSize: const Size(0, 56)),
            segments: [
              ButtonSegment(value: false, label: Text(tr('Upcoming ({n})', {'n': split.upcoming.length}))),
              ButtonSegment(value: true, label: Text(tr('Past ({n})', {'n': split.past.length}))),
            ],
            selected: {_past},
            onSelectionChanged: (s) => setState(() => _past = s.first),
          ),
          const SizedBox(height: 14),
          if (list.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Column(children: [
                Text(_past ? tr('No past visits yet.') : tr('No upcoming visits.'), textAlign: TextAlign.center),
                if (!_past) ...[
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: () => ref.read(patientTabProvider.notifier).go(PatientTab.doctors),
                    icon: const Icon(Icons.calendar_month_rounded),
                    label: Text(tr('Book a doctor')),
                  ),
                ],
              ]),
            ),
          for (final a in list)
            _past
                ? _PastRow(a)
                : _UpcomingCard(
                    a,
                    settings: settings,
                    noticeId: unread[a.id],
                    notice: otherNotices[a.id],
                    highlight: a.id == widget.highlightId,
                  ),
        ]);
      },
    );
  }
}

class _UpcomingCard extends ConsumerWidget {
  const _UpcomingCard(this.a, {required this.settings, this.noticeId, this.notice, this.highlight = false});
  final Appointment a;
  final ClinicSettings settings;
  final String? noticeId;
  final ClinicNotice? notice;
  final bool highlight;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final doctor = a.doctor;
    final cancelled = a.status == AppointmentStatus.cancelledByDoctor;
    final canChange = patientCanChange(a, DateTime.now(), settings.cancelCutoffMinutes);
    final hoursText = settings.cancelCutoffMinutes % 60 == 0
        ? tr('{n} hours', {'n': settings.cancelCutoffMinutes ~/ 60})
        : tr('{n} minutes', {'n': settings.cancelCutoffMinutes});

    return ClinicCard(
      color: cancelled ? greyWarning : highlight ? EggColors.yolkDeep : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          IconCircle(cancelled ? Icons.warning_rounded : Icons.medical_services_rounded,
              color: cancelled ? greyWarning : EggColors.visits, size: 44),
          const SizedBox(width: 12),
          Expanded(child: Text(fmtWhen(a.start), style: theme.textTheme.titleLarge)),
          StatusChip(a.status),
        ]),
        const SizedBox(height: 8),
        Text('${doctor?.name ?? ''} · ${doctor?.department?.name ?? ''}', style: theme.textTheme.titleMedium),
        if ((a.reason ?? '').isNotEmpty)
          Text(a.reason!, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        if (notice != null && !cancelled) _NoticeLine(notice!),
        if (cancelled) ...[
          const SizedBox(height: 8),
          Text(tr('Sorry! Reason: {reason}', {'reason': a.cancelReason ?? '—'}), style: theme.textTheme.bodyMedium),
          const SizedBox(height: 8),
          Text(tr('Tap a new time to rebook:'), style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          _OfferedTimes(a, noticeId: noticeId),
          TextButton(
            onPressed: noticeId == null
                ? null
                : () async {
                    await ref.read(clinicApiProvider)?.markNoticeRead(noticeId!);
                    refreshClinic(ref);
                  },
            child: Text(tr('OK, hide this')),
          ),
        ] else if (canChange) ...[
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                key: Key('reschedule-${a.id}'),
                onPressed: doctor == null
                    ? null
                    : () => Navigator.of(context)
                        .push(MaterialPageRoute(builder: (_) => DoctorTimesPage(doctor: doctor, rescheduling: a))),
                icon: const Icon(Icons.edit_calendar_rounded),
                label: Text(tr('Reschedule')),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                key: Key('cancel-${a.id}'),
                style: OutlinedButton.styleFrom(foregroundColor: theme.colorScheme.error),
                onPressed: () => _cancel(context, ref),
                icon: const Icon(Icons.event_busy_rounded),
                label: Text(tr('Cancel')),
              ),
            ),
          ]),
        ] else
          CallClinicBox(
            message: tr('Less than {time} left, so it cannot be changed in the app.', {'time': hoursText}),
            phone: settings.clinicPhone,
          ),
      ]),
    );
  }

  Future<void> _cancel(BuildContext context, WidgetRef ref) async {
    final yes = await confirmDialog(
      context,
      title: tr('Cancel this visit?'),
      body: tr('{doctor}, {when}', {'doctor': a.doctor?.name ?? '', 'when': fmtWhen(a.start)}),
      yes: tr('Cancel visit'),
    );
    if (!yes || !context.mounted) return;
    final api = ref.read(clinicApiProvider)!;
    final ok = await runClinicAction(context, () => api.cancel(a.id), done: tr('Your visit was cancelled.'));
    if (ok) {
      await logVisit(ref, 'Doctor visit cancelled', a.doctor, a.start);
      refreshClinic(ref);
    } else {
      refreshClinic(ref);
    }
  }
}

/// "Reminder: ..." or "The clinic changed this visit" on a visit card.
class _NoticeLine extends ConsumerWidget {
  const _NoticeLine(this.n);
  final ClinicNotice n;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final text = switch (n.kind) {
      'reminder_1h' => tr('Reminder: your visit is in about 1 hour.'),
      'reminder_24h' => tr('Reminder: your visit is tomorrow.'),
      _ => tr('The clinic changed this visit. Reason: {reason}', {'reason': '${n.data['reason'] ?? '—'}'}),
    };
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Material(
        color: EggColors.visits.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
          child: Row(children: [
            Icon(n.kind.startsWith('reminder') ? Icons.notifications_active_rounded : Icons.info_rounded,
                color: EggColors.visits),
            const SizedBox(width: 10),
            Expanded(child: Text(text, key: Key('notice-${n.id}'), style: theme.textTheme.bodyLarge)),
            TextButton(
              onPressed: () async {
                await ref.read(clinicApiProvider)?.markNoticeRead(n.id);
                refreshClinic(ref);
              },
              child: Text(tr('OK')),
            ),
          ]),
        ),
      ),
    );
  }
}

class _OfferedTimes extends ConsumerWidget {
  const _OfferedTimes(this.a, {this.noticeId});
  final Appointment a;
  final String? noticeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final offers = ref.watch(offeredSlotsProvider((a.doctorId, a.start)));
    return AsyncBody(
      offers,
      onRetry: () => ref.invalidate(offeredSlotsProvider((a.doctorId, a.start))),
      data: (slots) => slots.isEmpty
          ? Text(tr('No free times soon. Please call the clinic.'))
          : Wrap(spacing: 10, runSpacing: 10, children: [
              for (final s in slots)
                ActionChip(
                  key: Key('offer-${s.start.toIso8601String()}'),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                  label: Text('${fmtDay(s.start)} ${fmtTime(s.start)}', style: const TextStyle(fontSize: 17)),
                  onPressed: a.doctor == null
                      ? null
                      : () => Navigator.of(context).push(MaterialPageRoute(
                            builder: (_) => ConfirmBookingPage(doctor: a.doctor!, slot: s, noticeId: noticeId),
                          )),
                ),
            ]),
    );
  }
}

class _PastRow extends StatelessWidget {
  const _PastRow(this.a);
  final Appointment a;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ClinicCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${fmtDay(a.start)} · ${fmtTime(a.start)}', style: theme.textTheme.titleMedium),
            Text(a.doctor?.name ?? '', style: theme.textTheme.bodyMedium),
          ]),
        ),
        StatusChip(a.status),
      ]),
    );
  }
}
