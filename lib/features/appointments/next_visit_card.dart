import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../core/widgets/decor.dart';
import 'appointments_page.dart';
import 'booking_rules.dart';
import 'clinic_providers.dart';
import 'clinic_time.dart';
import 'models.dart';
import 'widgets/clinic_widgets.dart';

/// Home tab: "Next doctor visit" card and the Book a doctor button.
class NextVisitCard extends ConsumerWidget {
  const NextVisitCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final ready = ref.watch(clinicApiProvider) != null;
    final profile = ready ? ref.watch(clinicSessionProvider).value : null;

    // Clinic staff get a shortcut to their screens instead.
    if (profile != null && profile.role != ClinicRole.patient) {
      return FeatureTile(
        key: const Key('clinic-work'),
        icon: Icons.medical_services_rounded,
        color: EggColors.visits,
        title: profile.role == ClinicRole.doctor ? tr('My clinic schedule') : tr('Clinic admin'),
        subtitle: tr('Signed in as {name}', {'name': profile.fullName}),
        onTap: () => openAppointments(context),
      );
    }

    final visits = profile == null ? const <Appointment>[] : ref.watch(myAppointmentsProvider).value ?? const [];
    final next = nextVisit(visits, DateTime.now());

    return ClinicCard(
      key: const Key('next-visit-card'),
      onTap: next == null ? null : () => openAppointments(context, tab: PatientTab.visits, appointmentId: next.id),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const IconCircle(Icons.medical_services_rounded, size: 52),
          const SizedBox(width: 14),
          Expanded(child: Text(tr('Next doctor visit'), style: theme.textTheme.titleLarge)),
          if (next != null) StatusChip(next.status),
        ]),
        const SizedBox(height: 10),
        if (next != null) ...[
          Text(fmtWhen(next.start), style: theme.textTheme.headlineSmall),
          Text(
            [
              next.doctor?.name ?? '',
              next.doctor?.department?.name ?? '',
              fmtCountdown(next.start),
            ].where((s) => s.isNotEmpty).join(' · '),
            style: theme.textTheme.bodyLarge,
          ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => openAppointments(context, tab: PatientTab.visits, appointmentId: next.id),
              child: Text(tr('See details')),
            ),
          ),
        ] else
          Text(
            !ready
                ? tr('Doctor appointments are not set up on this version of EggBuddy yet.')
                : profile == null
                    ? tr('Book a visit with the clinic. You connect your clinic account once.')
                    : tr('No upcoming visits.'),
            style: theme.textTheme.bodyLarge,
          ),
        const SizedBox(height: 10),
        FilledButton.icon(
          key: const Key('book-doctor'),
          style: FilledButton.styleFrom(backgroundColor: EggColors.visits, foregroundColor: Colors.white),
          onPressed: () => openAppointments(context),
          icon: const Icon(Icons.calendar_month_rounded),
          label: Text(tr('Book a doctor')),
        ),
      ]),
    );
  }
}
