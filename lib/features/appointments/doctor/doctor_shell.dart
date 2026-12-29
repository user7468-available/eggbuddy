import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/decor.dart';
import '../appointments_page.dart';
import '../clinic_providers.dart';
import '../clinic_time.dart';
import '../models.dart';
import '../widgets/clinic_widgets.dart';
import 'block_time_view.dart';
import 'history_view.dart';
import 'hours_editor.dart';

/// One doctor's bookings on one Bangkok day (doctor: own via RLS).
final doctorDayProvider =
    FutureProvider.autoDispose.family<List<Appointment>, (String, DateTime)>((ref, key) {
  ref.watch(clinicSessionProvider);
  final (doctorId, day) = key;
  final start = fromBangkok(day.year, day.month, day.day);
  return ref.watch(clinicApiProvider)!.appointments(
        doctorId: doctorId,
        from: start,
        to: start.add(const Duration(days: 1)),
      );
});

enum DoctorTab { today, hours, block, history }

/// Doctor side of Appointments.
class DoctorShell extends ConsumerStatefulWidget {
  const DoctorShell({super.key});

  @override
  ConsumerState<DoctorShell> createState() => _DoctorShellState();
}

class _DoctorShellState extends ConsumerState<DoctorShell> {
  DoctorTab _tab = DoctorTab.today;

  @override
  Widget build(BuildContext context) {
    final doctor = ref.watch(myDoctorProvider);
    final title = switch (_tab) {
      DoctorTab.today => tr('Today'),
      DoctorTab.hours => tr('Weekly hours'),
      DoctorTab.block => tr('Block time'),
      DoctorTab.history => tr('History'),
    };
    return ClinicScaffold(
      title: title,
      actions: const [ClinicAccountButton(), SizedBox(width: 8)],
      onRefresh: () async {
        ref.invalidate(doctorDayProvider);
        ref.invalidate(myDoctorProvider);
      },
      body: [
        AsyncBody(
          doctor,
          onRetry: () => ref.invalidate(myDoctorProvider),
          data: (d) => d == null
              ? ClinicCard(
                  child: Text(tr('This account is not linked to a doctor yet. Please ask the clinic admin.'),
                      style: Theme.of(context).textTheme.bodyLarge))
              : switch (_tab) {
                  DoctorTab.today => DayListView(doctor: d),
                  DoctorTab.hours => HoursEditor(doctor: d),
                  DoctorTab.block => BlockTimeView(doctor: d),
                  DoctorTab.history => HistoryView(doctor: d),
                },
        ),
      ],
      bottom: NavigationBar(
        selectedIndex: _tab.index,
        indicatorColor: EggColors.visits.withValues(alpha: 0.25),
        onDestinationSelected: (i) => setState(() => _tab = DoctorTab.values[i]),
        destinations: [
          NavigationDestination(icon: const Icon(Icons.today_rounded), label: tr('Today')),
          NavigationDestination(icon: const Icon(Icons.schedule_rounded), label: tr('Hours')),
          NavigationDestination(icon: const Icon(Icons.block_rounded), label: tr('Block time')),
          NavigationDestination(icon: const Icon(Icons.history_rounded), label: tr('History')),
        ],
      ),
    );
  }
}

/// A day of one doctor's bookings with Completed / No-show / Cancel.
/// Used by doctors (Today) and admins.
class DayListView extends ConsumerStatefulWidget {
  const DayListView({super.key, required this.doctor});
  final Doctor doctor;

  @override
  ConsumerState<DayListView> createState() => _DayListViewState();
}

