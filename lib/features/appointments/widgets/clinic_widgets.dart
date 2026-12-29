import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/i18n.dart';
import '../../../core/theme.dart';
import '../clinic_api.dart';
import '../models.dart';

/// Icon in a coloured circle (used instead of emoji everywhere here).
class IconCircle extends StatelessWidget {
  const IconCircle(this.icon, {super.key, this.color = EggColors.visits, this.size = 48});
  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        child: Icon(icon, color: Colors.white, size: size * 0.56),
      );
}

/// Round initials avatar for doctors and patients.
class InitialsAvatar extends StatelessWidget {
  const InitialsAvatar(this.text, {super.key, this.color = EggColors.visits});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => CircleAvatar(
        radius: 28,
        backgroundColor: color.withValues(alpha: 0.18),
        child: Text(text,
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Color.lerp(color, Colors.black, 0.25))),
      );
}

const greyWarning = Color(0xFF8A8A8A);

Color statusColor(AppointmentStatus s) => switch (s) {
      AppointmentStatus.booked => EggColors.sky,
      AppointmentStatus.completed => EggColors.leaf,
      AppointmentStatus.noShow => const Color(0xFFD32F2F),
      AppointmentStatus.cancelledByPatient || AppointmentStatus.cancelledByDoctor => greyWarning,
      AppointmentStatus.rescheduled => EggColors.lavender,
    };

class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});
  final AppointmentStatus status;

  @override
  Widget build(BuildContext context) {
    final c = statusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: c.withValues(alpha: 0.55), width: 1.3),
      ),
      child: Text(status.label,
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Color.lerp(c, Colors.black, 0.2))),
    );
  }
}

/// A rounded card section used across the appointment screens.
class ClinicCard extends StatelessWidget {
  const ClinicCard({super.key, required this.child, this.onTap, this.color, this.padding = const EdgeInsets.all(18)});
  final Widget child;
  final VoidCallback? onTap;
  final Color? color;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onTap,
          child: Ink(
            padding: padding,
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: dark ? theme.colorScheme.outlineVariant : (color ?? EggColors.visits).withValues(alpha: 0.28),
                width: 1.2,
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Spinner while loading.
class ClinicLoading extends StatelessWidget {
  const ClinicLoading({super.key});

  @override
  Widget build(BuildContext context) =>
      const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()));
}

/// Friendly error with a Try again button.
class ClinicErrorBox extends StatelessWidget {
  const ClinicErrorBox(this.error, {super.key, this.onRetry});
  final Object error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final msg = error is ClinicException ? (error as ClinicException).message : tr('Something went wrong. Try again.');
    return ClinicCard(
      color: greyWarning,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const IconCircle(Icons.warning_rounded, color: greyWarning, size: 40),
            const SizedBox(width: 12),
            Expanded(child: Text(msg, style: Theme.of(context).textTheme.bodyLarge)),
          ]),
          if (onRetry != null) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
                onPressed: onRetry, icon: const Icon(Icons.refresh_rounded), label: Text(tr('Try again'))),
          ],
        ],
      ),
    );
  }
}

/// Shows [value] or a spinner / error with retry.
class AsyncBody<T> extends StatelessWidget {
  const AsyncBody(this.value, {super.key, required this.data, this.onRetry});
  final AsyncValue<T> value;
  final Widget Function(T) data;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => switch (value) {
        AsyncData(:final value) => data(value),
        AsyncError(:final error) => ClinicErrorBox(error, onRetry: onRetry),
        _ => const ClinicLoading(),
      };
}

/// "Please call the clinic" box with a Call button.
class CallClinicBox extends StatelessWidget {
  const CallClinicBox({super.key, required this.message, required this.phone});
  final String message;
  final String phone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: greyWarning.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const IconCircle(Icons.warning_rounded, color: greyWarning, size: 36),
            const SizedBox(width: 10),
            Expanded(
                child: Text(tr('{message} Please call the clinic: {phone}', {'message': message, 'phone': phone}),
                    style: theme.textTheme.bodyMedium)),
          ]),
          const SizedBox(height: 10),
          FilledButton.tonalIcon(
            onPressed: () => callClinic(context, phone),
            icon: const Icon(Icons.call_rounded),
            label: Text(tr('Call clinic')),
          ),
        ],
      ),
    );
  }
}

Future<void> callClinic(BuildContext context, String phone) async {
  final uri = Uri(scheme: 'tel', path: phone.replaceAll(RegExp(r'[^0-9+]'), ''));
  var ok = false;
  try {
    ok = await launchUrl(uri);
  } catch (_) {}
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Clinic phone: {phone}', {'phone': phone}))));
  }
}

void showClinicMessage(BuildContext context, String message) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));

/// Runs [action]; shows its error as a message. Returns true on success.
Future<bool> runClinicAction(BuildContext context, Future<void> Function() action, {String? done}) async {
  try {
    await action();
    if (done != null && context.mounted) showClinicMessage(context, done);
    return true;
  } on ClinicException catch (e) {
    if (context.mounted) showClinicMessage(context, e.message);
    return false;
  }
}

/// Asks for a short reason (doctor cancel, admin override, block time).
Future<String?> askReason(BuildContext context, {required String title, String? hint, String? confirm}) {
  final ctl = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctl,
          autofocus: true,
          maxLength: 200,
          minLines: 1,
          maxLines: 3,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(labelText: tr('Reason'), hintText: hint),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Back'))),
          FilledButton(
            onPressed: ctl.text.trim().isEmpty ? null : () => Navigator.pop(context, ctl.text.trim()),
            child: Text(confirm ?? tr('OK')),
          ),
        ],
      ),
    ),
  );
}

Future<bool> confirmDialog(BuildContext context, {required String title, required String body, required String yes}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(tr('Back'))),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(yes)),
        ],
      ),
    ) ??
    false;

/// Page scaffold for the appointment screens: app bar, rose accent,
/// optional bottom menu.
class ClinicScaffold extends StatelessWidget {
  const ClinicScaffold({
    super.key,
    required this.title,
    required this.body,
    this.actions = const [],
    this.bottom,
    this.onRefresh,
    this.floating,
  });

  final String title;
  final List<Widget> body;
  final List<Widget> actions;
  final Widget? bottom;
  final Future<void> Function()? onRefresh;
  final Widget? floating;

  @override
  Widget build(BuildContext context) {
    final list = ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 40),
      physics: const AlwaysScrollableScrollPhysics(),
      children: body,
    );
    return Scaffold(
      appBar: AppBar(title: Text(title), actions: actions, toolbarHeight: 68),
      body: SafeArea(
        top: false,
        child: onRefresh == null ? list : RefreshIndicator(onRefresh: onRefresh!, child: list),
      ),
      bottomNavigationBar: bottom,
      floatingActionButton: floating,
    );
  }
}
