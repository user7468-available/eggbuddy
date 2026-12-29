import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:egg_buddy/core/i18n.dart';
import 'package:egg_buddy/core/theme.dart';
import 'package:egg_buddy/data/prefs/prefs_repositories.dart';
import 'package:egg_buddy/data/providers.dart';
import 'package:egg_buddy/features/appointments/appointments_page.dart';
import 'package:egg_buddy/features/appointments/clinic_providers.dart';
import 'package:egg_buddy/features/appointments/clinic_time.dart';
import 'package:egg_buddy/features/appointments/models.dart';
import 'package:egg_buddy/features/appointments/next_visit_card.dart';

import 'support/fake_clinic.dart';

Future<void> pumpClinic(WidgetTester tester, FakeClinic fake, Widget home, {bool ready = true}) async {
  SharedPreferences.setMockInitialValues({});
  final sp = await SharedPreferences.getInstance();
  await initializeDateFormatting();
  appLanguage = AppLanguage.en;
  tester.view.physicalSize = const Size(520, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(sp),
      authRepositoryProvider.overrideWithValue(PrefsAuthRepository(sp)),
      eventRepositoryProvider.overrideWithValue(PrefsEventRepository(sp)),
      clinicApiProvider.overrideWithValue(ready ? fake : null),
    ],
    child: MaterialApp(theme: AppTheme.light(), home: home),
  ));
  await tester.pumpAndSettle();
}

Appointment visitIn(Duration d, {String id = 'v1'}) {
  final start = DateTime.now().toUtc().add(d);
  return Appointment(
    id: id,
    doctorId: 'doc1',
    patientId: 'p1',
    start: start,
    end: start.add(const Duration(minutes: 15)),
    status: AppointmentStatus.booked,
    doctor: FakeClinic.anan,
  );
}

