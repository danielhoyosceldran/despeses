import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../widgets/app_top_bar.dart';
import '../widgets/hub_tile.dart';

/// The "Manage" tab: everything the user's transactions are classified with.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final translationsAsync = ref.watch(translationsProvider);
    final t = translationsAsync.asData?.value;
    final pendingCount = ref.watch(pendingRecurringCountProvider).asData?.value ?? 0;

    // Six of them, so that they fill whole rows of two or three.
    const catalogs = [
      (LucideIcons.gitBranch300, 'settings_nav.categories', 'Categories', '/settings/categories'),
      (LucideIcons.tag300, 'settings_nav.tags', 'Tags', '/settings/tags'),
      (LucideIcons.list300, 'settings_nav.tag_groups', 'Tag groups', '/settings/tag-groups'),
      (LucideIcons.creditCard300, 'settings_nav.payment_methods', 'Payment methods', '/settings/payment-methods'),
      (LucideIcons.calendar300, 'settings_nav.events', 'Events', '/settings/events'),
      (LucideIcons.fileText300, 'settings_nav.projects', 'Projects', '/settings/projects'),
    ];

    return Scaffold(
      body: Column(
        children: [
          AppTopBar(title: t?.t('nav.settings') ?? 'Settings'),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.sm, AppSpacing.md, AppSpacing.xxl),
              children: [
                HubTile(
                  icon: LucideIcons.repeat300,
                  title: t?.t('settings_nav.recurring') ?? 'Recurring',
                  subtitle: pendingCount > 0
                      ? t
                          ?.t(pendingCount == 1 ? 'recurring.pending_one' : 'recurring.pending_many')
                          .replaceAll('{{count}}', '$pendingCount')
                      : null,
                  wide: true,
                  onTap: () => context.push('/settings/recurring'),
                ),
                const SizedBox(height: _gap),
                _TileGrid(
                  children: [
                    for (final (icon, key, fallback, path) in catalogs)
                      HubTile(icon: icon, title: t?.t(key) ?? fallback, onTap: () => context.push(path)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

const double _gap = AppSpacing.smMd;

/// Equal columns whose rows grow with their tallest tile, so that a long name
/// or large text is never cut by a fixed aspect ratio.
class _TileGrid extends StatelessWidget {
  const _TileGrid({required this.children});

  final List<Widget> children;

  static const double _threeColumnsWidth = 560;
  static const double _oneColumnTextScale = 1.4;

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = textScale > _oneColumnTextScale
            ? 1
            : constraints.maxWidth >= _threeColumnsWidth
                ? 3
                : 2;
        return Column(
          children: [
            for (var row = 0; row < children.length; row += columns) ...[
              if (row > 0) const SizedBox(height: _gap),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = row; i < row + columns; i++) ...[
                      if (i > row) const SizedBox(width: _gap),
                      Expanded(child: i < children.length ? children[i] : const SizedBox()),
                    ],
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}
