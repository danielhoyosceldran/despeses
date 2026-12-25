import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/format/date.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../widgets/app_top_bar.dart';
import '../widgets/hairline_list_tile.dart';

/// Settings hub reached from the header gear: Profile, Export and Backup.
/// Pushed over the shell. The catalog data (categories, tags, …) lives on the
/// Manage tab instead.
class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translationsProvider).asData?.value;
    String tr(String key) => t?.t(key) ?? key;

    return Scaffold(
      body: Column(
        children: [
          AppTopBar(title: tr('a11y.settings'), onBack: () => Navigator.of(context).maybePop(), showSettings: false),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(AppSpacing.sm, AppSpacing.sm, AppSpacing.sm, AppSpacing.xxl),
              children: [
                HairlineListTile(
                  icon: LucideIcons.userRound300,
                  title: tr('settings_nav.profile'),
                  subtitle: [tr('profile.language'), tr('profile.theme'), tr('profile.haptics')].join(' · '),
                  onTap: () => context.push('/account/profile'),
                  showDivider: false,
                ),
                HairlineListTile(
                  icon: LucideIcons.share300,
                  title: tr('settings_nav.export'),
                  subtitle: 'CSV · PDF',
                  onTap: () => context.push('/account/export'),
                  showDivider: false,
                ),
                // Whether the automatic copies are fine, without going in.
                ValueListenableBuilder(
                  valueListenable: ref.watch(autoBackupServiceProvider).settings,
                  builder: (context, settings, _) {
                    final last = settings?.lastBackupAt;
                    final failed = settings != null && settings.enabled && settings.lastFailed;
                    return HairlineListTile(
                      icon: LucideIcons.hardDriveDownload300,
                      title: tr('settings_nav.backup'),
                      subtitle: failed
                          ? tr('backup.auto_failed')
                          : settings != null && settings.enabled && last != null
                              ? '${tr('backup.auto_last')}: ${formatDateTime(last)}'
                              : null,
                      subtitleColor: failed ? context.semanticColors.over : null,
                      onTap: () => context.push('/account/backup'),
                      showDivider: false,
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
