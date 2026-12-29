import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n.dart';
import '../booking_rules.dart';
import '../clinic_api.dart';
import '../clinic_providers.dart';
import '../clinic_time.dart';
import '../models.dart';
import '../visit_log.dart';
import '../widgets/clinic_widgets.dart';

/// Last check before booking (or moving) a visit.
class ConfirmBookingPage extends ConsumerStatefulWidget {
  const ConfirmBookingPage({super.key, required this.doctor, required this.slot, this.rescheduling, this.noticeId});
  final Doctor doctor;
  final Slot slot;
  final Appointment? rescheduling;

  /// The "doctor cancelled" notice this rebooking answers (marked read).
  final String? noticeId;

  @override
  ConsumerState<ConfirmBookingPage> createState() => _ConfirmBookingPageState();
}

class _ConfirmBookingPageState extends ConsumerState<ConfirmBookingPage> {
  late final _reason = TextEditingController(text: widget.rescheduling?.reason ?? '');
  bool _busy = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    final api = ref.read(clinicApiProvider)!;
    final moving = widget.rescheduling;
    setState(() => _busy = true);
    try {
      if (moving == null) {
        await api.book(widget.doctor.id, widget.slot.start, _reason.text);
        await logVisit(ref, 'Doctor visit booked', widget.doctor, widget.slot.start);
        if (widget.noticeId != null) await api.markNoticeRead(widget.noticeId!);
      } else {
        await api.reschedule(moving.id, widget.slot.start);
        await logVisit(ref, 'Doctor visit moved', widget.doctor, widget.slot.start);
      }
      if (!mounted) return;
      refreshClinic(ref);
      ref.read(patientTabProvider.notifier).go(PatientTab.visits);
      showClinicMessage(context, moving == null ? tr('Booked! We will remind you before the visit.') : tr('Your visit was moved.'));
      Navigator.of(context).popUntil((r) => r.settings.name == appointmentsRoute || r.isFirst);
    } on ClinicException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      if (e.code == 'SLOT_TAKEN') {
        ref.invalidate(freeSlotsProvider(widget.doctor.id));
        await showDialog<void>(
          context: context,
          builder: (d) => AlertDialog(
            title: Text(tr('This time is gone')),
            content: Text(e.message),
            actions: [FilledButton(onPressed: () => Navigator.pop(d), child: Text(tr('Choose another time')))],
          ),
        );
        if (mounted) Navigator.of(context).pop();
      } else {
        showClinicMessage(context, e.message);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = ref.watch(clinicSettingsProvider).value ?? const ClinicSettings();
    final d = widget.doctor;
    final s = widget.slot;
    final deadline = changeDeadline(s.start, settings.cancelCutoffMinutes);
    final cutoffText = settings.cancelCutoffMinutes % 60 == 0
        ? tr('{n} hours', {'n': settings.cancelCutoffMinutes ~/ 60})
        : tr('{n} minutes', {'n': settings.cancelCutoffMinutes});

    Widget row(IconData icon, String label, String value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            Icon(icon, size: 28, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(width: 12),
            SizedBox(width: 80, child: Text(label, style: theme.textTheme.bodyMedium)),
            Expanded(child: Text(value, style: theme.textTheme.titleMedium)),
          ]),
        );

    return ClinicScaffold(
      title: widget.rescheduling == null ? tr('Confirm booking') : tr('Confirm new time'),
      body: [
        ClinicCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              InitialsAvatar(d.initials),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(d.name, style: theme.textTheme.titleLarge),
                  Text(d.department?.name ?? '', style: theme.textTheme.bodyMedium),
                ]),
              ),
            ]),
            const Divider(height: 26),
            row(Icons.calendar_month_rounded, tr('Date'), fmtDayYear(s.start)),
            row(Icons.schedule_rounded, tr('Time'), '${fmtTime(s.start)} – ${fmtTime(s.end)}'),
            row(Icons.place_rounded, tr('Place'), settings.clinicName),
            if (widget.rescheduling != null)
              row(Icons.history_rounded, tr('Was'), fmtWhen(widget.rescheduling!.start)),
          ]),
        ),
        if (widget.rescheduling == null) ...[
          TextField(
            key: const Key('booking-reason'),
            controller: _reason,
            maxLength: maxReasonLength,
            minLines: 2,
            maxLines: 4,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: tr('Reason for visit (short, optional)'),
              hintText: tr('For example: knee pain when walking'),
              helperText: tr('Please do not write medical records here.'),
            ),
          ),
          const SizedBox(height: 10),
        ],
        Text(
          [
            if (settings.reminder24h || settings.reminder1h) tr('We will remind you before the visit.'),
            tr('You can cancel or change this up to {cutoff} before (until {deadline}).',
                {'cutoff': cutoffText, 'deadline': '${fmtDay(deadline)}, ${fmtTime(deadline)}'}),
          ].join(' '),
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          key: const Key('confirm-booking'),
          onPressed: _busy || validateReason(_reason.text) != null ? null : _confirm,
          icon: _busy
              ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 3))
              : const Icon(Icons.check_circle_rounded),
          label: Text(widget.rescheduling == null ? tr('Confirm booking') : tr('Move my visit')),
        ),
        const SizedBox(height: 10),
        OutlinedButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: Text(tr('Choose another time')),
        ),
      ],
    );
  }
}
