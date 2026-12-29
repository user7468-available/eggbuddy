import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../auth/auth_controller.dart';
import 'clinic_api.dart';
import 'clinic_providers.dart';
import 'widgets/clinic_widgets.dart';

/// Connect a clinic account (patients) or "Clinic staff sign in".
/// EggBuddy's own sign-in is separate and stays as it is.
class ClinicSignInPage extends ConsumerStatefulWidget {
  const ClinicSignInPage({super.key, this.staff = false});
  final bool staff;

  @override
  ConsumerState<ClinicSignInPage> createState() => _ClinicSignInPageState();
}

class _ClinicSignInPageState extends ConsumerState<ClinicSignInPage> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _code = TextEditingController();

  bool _create = false;
  bool _useCode = false;
  bool _codeSent = false;
  bool _consent = false;
  bool _busy = false;
  bool _showPassword = false;
  String? _error;
  String? _info;

  @override
  void initState() {
    super.initState();
    // Pre-fill the name from the EggBuddy profile.
    _name.text = ref.read(authControllerProvider).value?.displayName ?? '';
  }

  @override
  void dispose() {
    for (final c in [_email, _password, _name, _phone, _code]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _creating => _create && !widget.staff;

  Future<void> _submit() async {
    setState(() {
      _error = null;
      _info = null;
    });
    if (!_form.currentState!.validate()) return;
    if (_creating && !_consent) {
      setState(() => _error = ClinicException.messageFor('CONSENT_REQUIRED'));
      return;
    }
    final api = ref.read(clinicApiProvider);
    if (api == null) return;
    setState(() => _busy = true);
    try {
      if (_useCode) {
        if (!_codeSent) {
          await api.sendEmailCode(_email.text,
              newPatient: _creating ? {'full_name': _name.text.trim(), 'phone': _phone.text.trim()} : null);
          setState(() {
            _codeSent = true;
            _info = tr('We sent a 6-digit code to {email}.', {'email': _email.text.trim()});
          });
          return;
        }
        await api.verifyEmailCode(_email.text, _code.text);
      } else if (_creating) {
        final needsConfirm = await api.signUp(
          email: _email.text,
          password: _password.text,
          fullName: _name.text,
          phone: _phone.text,
          consent: _consent,
        );
        if (needsConfirm) {
          setState(() {
            _create = false;
            _info = tr('Account created. We sent you an email: tap the link in it, then sign in here.');
          });
          return;
        }
      } else {
        await api.signIn(_email.text, _password.text);
      }
      await ref.read(clinicSessionProvider.notifier).reload();
      if (mounted && widget.staff) Navigator.of(context).pop();
    } on ClinicException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _switchMethod(bool code) => setState(() {
        _useCode = code;
        _codeSent = false;
        _error = null;
        _info = null;
      });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final clinicName = ref.watch(clinicSettingsProvider).value?.clinicName ?? 'Sukjai Clinic';
    final title = widget.staff
        ? tr('Clinic staff sign in')
        : _creating
            ? tr('Create clinic account')
            : tr('Connect to {clinic}', {'clinic': clinicName});

    return ClinicScaffold(
      title: widget.staff ? tr('Clinic staff') : tr('Doctor visits'),
      body: [
        Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                IconCircle(widget.staff ? Icons.badge_rounded : Icons.medical_services_rounded, size: 56),
                const SizedBox(width: 14),
                Expanded(child: Text(title, style: theme.textTheme.headlineSmall)),
              ]),
              const SizedBox(height: 10),
              Text(
                widget.staff
                    ? tr('For doctors and clinic admins. Use the email the clinic invited.')
                    : tr('Needed only for doctor appointments. The rest of EggBuddy works without it.'),
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: 18),
              SegmentedButton<bool>(
                showSelectedIcon: false,
                style: SegmentedButton.styleFrom(minimumSize: const Size(0, 56)),
                segments: [
                  ButtonSegment(value: false, icon: const Icon(Icons.password_rounded), label: Text(tr('Password'))),
                  ButtonSegment(value: true, icon: const Icon(Icons.pin_rounded), label: Text(tr('Email code'))),
                ],
                selected: {_useCode},
                onSelectionChanged: (s) => _switchMethod(s.first),
              ),
              const SizedBox(height: 18),
              if (_creating) ...[
                TextFormField(
                  key: const Key('clinic-name'),
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  maxLength: 120,
                  decoration: InputDecoration(labelText: tr('Full name'), counterText: ''),
                  validator: (v) => (v ?? '').trim().length < 2 ? tr('Please enter your name') : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  key: const Key('clinic-phone'),
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  maxLength: 30,
                  decoration: InputDecoration(labelText: tr('Phone'), counterText: ''),
                  validator: (v) =>
                      RegExp(r'^[0-9+\- ]{9,15}$').hasMatch((v ?? '').trim()) ? null : tr('Please enter a phone number'),
                ),
                const SizedBox(height: 14),
              ],
              TextFormField(
                key: const Key('clinic-email'),
                controller: _email,
                enabled: !_codeSent,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                decoration: InputDecoration(labelText: tr('Email')),
                validator: (v) =>
                    RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch((v ?? '').trim()) ? null : tr('Please enter your email'),
              ),
              const SizedBox(height: 14),
              if (!_useCode)
                TextFormField(
                  key: const Key('clinic-password'),
                  controller: _password,
                  obscureText: !_showPassword,
                  decoration: InputDecoration(
                    labelText: tr('Password'),
                    suffixIcon: IconButton(
                      tooltip: _showPassword ? tr('Hide password') : tr('Show password'),
                      icon: Icon(_showPassword ? Icons.visibility_off_rounded : Icons.visibility_rounded),
                      onPressed: () => setState(() => _showPassword = !_showPassword),
                    ),
                  ),
                  validator: (v) => _creating && (v ?? '').length < 8
                      ? ClinicException.messageFor('WEAK_PASSWORD')
                      : (v ?? '').isEmpty
                          ? tr('Enter your password')
                          : null,
                ),
              if (_useCode && _codeSent)
                TextFormField(
                  key: const Key('clinic-code'),
                  controller: _code,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  style: const TextStyle(fontSize: 28, letterSpacing: 8, fontWeight: FontWeight.w800),
                  decoration: InputDecoration(labelText: tr('6-digit code'), counterText: ''),
                  validator: (v) => RegExp(r'^\d{6}$').hasMatch((v ?? '').trim()) ? null : tr('Enter the 6 digits'),
                ),
              if (_creating) ...[
                const SizedBox(height: 12),
                _ConsentBox(
                  clinicName: clinicName,
                  value: _consent,
                  onChanged: (v) => setState(() => _consent = v),
                ),
              ],
              if (_info != null) ...[
                const SizedBox(height: 12),
                Text(_info!, style: theme.textTheme.bodyMedium?.copyWith(color: EggColors.leaf)),
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, key: const Key('clinic-error'),
                    style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.error)),
              ],
              const SizedBox(height: 18),
              FilledButton.icon(
                key: const Key('clinic-submit'),
                onPressed: _busy || (_creating && !_consent) ? null : _submit,
                icon: _busy
                    ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 3))
                    : Icon(_useCode && !_codeSent ? Icons.send_rounded : Icons.login_rounded),
                label: Text(_useCode && !_codeSent
                    ? tr('Send code')
                    : _creating
                        ? tr('Create account')
                        : tr('Sign in')),
              ),
              if (_useCode && _codeSent)
                TextButton(
                  onPressed: _busy ? null : () => setState(() => _codeSent = false),
                  child: Text(tr('Use a different email or send again')),
                ),
              const SizedBox(height: 8),
              if (!widget.staff) ...[
                TextButton(
                  key: const Key('clinic-toggle-create'),
                  onPressed: () => setState(() {
                    _create = !_create;
                    _codeSent = false;
                    _error = null;
                  }),
                  child: Text(_create ? tr('I already have a clinic account') : tr('New here? Create clinic account')),
                ),
                const Divider(height: 28),
                OutlinedButton.icon(
                  key: const Key('clinic-staff'),
                  onPressed: () => Navigator.of(context)
                      .push(MaterialPageRoute(builder: (_) => const ClinicSignInPage(staff: true))),
                  icon: const Icon(Icons.badge_rounded),
                  label: Text(tr('Clinic staff sign in')),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _ConsentBox extends StatelessWidget {
  const _ConsentBox({required this.clinicName, required this.value, required this.onChanged});
  final String clinicName;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: EggColors.visits.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(16),
      child: Column(
        children: [
          CheckboxListTile(
            key: const Key('clinic-consent'),
            value: value,
            onChanged: (v) => onChanged(v ?? false),
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(
              tr('I agree that {clinic} keeps my name, phone, email and reason for visit to manage my appointments.',
                  {'clinic': clinicName}),
              style: theme.textTheme.bodyMedium,
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => showPrivacyNotice(context, clinicName),
              icon: const Icon(Icons.privacy_tip_rounded),
              label: Text(tr('Privacy notice (PDPA)')),
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> showPrivacyNotice(BuildContext context, String clinicName) => showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('Privacy notice (PDPA)')),
        content: SingleChildScrollView(
          child: Text(tr(
              '{clinic} keeps only your name, phone number, email and the short reason you write for each visit (up to 200 characters). No medical records are kept in EggBuddy.\n\nWe use them only to manage your appointments and send reminders. Clinic staff see them only for visits booked with them.\n\nEvery change to a booking is recorded (who, when, what changed).\n\nYou can delete your clinic account at any time in the app: your personal details are removed, and past visits are kept without your name.',
              {'clinic': clinicName})),
        ),
        actions: [FilledButton(onPressed: () => Navigator.pop(context), child: Text(tr('OK')))],
      ),
    );
