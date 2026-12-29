import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';
import 'admin/admin_shell.dart';
import 'clinic_api.dart';
import 'clinic_providers.dart';
import 'clinic_sign_in_page.dart';
import 'doctor/doctor_shell.dart';
import 'models.dart';
import 'patient/patient_home.dart';
import 'widgets/clinic_widgets.dart';

/// Opens the Appointments section from the Home card. Each role lands on
/// its own screens: patients book, doctors see their schedule, admins
/// manage the clinic.
Future<void> openAppointments(BuildContext context, {PatientTab tab = PatientTab.doctors, String? appointmentId}) =>
    Navigator.of(context).push(MaterialPageRoute(
      settings: const RouteSettings(name: appointmentsRoute),
      builder: (_) => AppointmentsPage(tab: tab, appointmentId: appointmentId),
    ));

class AppointmentsPage extends ConsumerWidget {
  const AppointmentsPage({super.key, this.tab = PatientTab.doctors, this.appointmentId});
  final PatientTab tab;
  final String? appointmentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(clinicApiProvider) == null) return const ClinicNotSetUpPage();
    final session = ref.watch(clinicSessionProvider);
    return switch (session) {
      AsyncData(value: null) => const ClinicSignInPage(),
      AsyncData(:final value?) => switch (value.role) {
          ClinicRole.patient => PatientHome(initialTab: tab, openAppointmentId: appointmentId),
          ClinicRole.doctor => const DoctorShell(),
          ClinicRole.admin => const AdminShell(),
        },
      AsyncError(:final error) => ClinicScaffold(
          title: tr('Doctor visits'),
          body: [
            ClinicErrorBox(error, onRetry: () => ref.invalidate(clinicSessionProvider)),
            OutlinedButton.icon(
              onPressed: () => ref.read(clinicSessionProvider.notifier).signOut(),
              icon: const Icon(Icons.logout_rounded),
              label: Text(tr('Sign out of the clinic')),
            ),
          ],
        ),
      _ => Scaffold(appBar: AppBar(title: Text(tr('Doctor visits'))), body: const ClinicLoading()),
    };
  }
}

/// Builds without SUPABASE_URL / SUPABASE_ANON_KEY (and the web version).
class ClinicNotSetUpPage extends StatelessWidget {
  const ClinicNotSetUpPage({super.key});

  @override
  Widget build(BuildContext context) => ClinicScaffold(
        title: tr('Doctor visits'),
        body: [
          ClinicCard(
            child: Row(children: [
              const IconCircle(Icons.medical_services_rounded),
              const SizedBox(width: 14),
              Expanded(
                child: Text(tr('Doctor appointments are not set up on this version of EggBuddy yet.'),
                    style: Theme.of(context).textTheme.bodyLarge),
              ),
            ]),
          ),
        ],
      );
}

/// App-bar button: who is signed in to the clinic, sign out, and (for
/// patients) edit details or delete the clinic account.
class ClinicAccountButton extends ConsumerWidget {
  const ClinicAccountButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => IconButton(
        key: const Key('clinic-account'),
        tooltip: tr('Clinic account'),
        iconSize: 30,
        icon: const Icon(Icons.account_circle_rounded),
        onPressed: () => showClinicAccountSheet(context, ref),
      );
}

Future<void> showClinicAccountSheet(BuildContext context, WidgetRef ref) {
  final profile = ref.read(clinicSessionProvider).value;
  if (profile == null) return Future.value();
  final theme = Theme.of(context);
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(tr('Clinic account'), style: theme.textTheme.headlineSmall),
            const SizedBox(height: 6),
            Text(profile.fullName, style: theme.textTheme.titleMedium),
            if (profile.email != null) Text(profile.email!, style: theme.textTheme.bodyMedium),
            Text(switch (profile.role) {
              ClinicRole.patient => tr('Patient'),
              ClinicRole.doctor => tr('Doctor'),
              ClinicRole.admin => tr('Clinic admin'),
            }, style: theme.textTheme.bodyMedium),
            const SizedBox(height: 20),
            if (profile.role == ClinicRole.patient) ...[
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.pop(sheet);
                  _editDetails(context, ref, profile);
                },
                icon: const Icon(Icons.edit_rounded),
                label: Text(tr('Edit my name and phone')),
              ),
              const SizedBox(height: 12),
            ],
            OutlinedButton.icon(
              key: const Key('clinic-sign-out'),
              onPressed: () async {
                Navigator.pop(sheet);
                await ref.read(clinicSessionProvider.notifier).signOut();
              },
              icon: const Icon(Icons.logout_rounded),
              label: Text(tr('Sign out of the clinic')),
            ),
            if (profile.role == ClinicRole.patient) ...[
              const SizedBox(height: 12),
              TextButton.icon(
                key: const Key('clinic-delete'),
                style: TextButton.styleFrom(foregroundColor: theme.colorScheme.error),
                onPressed: () {
                  Navigator.pop(sheet);
                  _deleteAccount(context, ref);
                },
                icon: const Icon(Icons.delete_forever_rounded),
                label: Text(tr('Delete my clinic account')),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

Future<void> _editDetails(BuildContext context, WidgetRef ref, ClinicProfile p) async {
  final name = TextEditingController(text: p.fullName);
  final phone = TextEditingController(text: p.phone ?? '');
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(tr('Edit my name and phone')),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: name, maxLength: 120, decoration: InputDecoration(labelText: tr('Full name'))),
        TextField(
            controller: phone,
            maxLength: 30,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(labelText: tr('Phone'))),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('Back'))),
        FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(tr('Save'))),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  final api = ref.read(clinicApiProvider)!;
  if (await runClinicAction(context, () => api.updateMyProfile(fullName: name.text, phone: phone.text),
      done: tr('Saved'))) {
    await ref.read(clinicSessionProvider.notifier).reload();
  }
}

Future<void> _deleteAccount(BuildContext context, WidgetRef ref) async {
  final yes = await confirmDialog(
    context,
    title: tr('Delete my clinic account?'),
    body: tr(
        'Your name, phone and email are removed and upcoming visits are cancelled. Past visits stay in the clinic records without your name. EggBuddy itself is not affected.'),
    yes: tr('Delete'),
  );
  if (!yes || !context.mounted) return;
  final api = ref.read(clinicApiProvider)!;
  try {
    await api.deleteMyAccount();
    ref.invalidate(clinicSessionProvider);
    refreshClinic(ref);
    if (context.mounted) showClinicMessage(context, tr('Your clinic account was deleted.'));
  } on ClinicException catch (e) {
    if (context.mounted) showClinicMessage(context, e.message);
  }
}