void main() {
  testWidgets('Home card: Book a doctor opens the clinic sign-in; consent is required', (tester) async {
    final fake = FakeClinic();
    await pumpClinic(tester, fake, const Scaffold(body: SingleChildScrollView(child: NextVisitCard())));
    expect(find.text('Next doctor visit'), findsOneWidget);

    await tester.tap(find.byKey(const Key('book-doctor')));
    await tester.pumpAndSettle();
    expect(find.text('Connect to Sukjai Clinic'), findsOneWidget);
    expect(find.byKey(const Key('clinic-staff')), findsOneWidget);

    await tester.tap(find.byKey(const Key('clinic-toggle-create')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('clinic-name')), 'Malee Jaidee');
    await tester.enterText(find.byKey(const Key('clinic-phone')), '0891110001');
    await tester.enterText(find.byKey(const Key('clinic-email')), 'malee@example.com');
    await tester.enterText(find.byKey(const Key('clinic-password')), 'Test1234!');
    await tester.pumpAndSettle();

    final submit = find.byKey(const Key('clinic-submit'));
    expect(tester.widget<ButtonStyleButton>(submit).onPressed, isNull, reason: 'no account without consent');

    await tester.tap(find.byKey(const Key('clinic-consent')));
    await tester.pumpAndSettle();
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(fake.calls, contains('signUp:true'));
    expect(find.text('Find a doctor'), findsOneWidget, reason: 'patients land on the doctor list');
  });

  testWidgets('Builds without a clinic say so', (tester) async {
    await pumpClinic(tester, FakeClinic(), const Scaffold(body: SingleChildScrollView(child: NextVisitCard())),
        ready: false);
    expect(find.text('Doctor appointments are not set up on this version of EggBuddy yet.'), findsOneWidget);
  });

  testWidgets('Patient books a free time and sees it in My visits', (tester) async {
    final fake = FakeClinic(me: FakeClinic.patient);
    await pumpClinic(tester, fake, const AppointmentsPage());
    expect(find.text('Dr. Anan Chaiyaporn'), findsOneWidget);

    await tester.tap(find.text('Dr. Anan Chaiyaporn'));
    await tester.pumpAndSettle();
    final first = (await fake.nextFreeSlots('doc1', DateTime.now(), count: 1)).first;
    await tester.tap(find.text(fmtTime(first.start)).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('times-continue')));
    await tester.pumpAndSettle();
    expect(find.text('Confirm booking'), findsWidgets);

    await tester.enterText(find.byKey(const Key('booking-reason')), 'Knee pain when walking');
    await tester.tap(find.byKey(const Key('confirm-booking')));
    await tester.pumpAndSettle();
    expect(fake.calls.where((c) => c.startsWith('book:')), hasLength(1));
    expect(fake.store.single.reason, 'Knee pain when walking');
    expect(find.text('My appointments'), findsOneWidget);
    expect(find.text(fmtWhen(first.start)), findsOneWidget);
    expect(find.text('Booked'), findsOneWidget);
  });

  testWidgets('Losing the race to the same time shows a friendly message', (tester) async {
    final fake = FakeClinic(me: FakeClinic.patient)..loseNextRace = true;
    await pumpClinic(tester, fake, const AppointmentsPage());
    await tester.tap(find.text('Dr. Anan Chaiyaporn'));
    await tester.pumpAndSettle();
    final first = (await fake.nextFreeSlots('doc1', DateTime.now(), count: 1)).first;
    await tester.tap(find.text(fmtTime(first.start)).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('times-continue')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-booking')));
    await tester.pumpAndSettle();
    expect(find.text('This time is gone'), findsOneWidget);
    expect(find.text('Sorry, this time was just booked. Please choose another.'), findsOneWidget);
    expect(fake.store, isEmpty);
    await tester.tap(find.text('Choose another time').last);
    await tester.pumpAndSettle();
    expect(find.text('Choose a time'), findsOneWidget, reason: 'back on the times list');
  });

  testWidgets('Cancel works before the cutoff; after it, "please call the clinic"', (tester) async {
    final fake = FakeClinic(me: FakeClinic.patient)
      ..store.addAll([
        visitIn(const Duration(minutes: 70), id: 'soon'),
        visitIn(const Duration(days: 2), id: 'later'),
      ]);
    await pumpClinic(tester, fake, const AppointmentsPage(tab: PatientTab.visits));
    expect(find.text('My appointments'), findsOneWidget);

    // 70 minutes left, cutoff 2 h: no cancel button, call the clinic instead.
    expect(find.byKey(const Key('cancel-soon')), findsNothing);
    expect(find.textContaining('Please call the clinic: 02-123-4567'), findsOneWidget);
    expect(find.text('Call clinic'), findsOneWidget);

    await tester.tap(find.byKey(const Key('cancel-later')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel visit'));
    await tester.pumpAndSettle();
    expect(fake.calls, contains('cancel:later'));
    expect(find.text('Your visit was cancelled.'), findsOneWidget);
  });

  testWidgets('Doctor cancelled: the patient is offered the next 3 free times', (tester) async {
    final cancelled = visitIn(const Duration(days: 1), id: 'dc');
    final fake = FakeClinic(me: FakeClinic.patient)
      ..store.add(Appointment(
        id: 'dc',
        doctorId: 'doc1',
        patientId: 'p1',
        start: cancelled.start,
        end: cancelled.end,
        status: AppointmentStatus.cancelledByDoctor,
        cancelReason: 'Medical conference',
        doctor: FakeClinic.anan,
      ))
      ..noticesList.add(ClinicNotice(id: 'n1', kind: 'doctor_cancelled', createdAt: DateTime.now(), appointmentId: 'dc'));
    await pumpClinic(tester, fake, const AppointmentsPage(tab: PatientTab.visits));
    expect(find.text('Sorry! Reason: Medical conference'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w.key is ValueKey && '${(w.key as ValueKey).value}'.startsWith('offer-')),
        findsNWidgets(3));
  });

  testWidgets('A reminder shows on the visit card until it is dismissed', (tester) async {
    final soon = visitIn(const Duration(minutes: 50), id: 'r1');
    final fake = FakeClinic(me: FakeClinic.patient)
      ..store.add(soon)
      ..noticesList.add(ClinicNotice(id: 'n2', kind: 'reminder_1h', createdAt: DateTime.now(), appointmentId: 'r1'));
    await pumpClinic(tester, fake, const AppointmentsPage(tab: PatientTab.visits));
    expect(find.text('Reminder: your visit is in about 1 hour.'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(fake.calls, contains('read:n2'));
  });

  testWidgets('Each role lands on its own screens', (tester) async {
    await pumpClinic(tester, FakeClinic(me: FakeClinic.doctorProfile), const AppointmentsPage());
    expect(find.text('Today'), findsWidgets);
    expect(find.text('Block time'), findsWidgets);
    expect(find.text('Dr. Anan Chaiyaporn'), findsOneWidget);
    expect(find.text('Find a doctor'), findsNothing);

    await pumpClinic(tester, FakeClinic(me: FakeClinic.adminProfile), const AppointmentsPage());
    expect(find.text('All bookings'), findsOneWidget);
    expect(find.text('Departments'), findsWidgets);
  });
}
