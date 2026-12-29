import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n.dart';
import '../clinic_providers.dart';
import '../doctor/hours_editor.dart';
import '../models.dart';
import '../widgets/clinic_widgets.dart';

/// Doctors per department (Departments screen).
final departmentCountsProvider = FutureProvider.autoDispose<Map<String, int>>((ref) async {
  final doctors = await ref.watch(allDoctorsProvider.future);
  final out = <String, int>{};
  for (final d in doctors) {
    out[d.departmentId] = (out[d.departmentId] ?? 0) + 1;
  }
  return out;
});

class AdminDoctorsView extends ConsumerWidget {
  const AdminDoctorsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final doctors = ref.watch(allDoctorsProvider);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      FilledButton.icon(
        key: const Key('add-doctor'),
        onPressed: () => _openDoctor(context, null),
        icon: const Icon(Icons.add_rounded),
        label: Text(tr('Add doctor')),
      ),
      const SizedBox(height: 14),
      AsyncBody(
        doctors,
        onRetry: () => ref.invalidate(allDoctorsProvider),
        data: (list) => Column(children: [
          for (final d in list)
            ClinicCard(
              onTap: () => _openDoctor(context, d),
              child: Row(children: [
                InitialsAvatar(d.initials),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(d.name, style: theme.textTheme.titleMedium),
                    Text(
                      [
                        d.department?.name ?? '',
                        tr('{n} min', {'n': d.slotMinutes}),
                        if (!d.active) tr('Hidden from patients'),
                        if (d.profileId == null) tr('No login yet'),
                      ].join(' · '),
                      style: theme.textTheme.bodyMedium,
                    ),
                  ]),
                ),
                const Icon(Icons.chevron_right_rounded, size: 32),
              ]),
            ),
        ]),
      ),
    ]);
  }

  void _openDoctor(BuildContext context, Doctor? d) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => DoctorEditPage(doctor: d)));
}

class DoctorEditPage extends ConsumerStatefulWidget {
  const DoctorEditPage({super.key, this.doctor});
  final Doctor? doctor;

  @override
  ConsumerState<DoctorEditPage> createState() => _DoctorEditPageState();
}

class _DoctorEditPageState extends ConsumerState<DoctorEditPage> {
  final _form = GlobalKey<FormState>();
  late final _th = TextEditingController(text: widget.doctor?.nameTh ?? '');
  late final _en = TextEditingController(text: widget.doctor?.nameEn ?? '');
  final _email = TextEditingController();
  late String? _dept = widget.doctor?.departmentId;
  late int _minutes = widget.doctor?.slotMinutes ?? 15;
  late bool _active = widget.doctor?.active ?? true;
  bool _busy = false;