class _DayListViewState extends ConsumerState<DayListView> {
  late DateTime _day = bangkokDate(DateTime.now());

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final key = (widget.doctor.id, _day);
    final list = ref.watch(doctorDayProvider(key));
    final today = bangkokDate(DateTime.now());
    final dayStart = fromBangkok(_day.year, _day.month, _day.day);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        IconButton.filledTonal(
          tooltip: tr('Previous day'),
          onPressed: () => setState(() => _day = _day.subtract(const Duration(days: 1))),
          icon: const Icon(Icons.chevron_left_rounded),
        ),
        Expanded(
          child: Column(children: [
            Text(_day == today ? tr('Today') : fmtDay(dayStart), style: theme.textTheme.titleLarge),
            Text(widget.doctor.name, style: theme.textTheme.bodyMedium),
          ]),
        ),
        IconButton.filledTonal(
          tooltip: tr('Next day'),
          onPressed: () => setState(() => _day = _day.add(const Duration(days: 1))),
          icon: const Icon(Icons.chevron_right_rounded),
        ),
      ]),
      const SizedBox(height: 14),
      AsyncBody(
        list,
        onRetry: () => ref.invalidate(doctorDayProvider(key)),
        data: (items) {
          final shown = items.where((a) => a.status != AppointmentStatus.rescheduled).toList();
          int count(AppointmentStatus s) => shown.where((a) => a.status == s).length;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Wrap(spacing: 8, runSpacing: 8, children: [
              StatusPill(label: tr('{n} booked', {'n': count(AppointmentStatus.booked)}), color: EggColors.sky),
              StatusPill(label: tr('{n} completed', {'n': count(AppointmentStatus.completed)}), color: EggColors.leaf),
              StatusPill(label: tr('{n} no-show', {'n': count(AppointmentStatus.noShow)}), color: const Color(0xFFD32F2F)),
            ]),
            const SizedBox(height: 14),
            if (shown.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(tr('No visits on this day.'), textAlign: TextAlign.center),
              ),
            for (final a in shown) _VisitRow(a, refresh: () => ref.invalidate(doctorDayProvider(key))),
          ]);
        },
      ),
    ]);
  }
}

class _VisitRow extends ConsumerWidget {
  const _VisitRow(this.a, {required this.refresh});
  final Appointment a;
  final VoidCallback refresh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final api = ref.read(clinicApiProvider)!;
    final canMark = a.isActive && !a.start.isAfter(DateTime.now().add(const Duration(minutes: 15)));
    return ClinicCard(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(fmtTime(a.start), style: theme.textTheme.titleLarge),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(a.shortPatientName, style: theme.textTheme.titleMedium),
              Text((a.reason ?? '').isEmpty ? '—' : a.reason!, style: theme.textTheme.bodyMedium),
            ]),
          ),
          StatusChip(a.status),
        ]),
        if (a.isActive) ...[
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (canMark) ...[
              FilledButton.tonalIcon(
                key: Key('done-${a.id}'),
                onPressed: () async {
                  if (await runClinicAction(context, () => api.markVisit(a.id, AppointmentStatus.completed))) refresh();
                },
                icon: const Icon(Icons.check_rounded),
                label: Text(tr('Completed')),
              ),
              FilledButton.tonalIcon(
                onPressed: () async {
                  if (await runClinicAction(context, () => api.markVisit(a.id, AppointmentStatus.noShow))) refresh();
                },
                icon: const Icon(Icons.close_rounded),
                label: Text(tr('No-show')),
              ),
            ],
            OutlinedButton.icon(
              key: Key('doctor-cancel-${a.id}'),
              onPressed: () async {
                final reason = await askReason(context,
                    title: tr('Cancel this visit?'),
                    hint: tr('Patients see this reason'),
                    confirm: tr('Cancel and tell the patient'));
                if (reason == null || !context.mounted) return;
                if (await runClinicAction(context, () => api.doctorCancel(a.id, reason),
                    done: tr('Cancelled. The patient was told and offered 3 new times.'))) {
                  refresh();
                }
              },
              icon: const Icon(Icons.event_busy_rounded),
              label: Text(tr('Cancel…')),
            ),
          ]),
        ],
      ]),
    );
  }
}
