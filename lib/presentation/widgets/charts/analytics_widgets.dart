import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/format/money.dart';
import '../../../core/theme/app_theme.dart';

/// Locale-aware money format (C1). Kept as `formatAmount` so the many analytics
/// call sites stay unchanged; delegates to the single [formatMoney] helper.
String formatAmount(int cents, String currency) => formatMoney(cents, currency);

/// Small "i" icon button that opens [showStatInfoSheet] with a beginner-friendly
/// explanation of the chart/stat it's attached to.
class StatInfoButton extends StatelessWidget {
  const StatInfoButton({super.key, required this.title, required this.body, this.example});

  final String title;
  final String body;
  final Widget? example;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: Icon(LucideIcons.info300, size: 20, color: context.appColors.textMuted),
      tooltip: title,
      onPressed: () => showStatInfoSheet(context, title: title, body: body, example: example),
    );
  }
}

/// Bottom sheet explaining a single statistic in plain language, with an
/// optional [example] widget (e.g. a sample chart) illustrating it.
void showStatInfoSheet(BuildContext context, {required String title, required String body, Widget? example}) {
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) {
      final colors = ctx.appColors;
      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(ctx).textTheme.titleLarge),
              const SizedBox(height: AppSpacing.smMd),
              Text(body, style: Theme.of(ctx).textTheme.bodyMedium!.copyWith(color: colors.text)),
              if (example != null) ...[
                const SizedBox(height: AppSpacing.lg),
                example,
              ],
            ],
          ),
        ),
      );
    },
  );
}
