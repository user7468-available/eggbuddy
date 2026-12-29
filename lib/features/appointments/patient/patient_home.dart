import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n.dart';
import '../../../core/theme.dart';
import '../appointments_page.dart';
import '../clinic_providers.dart';
import '../clinic_time.dart';
import '../models.dart';
import '../widgets/clinic_widgets.dart';
import 'doctor_times_page.dart';
import 'my_visits_view.dart';

export '../clinic_providers.dart' show PatientTab;

/// Patient side of Appointments: find a doctor, and my visits.
class PatientHome extends ConsumerStatefulWidget {
  const PatientHome({super.key, this.initialTab = PatientTab.doctors, this.openAppointmentId});
  final PatientTab initialTab;
  final String? openAppointmentId;

  @override
  ConsumerState<PatientHome> createState() => _PatientHomeState();
}

class _PatientHomeState extends ConsumerState<PatientHome> {
  @override
  void initState() {
    super.initState();
    final tab = widget.openAppointmentId != null ? PatientTab.visits : widget.initialTab;
    Future.microtask(() => ref.read(patientTabProvider.notifier).go(tab));
  }

  @override
  Widget build(BuildContext context) {
    final tab = ref.watch(patientTabProvider);
    final body = switch (tab) {
      PatientTab.doctors => const _DoctorList(),
      PatientTab.visits => MyVisitsView(highlightId: widget.openAppointmentId),
    };
    return ClinicScaffold(
      title: tab == PatientTab.doctors ? tr('Find a doctor') : tr('My appointments'),
      actions: const [ClinicAccountButton(), SizedBox(width: 8)],
      onRefresh: () async {
        refreshClinic(ref);
        ref.invalidate(doctorsProvider);
        ref.invalidate(clinicSettingsProvider);
      },
      body: [body],
      bottom: NavigationBar(
        selectedIndex: tab.index,
        indicatorColor: EggColors.visits.withValues(alpha: 0.25),
        onDestinationSelected: (i) => ref.read(patientTabProvider.notifier).go(PatientTab.values[i]),
        destinations: [
          NavigationDestination(
              icon: const Icon(Icons.medical_services_rounded),
              selectedIcon: const Icon(Icons.medical_services_rounded, color: EggColors.visits),
              label: tr('Doctors')),
          NavigationDestination(
              key: const Key('tab-my-visits'),
              icon: const Icon(Icons.event_note_rounded),
              selectedIcon: const Icon(Icons.event_note_rounded, color: EggColors.visits),
              label: tr('My visits')),
        ],
      ),
    );
  }
}

class _DoctorList extends ConsumerStatefulWidget {
  const _DoctorList();

  @override
  ConsumerState<_DoctorList> createState() => _DoctorListState();
}

class _DoctorListState extends ConsumerState<_DoctorList> {
  String? _dept;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final depts = ref.watch(departmentsProvider);
    final doctors = ref.watch(doctorsProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const Key('doctor-search'),
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search_rounded),
            hintText: tr('Search by doctor name'),
          ),
          onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
        ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            _chip(null, tr('All')),
            for (final d in depts.value ?? const <Department>[]) _chip(d.id, d.name),
          ]),
        ),
        const SizedBox(height: 14),
        AsyncBody(
          doctors,
          onRetry: () => ref.invalidate(doctorsProvider),
          data: (list) {
            final shown = list
                .where((d) => _dept == null || d.departmentId == _dept)
                .where((d) =>
                    _query.isEmpty || d.nameEn.toLowerCase().contains(_query) || d.nameTh.contains(_query))
                .toList();
            if (shown.isEmpty) {
              return Padding(
                padding: const EdgeInsets.all(24),
                child: Text(tr('No doctors found.'), textAlign: TextAlign.center),
              );
            }
            return Column(children: [for (final d in shown) _DoctorCard(d)]);
          },
        ),
      ],
    );
  }

  Widget _chip(String? id, String label) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          label: Text(label, style: const TextStyle(fontSize: 17)),
          selected: _dept == id,
          selectedColor: EggColors.visits.withValues(alpha: 0.22),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          onSelected: (_) => setState(() => _dept = id),
        ),
      );
}

class _DoctorCard extends ConsumerWidget {
  const _DoctorCard(this.doctor);
  final Doctor doctor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final next = ref.watch(nextFreeSlotProvider(doctor.id));
    final nextText = switch (next) {
      AsyncData(value: final s?) => tr('Next free time: {when}', {'when': fmtWhen(s.start)}),
      AsyncData() => tr('No free times in the next weeks'),
      AsyncError() => '',
      _ => '…',
    };
    return ClinicCard(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => DoctorTimesPage(doctor: doctor))),
      child: Row(children: [
        InitialsAvatar(doctor.initials),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(doctor.name, style: theme.textTheme.titleMedium),
            Text(tr('{department} · {n} min visits', {'department': doctor.department?.name ?? '', 'n': doctor.slotMinutes}),
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            const SizedBox(height: 4),
            Text(nextText, style: theme.textTheme.bodyMedium?.copyWith(color: EggColors.leaf, fontWeight: FontWeight.w700)),
          ]),
        ),
        Icon(Icons.chevron_right_rounded, size: 34, color: theme.colorScheme.onSurfaceVariant),
      ]),
    );
  }
}
