import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'data/db/app_database.dart';
import 'data/providers.dart';
import 'features/appointments/clinic_api.dart';
import 'features/appointments/clinic_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Optional local secrets (Gemini key). Missing file is fine: the app then
  // uses its offline activity bank. Never loaded on the web: a shared web
  // link would expose the key to anyone.
  if (!kIsWeb) {
    await dotenv.load(fileName: 'env/.env', isOptional: true);
  }

  final prefs = await SharedPreferences.getInstance();
  final db = kIsWeb ? null : await AppDatabase.open();

  // Doctor appointments: only when this build has a clinic set up.
  final clinic = await initClinic();

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        if (db != null) appDatabaseProvider.overrideWithValue(db),
        if (clinic) clinicReadyProvider.overrideWithValue(true),
      ],
      child: const EggBuddyApp(),
    ),
  );
}
