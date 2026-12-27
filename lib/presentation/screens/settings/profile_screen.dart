import 'dart:developer' as developer;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/translations.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../widgets/app_switch.dart';
import '../../widgets/app_top_bar.dart';
import '../../widgets/choice_sheet.dart';
import '../../widgets/hairline_list_tile.dart';

/// Language, theme, category icons, haptics and currency, one row each. Only EUR is supported,
/// so the currency is shown but can't be changed.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  /// Native display name per supported locale (no i18n asset carries these).
  static const _languageNames = {
    'en': 'English',
    'es': 'Español',
    'ca': 'Català',
    'fr': 'Français',
    'it': 'Italiano',
  };

  static const _themes = ['light', 'dark', 'system'];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(profileStreamProvider);
    final t = ref.watch(translationsProvider).asData?.value;
    String tr(String key) => t?.t(key) ?? key;
    final repo = ref.read(profileRepositoryProvider);

    return Scaffold(
      body: Column(
        children: [
          AppTopBar(
            title: tr('settings_nav.profile'),
            onBack: () => Navigator.of(context).maybePop(),
            showSettings: false,
          ),
          Expanded(
            child: profileAsync.when(
              data: (profile) => ListView(
                padding: const EdgeInsets.fromLTRB(AppSpacing.sm, AppSpacing.sm, AppSpacing.sm, AppSpacing.xxl),
                children: [
                  HairlineListTile(
                    icon: LucideIcons.languages300,
                    title: tr('profile.language'),
                    subtitle: _languageNames[profile.language] ?? profile.language.toUpperCase(),
                    onTap: () async {
                      final picked = await showChoiceSheet(
                        context,
                        title: tr('profile.language'),
                        options: [
                          for (final code in Translations.supportedLocales) (code, _languageNames[code] ?? code.toUpperCase()),
                        ],
                        selected: profile.language,
                      );
                      if (picked != null) await repo.setLanguage(picked);
                    },
                  ),
                  HairlineListTile(
                    icon: LucideIcons.sunMoon300,
                    title: tr('profile.theme'),
                    subtitle: tr('profile.theme_${profile.theme}'),
                    onTap: () async {
                      final picked = await showChoiceSheet(
                        context,
                        title: tr('profile.theme'),
                        options: [for (final theme in _themes) (theme, tr('profile.theme_$theme'))],
                        selected: profile.theme,
                      );
                      if (picked != null) await repo.setTheme(picked);
                    },
                  ),
                  HairlineListTile(
                    icon: LucideIcons.shapes300,
                    title: tr('profile.category_icons'),
                    trailing: AppSwitch(
                      value: profile.categoryIconsEnabled,
                      onChanged: repo.setCategoryIconsEnabled,
                      semanticLabel: tr('profile.category_icons'),
                    ),
                  ),
                  HairlineListTile(
                    icon: LucideIcons.vibrate300,
                    title: tr('profile.haptics'),
                    trailing: AppSwitch(
                      value: profile.hapticsEnabled,
                      onChanged: repo.setHapticsEnabled,
                      semanticLabel: tr('profile.haptics'),
                    ),
                  ),
                  HairlineListTile(
                    icon: LucideIcons.coins300,
                    title: tr('profile.currency'),
                    subtitle: profile.currency,
                    trailing: const SizedBox.shrink(),
                  ),
                ],
              ),
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, st) {
                developer.log('profile load failed', name: 'ProfileScreen', error: e, stackTrace: st);
                return Center(child: Text(tr('common.error_load')));
              },
            ),
          ),
        ],
      ),
    );
  }
}
