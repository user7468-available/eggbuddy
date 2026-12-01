import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Shown in the web preview where hardware features aren't available.
class WebOnlyNotice extends StatelessWidget {
  const WebOnlyNotice({super.key, required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: EggColors.yolk.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: EggColors.yolkDeep.withValues(alpha: 0.5), width: 1.5),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.phone_android_rounded, size: 30, color: EggColors.yolkDeep),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: theme.textTheme.bodyMedium)),
        ],
      ),
    );
  }
}
