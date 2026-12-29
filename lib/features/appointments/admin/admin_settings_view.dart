import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n.dart';
import '../clinic_providers.dart';
import '../models.dart';
import '../widgets/clinic_widgets.dart';

class AdminSettingsView extends ConsumerStatefulWidget {
  const AdminSettingsView({super.key});

  @override
  ConsumerState<AdminSettingsView> createState() => _AdminSettingsViewState();
}

class _AdminSettingsViewState extends ConsumerState<AdminSettingsView> {
  ClinicSettings? _s;
  final _name = TextEditingController();
  final _phone = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final s = _s!.copyWith(clinicName: _name.text.trim(), clinicPhone: _phone.text.trim());
    setState(() => _busy = true);
    final ok = await runClinicAction(context, () => ref.read(clinicApiProvider)!.saveSettings(s),
        done: tr('Settings saved. Patients see the new rules right away.'));
    if (mounted) setState(() => _busy = false);
    if (ok) ref.invalidate(clinicSettingsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_s == null) {
      return AsyncBody(
        ref.watch(clinicSettingsProvider),
        onRetry: () => ref.invalidate(clinicSettingsProvider),
        data: (s) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted || _s != null) return;
            _name.text = s.clinicName;
            _phone.text = s.clinicPhone;
            setState(() => _s = s);
          });
          return const ClinicLoading();
        },
      );
    }
    final s = _s!;
    Widget dropdown(String label, int value, List<int> options, String Function(int) text, ValueChanged<int> set) =>
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: DropdownButtonFormField<int>(
            initialValue: value,
            decoration: InputDecoration(labelText: label),
            items: [for (final o in options) DropdownMenuItem(value: o, child: Text(text(o)))],
            onChanged: (v) => setState(() => set(v ?? value)),
          ),
        );

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(tr('Booking rules'), style: theme.textTheme.titleLarge),
      const SizedBox(height: 10),
      dropdown(
        tr('Patients can cancel or change until'),
        s.cancelCutoffMinutes,
        const [0, 30, 60, 120, 180, 240, 720, 1440],
        (m) => m == 0
            ? tr('the visit starts')
            : m < 60
                ? tr('{n} minutes before', {'n': m})
                : tr('{n} hours before', {'n': m ~/ 60}),
        (v) => _s = s.copyWith(cancelCutoffMinutes: v),
      ),
      dropdown(tr('Default visit length'), s.defaultSlotMinutes, const [10, 15, 20, 30],
          (m) => tr('{n} minutes', {'n': m}), (v) => _s = s.copyWith(defaultSlotMinutes: v)),
      dropdown(tr('Patients can book up to'), s.bookingWindowDays, const [7, 14, 30, 60, 90],
          (d) => tr('{n} days ahead', {'n': d}), (v) => _s = s.copyWith(bookingWindowDays: v)),
      const SizedBox(height: 8),
      Text(tr('Reminders'), style: theme.textTheme.titleLarge),
      SwitchListTile(
        value: s.reminder24h,
        onChanged: (v) => setState(() => _s = s.copyWith(reminder24h: v)),
        title: Text(tr('1 day before')),
      ),
      SwitchListTile(
        value: s.reminder1h,
        onChanged: (v) => setState(() => _s = s.copyWith(reminder1h: v)),
        title: Text(tr('1 hour before')),
      ),
      SwitchListTile(
        value: s.emailFallback,
        onChanged: (v) => setState(() => _s = s.copyWith(emailFallback: v)),
        title: Text(tr('Email if push fails')),
      ),
      const SizedBox(height: 8),
      Text(tr('Clinic'), style: theme.textTheme.titleLarge),
      const SizedBox(height: 8),
      TextField(controller: _name, maxLength: 80, decoration: InputDecoration(labelText: tr('Clinic name'))),
      TextField(
          controller: _phone,
          maxLength: 30,
          keyboardType: TextInputType.phone,
          decoration: InputDecoration(labelText: tr('Clinic phone'))),
      DropdownButtonFormField<String>(
        initialValue: s.defaultLanguage,
        decoration: InputDecoration(labelText: tr('Default language for emails')),
        items: const [
          DropdownMenuItem(value: 'th', child: Text('ไทย')),
          DropdownMenuItem(value: 'en', child: Text('English')),
        ],
        onChanged: (v) => setState(() => _s = s.copyWith(defaultLanguage: v)),
      ),
      const SizedBox(height: 8),
      Text(tr('Time zone: Asia/Bangkok. All times are stored in UTC.'), style: theme.textTheme.bodySmall),
      const SizedBox(height: 16),
      FilledButton.icon(
        key: const Key('save-settings'),
        onPressed: _busy ? null : _save,
        icon: const Icon(Icons.save_rounded),
        label: Text(tr('Save settings')),
      ),
    ]);
  }
}
