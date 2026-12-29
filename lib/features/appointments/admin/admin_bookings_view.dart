import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n.dart';
import '../../../core/theme.dart';
import '../clinic_providers.dart';
import '../clinic_time.dart';
import '../models.dart';
import '../widgets/clinic_widgets.dart';

enum BookingRange { today, week, month }

typedef BookingQuery = ({BookingRange range, String? doctorId, String? status});

final adminBookingsProvider = FutureProvider.autoDispose.family<List<Appointment>, BookingQuery>((ref, q) {
  ref.watch(clinicSessionProvider);
  final start = bangkokDayStart(DateTime.now());
  final days = switch (q.range) {
    BookingRange.today => 1,
    BookingRange.week => 7,
    BookingRange.month => 31,
  };
  return ref.watch(clinicApiProvider)!.appointments(
        from: start,
        to: start.add(Duration(days: days)),
        doctorId: q.doctorId,
        status: q.status,
      );
});

final auditProvider = FutureProvider.autoDispose.family<List<AuditEntry>, String?>((ref, appointmentId) {
  ref.watch(clinicSessionProvider);
  return ref.watch(clinicApiProvider)!.auditLog(appointmentId: appointmentId, limit: appointmentId == null ? 15 : 50);
});

class AdminBookingsView extends ConsumerStatefulWidget {
  const AdminBookingsView({super.key});

  @override
  ConsumerState<AdminBookingsView> createState() => _AdminBookingsViewState();
}

class _AdminBookingsViewState extends ConsumerState<AdminBookingsView> {
  BookingRange _range = BookingRange.today;
  String? _doctor;
  String? _status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final q = (range: _range, doctorId: _doctor, status: _status);
    final list = ref.watch(adminBookingsProvider(q));
    final doctors = ref.watch(allDoctorsProvider).value ?? const <Doctor>[];
    final audit = ref.watch(auditProvider(null));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SegmentedButton<BookingRange>(
        showSelectedIcon: false,
        style: SegmentedButton.styleFrom(minimumSize: const Size(0, 52)),
        segments: [
          ButtonSegment(value: BookingRange.today, label: Text(tr('Today'))),
          ButtonSegment(value: BookingRange.week, label: Text(tr('This week'))),
          ButtonSegment(value: BookingRange.month, label: Text(tr('30 days'))),
        ],
        selected: {_range},
        onSelectionChanged: (s) => setState(() => _range = s.first),
      ),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(
          child: DropdownButtonFormField<String?>(
            initialValue: _doctor,
            isExpanded: true,
            decoration: InputDecoration(labelText: tr('Doctor')),
            items: [
              DropdownMenuItem(value: null, child: Text(tr('All doctors'))),
              for (final d in doctors) DropdownMenuItem(value: d.id, child: Text(d.name, overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (v) => setState(() => _doctor = v),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: DropdownButtonFormField<String?>(
            initialValue: _status,
            isExpanded: true,
            decoration: InputDecoration(labelText: tr('Status')),
            items: [
              DropdownMenuItem(value: null, child: Text(tr('All statuses'))),
              for (final s in AppointmentStatus.values) DropdownMenuItem(value: s.db, child: Text(s.label)),
            ],
            onChanged: (v) => setState(() => _status = v),
          ),
        ),
      ]),
      const SizedBox(height: 14),
      AsyncBody(
        list,
        onRetry: () => ref.invalidate(adminBookingsProvider(q)),
        data: (items) => items.isEmpty
            ? Padding(padding: const EdgeInsets.all(20), child: Text(tr('No bookings.'), textAlign: TextAlign.center))
            : Column(children: [
                for (final a in items)
                  ClinicCard(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => OverridePage(appointment: a))),
                    child: Row(children: [
                      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(fmtTime(a.start), style: theme.textTheme.titleMedium),
                        if (_range != BookingRange.today) Text(fmtDay(a.start), style: theme.textTheme.bodySmall),
                      ]),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text('${a.shortPatientName} → ${a.doctor?.name ?? ''}',
                            style: theme.textTheme.bodyLarge, maxLines: 2, overflow: TextOverflow.ellipsis),
                      ),
                      StatusChip(a.status),
                    ]),
                  ),
              ]),
      ),
      const SizedBox(height: 20),
      Text(tr('Audit log (latest)'), style: theme.textTheme.titleMedium),
      const SizedBox(height: 8),
      AsyncBody(audit, onRetry: () => ref.invalidate(auditProvider(null)), data: (rows) => AuditList(rows)),
    ]);
  }
}