  @override
  void dispose() {
    _th.dispose();
    _en.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final api = ref.read(clinicApiProvider)!;
    final ok = await runClinicAction(
      context,
      () => api.saveDoctor(
        id: widget.doctor?.id,
        nameTh: _th.text,
        nameEn: _en.text,
        departmentId: _dept!,
        slotMinutes: _minutes,
        active: _active,
        inviteEmail: _email.text,
      ),
      done: _email.text.trim().isEmpty ? tr('Saved') : tr('Saved. The doctor was sent an email invite.'),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      ref.invalidate(allDoctorsProvider);
      ref.invalidate(doctorsProvider);
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final depts = ref.watch(departmentsProvider).value ?? const <Department>[];
    final d = widget.doctor;
    return ClinicScaffold(
      title: d == null ? tr('Add doctor') : tr('Edit doctor'),
      body: [
        Form(
          key: _form,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            TextFormField(
              key: const Key('doctor-name-th'),
              controller: _th,
              maxLength: 120,
              decoration: InputDecoration(labelText: tr('Name in Thai')),
              validator: (v) => (v ?? '').trim().isEmpty ? tr('Required') : null,
            ),
            TextFormField(
              key: const Key('doctor-name-en'),
              controller: _en,
              maxLength: 120,
              decoration: InputDecoration(labelText: tr('Name in English')),
              validator: (v) => (v ?? '').trim().isEmpty ? tr('Required') : null,
            ),
            DropdownButtonFormField<String>(
              initialValue: _dept,
              decoration: InputDecoration(labelText: tr('Department')),
              items: [for (final x in depts) DropdownMenuItem(value: x.id, child: Text(x.name))],
              onChanged: (v) => setState(() => _dept = v),
              validator: (v) => v == null ? tr('Required') : null,
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<int>(
              initialValue: _minutes,
              decoration: InputDecoration(labelText: tr('Visit length')),
              items: [
                for (final m in const [10, 15, 20, 30]) DropdownMenuItem(value: m, child: Text(tr('{n} minutes', {'n': m}))),
              ],
              onChanged: (v) => setState(() => _minutes = v ?? _minutes),
            ),
            const SizedBox(height: 14),
            TextFormField(
              key: const Key('doctor-email'),
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(
                labelText: d?.profileId == null ? tr('Email (an invite is sent)') : tr('New email invite (optional)'),
              ),
              validator: (v) => (v ?? '').trim().isEmpty || RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v!.trim())
                  ? null
                  : tr('Please enter your email'),
            ),
            SwitchListTile(
              value: _active,
              onChanged: (v) => setState(() => _active = v),
              title: Text(tr('Shown to patients')),
              subtitle: Text(tr('Turn off to hide the doctor without deleting their history.')),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              key: const Key('save-doctor'),
              onPressed: _busy ? null : _save,
              icon: const Icon(Icons.save_rounded),
              label: Text(tr('Save')),
            ),
            if (d != null) ...[
              const Divider(height: 40),
              Text(tr('Weekly hours'), style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 10),
              HoursEditor(doctor: d),
            ],
          ]),
        ),
      ],
    );
  }
}

class AdminDepartmentsView extends ConsumerWidget {
  const AdminDepartmentsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final depts = ref.watch(departmentsProvider);
    final counts = ref.watch(departmentCountsProvider).value ?? const {};
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      FilledButton.icon(
        onPressed: () => _edit(context, ref, null),
        icon: const Icon(Icons.add_rounded),
        label: Text(tr('Add department')),
      ),
      const SizedBox(height: 14),
      AsyncBody(
        depts,
        onRetry: () => ref.invalidate(departmentsProvider),
        data: (list) => Column(children: [
          for (final d in list)
            ClinicCard(
              onTap: () => _edit(context, ref, d),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(d.nameEn, style: theme.textTheme.titleMedium),
                    Text('${d.nameTh} · ${tr('{n} doctors', {'n': counts[d.id] ?? 0})}', style: theme.textTheme.bodyMedium),
                  ]),
                ),
                const Icon(Icons.edit_rounded),
              ]),
            ),
          Text(tr('A department with doctors cannot be deleted. Move the doctors first.'),
              style: theme.textTheme.bodySmall),
        ]),
      ),
    ]);
  }

  Future<void> _edit(BuildContext context, WidgetRef ref, Department? d) async {
    final th = TextEditingController(text: d?.nameTh ?? '');
    final en = TextEditingController(text: d?.nameEn ?? '');
    final result = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(d == null ? tr('Add department') : tr('Edit department')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: th, maxLength: 80, decoration: InputDecoration(labelText: tr('Name in Thai'))),
          TextField(controller: en, maxLength: 80, decoration: InputDecoration(labelText: tr('Name in English'))),
        ]),
        actions: [
          if (d != null)
            TextButton(onPressed: () => Navigator.pop(c, 'delete'), child: Text(tr('Delete'))),
          TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('Back'))),
          FilledButton(onPressed: () => Navigator.pop(c, 'save'), child: Text(tr('Save'))),
        ],
      ),
    );
    if (result == null || !context.mounted) return;
    final api = ref.read(clinicApiProvider)!;
    final ok = result == 'delete'
        ? await runClinicAction(context, () => api.deleteDepartment(d!.id), done: tr('Deleted'))
        : th.text.trim().isEmpty || en.text.trim().isEmpty
            ? false
            : await runClinicAction(context, () => api.saveDepartment(id: d?.id, nameTh: th.text, nameEn: en.text),
                done: tr('Saved'));
    if (ok) {
      ref.invalidate(departmentsProvider);
      ref.invalidate(allDoctorsProvider);
    }
  }
}
