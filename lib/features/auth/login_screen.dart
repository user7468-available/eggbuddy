import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../core/widgets/decor.dart';
import '../../core/widgets/egg_mascot.dart';
import '../../core/widgets/theme_toggle.dart';
import 'auth_controller.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _username = TextEditingController();
  final _name = TextEditingController();
  final _password = TextEditingController();
  bool _register = false;
  bool _busy = false;
  bool _showPassword = false;
  String? _error;

  @override
  void dispose() {
    _username.dispose();
    _name.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final auth = ref.read(authControllerProvider.notifier);
    final err = _register
        ? await auth.register(_username.text, _name.text, _password.text)
        : await auth.signIn(_username.text, _password.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = err;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      body: WarmBackground(
        accent: EggColors.yolk,
        child: SafeArea(
          child: Stack(
            children: [
              Positioned.fill(child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: EggMascot(
                        mood: _error != null
                            ? EggMood.sad
                            : (_busy ? EggMood.surprised : EggMood.happy),
                        size: 130,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'EggBuddy',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.displaySmall?.copyWith(
                        color: EggColors.yolkDeep,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      tr('Your friendly robot companion'),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium
                          ?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 28),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(22),
                        child: Form(
                          key: _form,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              SegmentedButton<bool>(
                                style: SegmentedButton.styleFrom(
                                  minimumSize: const Size(0, 58),
                                  textStyle: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700),
                                ),
                                segments: [
                                  ButtonSegment(
                                    value: false,
                                    label: Text(tr('Sign in')),
                                    icon: const Icon(Icons.login_rounded),
                                  ),
                                  ButtonSegment(
                                    value: true,
                                    label: Text(tr('New account')),
                                    icon: const Icon(Icons.person_add_alt_1_rounded),
                                  ),
                                ],
                                selected: {_register},
                                onSelectionChanged: (s) => setState(() {
                                  _register = s.first;
                                  _error = null;
                                }),
                              ),
                              const SizedBox(height: 22),
                              TextFormField(
                                controller: _username,
                                style: const TextStyle(fontSize: 20),
                                decoration: InputDecoration(
                                  labelText: tr('Username'),
                                  prefixIcon: const Icon(Icons.person_rounded),
                                ),
                                textInputAction: TextInputAction.next,
                                autofillHints: const [AutofillHints.username],
                                validator: AuthValidators.username,
                              ),
                              if (_register) ...[
                                const SizedBox(height: 16),
                                TextFormField(
                                  controller: _name,
                                  style: const TextStyle(fontSize: 20),
                                  decoration: InputDecoration(
                                    labelText: tr('Your name'),
                                    prefixIcon: const Icon(Icons.badge_rounded),
                                  ),
                                  textCapitalization:
                                      TextCapitalization.words,
                                  textInputAction: TextInputAction.next,
                                  validator: AuthValidators.displayName,
                                ),
                              ],
                              const SizedBox(height: 16),
                              TextFormField(
                                controller: _password,
                                style: const TextStyle(fontSize: 20),
                                obscureText: !_showPassword,
                                decoration: InputDecoration(
                                  labelText: tr('Password'),
                                  prefixIcon: const Icon(Icons.lock_rounded),
                                  suffixIcon: IconButton(
                                    iconSize: 28,
                                    tooltip: _showPassword
                                        ? tr('Hide password')
                                        : tr('Show password'),
                                    icon: Icon(_showPassword
                                        ? Icons.visibility_off_rounded
                                        : Icons.visibility_rounded),
                                    onPressed: () => setState(
                                        () => _showPassword = !_showPassword),
                                  ),
                                ),
                                onFieldSubmitted: (_) => _submit(),
                                validator: AuthValidators.password,
                              ),
                              if (_error != null) ...[
                                const SizedBox(height: 16),
                                Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: scheme.errorContainer,
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(Icons.error_outline_rounded,
                                          color: scheme.onErrorContainer,
                                          size: 28),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          _error!,
                                          style: TextStyle(
                                            fontSize: 18,
                                            color: scheme.onErrorContainer,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                              const SizedBox(height: 22),
                              FilledButton.icon(
                                onPressed: _busy ? null : _submit,
                                icon: _busy
                                    ? const SizedBox(
                                        width: 24,
                                        height: 24,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 3),
                                      )
                                    : Icon(_register
                                        ? Icons.celebration_rounded
                                        : Icons.arrow_forward_rounded),
                                label: Text(
                                    _register ? tr('Create account') : tr('Sign in')),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.shield_rounded,
                            size: 20, color: scheme.onSurfaceVariant),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            kIsWeb
                                ? tr('Web preview: your account stays in this browser only.')
                                : tr('Your account stays on this phone only.'),
                            style: theme.textTheme.bodySmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          )),
              const Positioned(
                top: 12,
                right: 16,
                child: ThemeToggleButton(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