class AuditList extends StatelessWidget {
  const AuditList(this.rows, {super.key});
  final List<AuditEntry> rows;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (rows.isEmpty) return Text(tr('Nothing here yet.'));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final r in rows)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text(
            [
              '${fmtDay(r.at)} ${fmtTime(r.at)}',
              r.actorName ?? r.actorRole ?? '',
              if (r.patientName != null) r.patientName!,
              r.change,
              if ((r.note ?? '').isNotEmpty) '"${r.note}"',
            ].join(' · '),
            style: theme.textTheme.bodyMedium,
          ),
        ),
    ]);
  }
}

/// Admin override: move the time, change the status or cancel, with a reason.
class OverridePage extends ConsumerStatefulWidget {
  const OverridePage({super.key, required this.appointment});
  final Appointment appointment;

  @override
  ConsumerState<OverridePage> createState() => _OverridePageState();
}

class _OverridePageState extends ConsumerState<OverridePage> {
  String _action = 'move';
  Slot? _newSlot;
  AppointmentStatus? _newStatus;
  final _reason = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  bool get _ready =>
      _reason.text.trim().isNotEmpty &&
      switch (_action) {
        'move' => _newSlot != null,
        'status' => _newStatus != null && _newStatus != widget.appointment.status,
        _ => true,
      };

  Future<void> _save() async {
    setState(() => _busy = true);
    final api = ref.read(clinicApiProvider)!;
    final ok = await runClinicAction(
      context,
      () => api.adminOverride(widget.appointment.id,
          action: _action, reason: _reason.text.trim(), newStart: _newSlot?.start, newStatus: _newStatus),
      done: tr('Override saved.'),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      ref.invalidate(adminBookingsProvider);
      ref.invalidate(auditProvider);
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final a = widget.appointment;
    final slots = ref.watch(freeSlotsProvider(a.doctorId));
    final audit = ref.watch(auditProvider(a.id));
    return ClinicScaffold(
      title: tr('Override'),
      body: [
        ClinicCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(a.shownPatientName, style: theme.textTheme.titleLarge)),
              StatusChip(a.status),
            ]),
            Text('${a.doctor?.name ?? ''} · ${fmtWhen(a.start)}', style: theme.textTheme.titleMedium),
            if (a.patientPhone != null) Text(tr('Phone: {phone}', {'phone': a.patientPhone}), style: theme.textTheme.bodyMedium),
            if ((a.reason ?? '').isNotEmpty) Text(a.reason!, style: theme.textTheme.bodyMedium),
          ]),
        ),
        SegmentedButton<String>(
          showSelectedIcon: false,
          style: SegmentedButton.styleFrom(minimumSize: const Size(0, 52)),
          segments: [
            ButtonSegment(value: 'move', label: Text(tr('Move time'))),
            ButtonSegment(value: 'status', label: Text(tr('Change status'))),
            ButtonSegment(value: 'cancel', label: Text(tr('Cancel'))),
          ],
          selected: {_action},
          onSelectionChanged: (s) => setState(() => _action = s.first),
        ),
        const SizedBox(height: 14),
        if (_action == 'move')
          AsyncBody(
            slots,
            onRetry: () => ref.invalidate(freeSlotsProvider(a.doctorId)),
            data: (list) => DropdownButtonFormField<Slot>(
              initialValue: _newSlot,
              isExpanded: true,
              decoration: InputDecoration(labelText: tr('New time')),
              items: [
                for (final s in list.take(200))
                  DropdownMenuItem(value: s, child: Text('${fmtDay(s.start)}, ${fmtTime(s.start)}')),
              ],
              onChanged: (v) => setState(() => _newSlot = v),
            ),
          ),
        if (_action == 'status')
          DropdownButtonFormField<AppointmentStatus>(
            initialValue: _newStatus,
            decoration: InputDecoration(labelText: tr('New status')),
            items: [
              for (final s in AppointmentStatus.values.where((s) => s != AppointmentStatus.rescheduled))
                DropdownMenuItem(value: s, child: Text(s.label)),
            ],
            onChanged: (v) => setState(() => _newStatus = v),
          ),
        if (_action == 'cancel')
          Text(tr('The patient is told and offered the next 3 free times.'), style: theme.textTheme.bodyMedium),
        const SizedBox(height: 12),
        TextField(
          key: const Key('override-reason'),
          controller: _reason,
          maxLength: 200,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(labelText: tr('Reason'), hintText: tr('For example: patient called the clinic')),
        ),
        FilledButton.icon(
          key: const Key('save-override'),
          style: FilledButton.styleFrom(backgroundColor: EggColors.visits),
          onPressed: _busy || !_ready ? null : _save,
          icon: const Icon(Icons.save_rounded),
          label: Text(tr('Save override')),
        ),
        const SizedBox(height: 24),
        Text(tr('History of this booking'), style: theme.textTheme.titleMedium),
        AsyncBody(audit, onRetry: () => ref.invalidate(auditProvider(a.id)), data: (rows) => AuditList(rows)),
      ],
    );
  }
}
