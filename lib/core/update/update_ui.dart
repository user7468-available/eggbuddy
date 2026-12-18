import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../data/providers.dart';
import '../i18n.dart';
import 'release_info.dart';
import 'update_service.dart';

final updateServiceProvider = Provider<UpdateService>((ref) => UpdateService());

/// The installed app's version name, e.g. "1.2.0".
final appVersionProvider = FutureProvider<String>(
  (ref) async => (await PackageInfo.fromPlatform()).version,
);

/// Only phones can update; the web preview updates itself on reload.
bool get updatesSupported =>
    !kIsWeb && (Platform.isAndroid || Platform.isIOS);

const _lastCheckKey = 'update_last_check_ms';
const _snoozeVersionKey = 'update_snooze_version';
const _snoozeUntilKey = 'update_snooze_until_ms';

/// How often the automatic check on start-up may run.
const _autoCheckEvery = Duration(hours: 6);

/// How long "Later" hides the same version.
const _snoozeFor = Duration(days: 1);

/// Checks GitHub for a newer version and, if there is one, asks the user.
///
/// [manual] is true when the user tapped "Check for updates": then it always
/// checks and also says when the app is already up to date or offline.
Future<void> checkForUpdate(
  BuildContext context,
  WidgetRef ref, {
  required bool manual,
}) async {
  if (!updatesSupported) return;
  final prefs = ref.read(sharedPreferencesProvider);
  final now = DateTime.now().millisecondsSinceEpoch;

  if (!manual) {
    final last = prefs.getInt(_lastCheckKey) ?? 0;
    if (now - last < _autoCheckEvery.inMilliseconds) return;
  }
  await prefs.setInt(_lastCheckKey, now);

  final current = await ref.read(appVersionProvider.future);
  final release = await ref.read(updateServiceProvider).fetchLatest();
  if (!context.mounted) return;

  if (release == null) {
    if (manual) {
      _snack(context, tr('Couldn\'t check for updates. Is the internet on?'));
    }
    return;
  }
  if (!isNewer(release.version, current)) {
    if (manual) _snack(context, tr('EggBuddy is up to date ({version}).', {'version': current}));
    return;
  }
  if (!manual &&
      prefs.getString(_snoozeVersionKey) == release.version &&
      now < (prefs.getInt(_snoozeUntilKey) ?? 0)) {
    return;
  }

  final update = await _askToUpdate(context, release, current);
  if (!update) {
    await prefs.setString(_snoozeVersionKey, release.version);
    await prefs.setInt(_snoozeUntilKey, now + _snoozeFor.inMilliseconds);
    return;
  }
  if (!context.mounted || !Platform.isAndroid) return;
  await _downloadAndInstall(context, ref, release);
}

void _snack(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(text, style: const TextStyle(fontSize: 18)),
    ));
}

/// True if the user wants to update now (Android). On iPhone the app can't
/// update itself, so it only tells the user and returns false.
Future<bool> _askToUpdate(
    BuildContext context, ReleaseInfo release, String current) async {
  final ios = Platform.isIOS;
  final notes = release.notes.length > 400
      ? '${release.notes.substring(0, 400)}…'
      : release.notes;
  final result = await showDialog<bool>(
    context: context,
    builder: (context) {
      final theme = Theme.of(context);
      return AlertDialog(
        icon: const Icon(Icons.system_update_rounded, size: 48),
        title: Text(tr('A new EggBuddy is ready')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                  tr('Version {version}  (you have {current})',
                      {'version': release.version, 'current': current}),
                  style: theme.textTheme.titleMedium),
              if (notes.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(notes, style: theme.textTheme.bodyLarge),
              ],
              const SizedBox(height: 12),
              Text(
                ios
                    ? tr('On iPhone, ask your helper to install the new version for you.')
                    : tr('Your games, stars and settings are kept.'),
                style: theme.textTheme.bodyLarge,
              ),
            ],
          ),
        ),
        actions: [
          if (!ios)
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(tr('Later'), style: const TextStyle(fontSize: 18)),
            ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(140, 56)),
            onPressed: () => Navigator.of(context).pop(!ios),
            child: Text(ios ? tr('OK') : tr('Update now'),
                style: const TextStyle(fontSize: 18)),
          ),
        ],
      );
    },
  );
  return result ?? false;
}

Future<void> _downloadAndInstall(
    BuildContext context, WidgetRef ref, ReleaseInfo release) async {
  final service = ref.read(updateServiceProvider);
  final url = apkUrlFor(await service.supportedAbis(), release);
  if (!context.mounted) return;
  if (url == null) {
    _snack(context, tr('This update has no file for this phone.'));
    return;
  }

  final progress = ValueNotifier<double?>(null);
  final navigator = Navigator.of(context);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => PopScope(
      canPop: false,
      child: AlertDialog(
        title: Text(tr('Downloading update…')),
        content: ValueListenableBuilder<double?>(
          valueListenable: progress,
          builder: (context, p, _) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LinearProgressIndicator(value: p, minHeight: 12),
              const SizedBox(height: 12),
              Text(p == null ? tr('Please wait') : '${(p * 100).round()}%',
                  style: const TextStyle(fontSize: 20)),
            ],
          ),
        ),
      ),
    ),
  );

  try {
    final apk = await service.download(url, release.version,
        onProgress: (p) => progress.value = p);
    navigator.pop();
    await service.install(apk);
  } catch (_) {
    navigator.pop();
    if (context.mounted) {
      _snack(context, tr('The download failed. Please try again later.'));
    }
  } finally {
    progress.dispose();
  }
}

/// Runs one automatic update check after the first frame of [child].
class UpdateCheckOnStart extends ConsumerStatefulWidget {
  const UpdateCheckOnStart({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<UpdateCheckOnStart> createState() =>
      _UpdateCheckOnStartState();
}

class _UpdateCheckOnStartState extends ConsumerState<UpdateCheckOnStart> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) checkForUpdate(context, ref, manual: false);
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
