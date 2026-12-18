import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/settings_controller.dart';
import '../../core/i18n.dart';
import '../../core/speech.dart';
import '../../core/voice_clips.dart';
import '../../core/theme.dart';
import '../../core/update/update_ui.dart';
import '../../core/widgets/decor.dart';
import '../../core/widgets/theme_toggle.dart';
import '../auth/auth_controller.dart';
import 'tabs.dart';

class HomeTabController extends Notifier<HomeTab> {
  @override
  HomeTab build() => HomeTab.home;
  void go(HomeTab tab) => state = tab;
}

final homeTabProvider =
    NotifierProvider<HomeTabController, HomeTab>(HomeTabController.new);

class HomeShell extends ConsumerWidget {
  const HomeShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tab = ref.watch(homeTabProvider);
    return UpdateCheckOnStart(
      child: _buildScaffold(ref, tab),
    );
  }

  Widget _buildScaffold(WidgetRef ref, HomeTab tab) {
    return Scaffold(
      body: WarmBackground(
        accent: tab.color,
        child: SafeArea(
          bottom: false,
          child: IndexedStack(
            index: tab.index,
            children: [
              for (final t in HomeTab.values) t.page(),
            ],
          ),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab.index,
        indicatorColor: tab.color.withValues(alpha: 0.25),
        onDestinationSelected: (i) =>
            ref.read(homeTabProvider.notifier).go(HomeTab.values[i]),
        destinations: [
          for (final t in HomeTab.values)
            NavigationDestination(
              icon: Icon(t.icon),
              selectedIcon: Icon(t.icon, color: t.color),
              label: t.label,
            ),
        ],
      ),
    );
  }
}

/// Bottom sheet with theme and account options.
Future<void> showSettingsSheet(BuildContext context, WidgetRef ref) {
  // The sheet's own context and ref die when it closes; the update check
  // runs after that, so it uses the page's.
  final pageContext = context;
  final pageRef = ref;
  return showModalBottomSheet(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => Consumer(
      builder: (context, ref, _) {
        final mode = ref.watch(themeModeProvider);
        final user = ref.watch(authControllerProvider).value;
        final theme = Theme.of(context);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Settings', style: theme.textTheme.headlineSmall),
                if (user != null)
                  Text('Signed in as ${user.displayName} (@${user.username})',
                      style: theme.textTheme.bodyMedium),
                const SizedBox(height: 20),
                SectionTitle(tr('Language'), color: EggColors.yolkDeep),
                SegmentedButton<AppLanguage>(
                  key: const Key('language'),
                  showSelectedIcon: false,
                  style: SegmentedButton.styleFrom(
                    minimumSize: const Size(0, 58),
                    textStyle: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                  segments: [
                    for (final l in AppLanguage.values)
                      ButtonSegment(value: l, label: Text(l.label)),
                  ],
                  selected: {ref.watch(languageProvider)},
                  onSelectionChanged: (s) =>
                      ref.read(languageProvider.notifier).set(s.first),
                ),
                const SizedBox(height: 24),
                const SectionTitle('Appearance', color: EggColors.yolkDeep),
                SegmentedButton<ThemeMode>(
                  style: SegmentedButton.styleFrom(
                    minimumSize: const Size(0, 58),
                    textStyle: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                  segments: const [
                    ButtonSegment(
                        value: ThemeMode.light,
                        icon: Icon(Icons.light_mode_rounded),
                        label: Text('Light')),
                    ButtonSegment(
                        value: ThemeMode.system,
                        icon: Icon(Icons.brightness_auto_rounded),
                        label: Text('Auto')),
                    ButtonSegment(
                        value: ThemeMode.dark,
                        icon: Icon(Icons.dark_mode_rounded),
                        label: Text('Black')),
                  ],
                  selected: {mode},
                  onSelectionChanged: (s) =>
                      ref.read(themeModeProvider.notifier).set(s.first),
                ),
                const SizedBox(height: 24),
                const SectionTitle('Narrator voice', color: EggColors.yolkDeep),
                const NarratorSettingsPanel(),
                if (updatesSupported) ...[
                  const SizedBox(height: 24),
                  const SectionTitle('App', color: EggColors.yolkDeep),
                  Text(
                    'EggBuddy version '
                    '${ref.watch(appVersionProvider).value ?? '…'}',
                    style: theme.textTheme.bodyLarge,
                  ),
                  const SizedBox(height: 10),
                  FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 58)),
                    onPressed: () {
                      Navigator.of(context).pop();
                      checkForUpdate(pageContext, pageRef, manual: true);
                    },
                    icon: const Icon(Icons.system_update_rounded),
                    label: const Text('Check for updates',
                        style: TextStyle(fontSize: 17)),
                  ),
                ],
                const SizedBox(height: 28),
                OutlinedButton.icon(
                  onPressed: () async {
                    Navigator.of(context).pop();
                    await ref.read(authControllerProvider.notifier).signOut();
                  },
                  icon: const Icon(Icons.logout_rounded),
                  label: const Text('Sign out'),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

/// Round avatar button that opens settings; shown on every page header.
class SettingsButton extends ConsumerWidget {
  const SettingsButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider).value;
    final initial = (user?.displayName.isNotEmpty ?? false)
        ? user!.displayName.characters.first.toUpperCase()
        : '?';
    return Tooltip(
      message: 'Settings',
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () => showSettingsSheet(context, ref),
        child: CircleAvatar(
          radius: 28,
          backgroundColor: EggColors.yolk,
          child: Text(
            initial,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: Color(0xFF3A2600),
            ),
          ),
        ),
      ),
    );
  }
}

