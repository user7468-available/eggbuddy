import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n.dart';
import '../../../core/theme.dart';
import '../appointments_page.dart';
import '../widgets/clinic_widgets.dart';
import '../clinic_providers.dart';
import 'admin_bookings_view.dart';
import 'admin_doctors_view.dart';
import 'admin_settings_view.dart';

enum AdminTab { doctors, departments, bookings, settings }

/// Clinic admin side of Appointments.
class AdminShell extends ConsumerStatefulWidget {
  const AdminShell({super.key});

  @override
  ConsumerState<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends ConsumerState<AdminShell> {
  AdminTab _tab = AdminTab.bookings;

  @override
  Widget build(BuildContext context) {
    final title = switch (_tab) {
      AdminTab.doctors => tr('Doctors'),
      AdminTab.departments => tr('Departments'),
      AdminTab.bookings => tr('All bookings'),
      AdminTab.settings => tr('Clinic settings'),
    };
    return ClinicScaffold(
      title: title,
      actions: const [ClinicAccountButton(), SizedBox(width: 8)],
      onRefresh: () async {
        ref.invalidate(allDoctorsProvider);
        ref.invalidate(departmentsProvider);
        ref.invalidate(adminBookingsProvider);
        ref.invalidate(auditProvider);
        ref.invalidate(clinicSettingsProvider);
      },
      body: [
        switch (_tab) {
          AdminTab.doctors => const AdminDoctorsView(),
          AdminTab.departments => const AdminDepartmentsView(),
          AdminTab.bookings => const AdminBookingsView(),
          AdminTab.settings => const AdminSettingsView(),
        },
      ],
      bottom: NavigationBar(
        selectedIndex: _tab.index,
        indicatorColor: EggColors.visits.withValues(alpha: 0.25),
        onDestinationSelected: (i) => setState(() => _tab = AdminTab.values[i]),
        destinations: [
          NavigationDestination(icon: const Icon(Icons.person_rounded), label: tr('Doctors')),
          NavigationDestination(icon: const Icon(Icons.label_rounded), label: tr('Departments')),
          NavigationDestination(icon: const Icon(Icons.list_alt_rounded), label: tr('Bookings')),
          NavigationDestination(icon: const Icon(Icons.tune_rounded), label: tr('Settings')),
        ],
      ),
    );
  }
}