/// Standard scrolling page layout: top bar + gradient header + content.
class PageScaffold extends StatelessWidget {
  const PageScaffold({
    super.key,
    required this.title,
    required this.header,
    required this.children,
  });

  final String title;
  final Widget header;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      slivers: [
        SliverAppBar(
          floating: true,
          // Solid background so the title doesn't overlap scrolled content.
          backgroundColor: Theme.of(context).scaffoldBackgroundColor,
          toolbarHeight: 76,
          title: Text(title),
          actions: const [
            ThemeToggleButton(),
            SizedBox(width: 10),
            Padding(
              padding: EdgeInsets.only(right: 16),
              child: SettingsButton(),
            ),
          ],
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 32),
          sliver: SliverList.list(
            children: [
              header,
              const SizedBox(height: 22),
              ...children,
            ],
          ),
        ),
      ],
    );
  }
}

/// Phone voice or the recorded EggBuddy voice, female or male.
class NarratorSettingsPanel extends ConsumerWidget {
  const NarratorSettingsPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final n = ref.watch(narratorProvider);
    final lib = ref.watch(voiceLibraryProvider).value ?? VoiceLibrary.empty;
    final notifier = ref.read(narratorProvider.notifier);
    final style = SegmentedButton.styleFrom(
      minimumSize: const Size(0, 58),
      textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
    );
    final recorded = lib.recorded(n.gender);
    final total = lib.total;
    final status = !n.recorded
        ? 'Uses the voice built into this phone.'
        : appLanguage != AppLanguage.en
        ? 'The EggBuddy voice speaks English only for now, so the phone voice is used.'
        : recorded == 0
            ? 'The ${n.gender.label.toLowerCase()} EggBuddy voice is not recorded yet, '
                'so the phone voice is used for now.'
            : lib.complete(n.gender)
                ? 'Works offline, no internet needed. Voice by ElevenLabs.'
                : '$recorded of $total lines recorded. Games use the phone voice '
                    'until it is finished; Test voice plays a sample. Voice by ElevenLabs.';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedButton<bool>(
          key: const Key('narrator-kind'),
          style: style,
          segments: const [
            ButtonSegment(
                value: false, icon: Icon(Icons.phone_android_rounded), label: Text('Phone')),
            ButtonSegment(
                value: true, icon: Icon(Icons.record_voice_over_rounded), label: Text('EggBuddy')),
          ],
          selected: {n.recorded},
          onSelectionChanged: (s) => notifier.setRecorded(s.first),
        ),
        const SizedBox(height: 10),
        SegmentedButton<NarratorGender>(
          key: const Key('narrator-gender'),
          style: style,
          segments: const [
            ButtonSegment(
                value: NarratorGender.female, icon: Icon(Icons.face_3_rounded), label: Text('Female')),
            ButtonSegment(
                value: NarratorGender.male, icon: Icon(Icons.face_6_rounded), label: Text('Male')),
          ],
          selected: {n.gender},
          onSelectionChanged: (s) {
            notifier.setGender(s.first);
            ref.read(speechProvider.notifier).say(tr(narratorTestLine), sample: true);
          },
        ),
        const SizedBox(height: 8),
        Text(status, key: const Key('narrator-status'), style: theme.textTheme.bodyMedium),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          key: const Key('narrator-test'),
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 54)),
          onPressed: () => ref.read(speechProvider.notifier).say(tr(narratorTestLine), sample: true),
          icon: const Icon(Icons.play_arrow_rounded),
          label: const Text('Test voice', style: TextStyle(fontSize: 17)),
        ),
      ],
    );
  }
}
