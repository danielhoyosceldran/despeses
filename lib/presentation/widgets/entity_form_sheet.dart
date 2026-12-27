import 'package:flutter/material.dart';

import '../../core/i18n/translations.dart';
import '../../core/theme/app_theme.dart';
import 'app_switch.dart';
import 'category_mark.dart';
import 'entity_list_tile.dart';
import 'form_sheet.dart';

/// Chart palette from `STYLE_FLUTTER.md` §2 — reused here as the color picker
/// choices for categories/tags (only real accent color usage besides the
/// single app accent).
const chartPalette = [
  Color(0xFFF94144),
  Color(0xFFF3722C),
  Color(0xFFF8961E),
  Color(0xFFF9C74F),
  Color(0xFFE9D8A6),
  Color(0xFF90BE6D),
  Color(0xFF43AA8B),
  Color(0xFF0A9396),
  Color(0xFF005F73),
  Color(0xFF577590),
  Color(0xFF277DA1),
  Color(0xFFCA6702),
  Color(0xFFBB3E03),
  Color(0xFFAE2012),
  Color(0xFF9B2226),
];

String colorToHex(Color c) =>
    '#${c.toARGB32().toRadixString(16).substring(2).toUpperCase()}';

Color? hexToColor(String? hex) {
  if (hex == null) return null;
  final clean = hex.replaceFirst('#', '');
  return Color(int.parse('FF$clean', radix: 16));
}

class EntityFormResult {
  const EntityFormResult({required this.name, this.color, this.icon, this.favorite});

  final String name;
  final String? color;
  final String? icon;

  /// Favorite toggle state; null when the form had no favorite toggle.
  final bool? favorite;
}

/// Shared create/edit sheet for the entities that only need name + optional
/// color + optional icon text (categories, tags, payment methods).
///
/// A non-null [initialFavorite] adds a "Favorite" toggle row (payment
/// methods, BL-024) whose state comes back in [EntityFormResult.favorite].
///
/// With [asCategory], the icon is picked from [categoryIcons] instead of typed;
/// [fallbackColor] is the one it shows without a color of its own. An icon the
/// form doesn't ask for ([withIcon] off) comes back as it was.
Future<EntityFormResult?> showEntityFormSheet(
  BuildContext context, {
  required String title,
  required Translations translations,
  String initialName = '',
  String? initialColor,
  String? initialIcon,
  bool withColor = true,
  bool withIcon = true,
  bool? initialFavorite,
  bool asCategory = false,
  Color? fallbackColor,
}) {
  return showModalBottomSheet<EntityFormResult>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    useSafeArea: true,
    builder: (context) => _EntityForm(
      title: title,
      translations: translations,
      initialName: initialName,
      initialColor: initialColor,
      initialIcon: initialIcon,
      withColor: withColor,
      withIcon: withIcon,
      initialFavorite: initialFavorite,
      asCategory: asCategory,
      fallbackColor: fallbackColor,
    ),
  );
}

class _EntityForm extends StatefulWidget {
  const _EntityForm({
    required this.title,
    required this.translations,
    required this.initialName,
    required this.initialColor,
    required this.initialIcon,
    required this.withColor,
    required this.withIcon,
    required this.initialFavorite,
    required this.asCategory,
    required this.fallbackColor,
  });

  final String title;
  final Translations translations;
  final String initialName;
  final String? initialColor;
  final String? initialIcon;
  final bool withColor;
  final bool withIcon;
  final bool? initialFavorite;
  final bool asCategory;
  final Color? fallbackColor;

  @override
  State<_EntityForm> createState() => _EntityFormState();
}

class _EntityFormState extends State<_EntityForm> {
  late final _name = TextEditingController(text: widget.initialName);
  late final _icon = TextEditingController(text: widget.initialIcon ?? '');
  late String? _color = widget.initialColor;
  late bool? _favorite = widget.initialFavorite;

  @override
  void dispose() {
    _name.dispose();
    _icon.dispose();
    super.dispose();
  }

  void _save() {
    final icon = _icon.text.trim();
    Navigator.of(context).pop(EntityFormResult(
      name: _name.text.trim(),
      color: _color,
      icon: icon.isEmpty ? null : icon,
      favorite: _favorite,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.translations;
    return FormSheet(
      title: widget.title,
      translations: t,
      nameController: _name,
      autofocus: widget.initialName.isEmpty,
      onSave: _save,
      // How the item will look in the lists, as it is typed.
      leading: widget.withIcon
          ? ListenableBuilder(
              listenable: Listenable.merge([_name, _icon]),
              builder: (context, _) => widget.asCategory
                  ? CategoryMark(
                      title: _name.text, icon: _icon.text, color: hexToColor(_color) ?? widget.fallbackColor)
                  : EntityAvatar(title: _name.text, icon: _icon.text, color: hexToColor(_color)),
            )
          : null,
      children: [
        if (widget.withIcon && !widget.asCategory)
          FormSheetField(label: t.t('common.icon_optional'), controller: _icon, maxLength: 50),
        if (_favorite != null)
          Row(
            children: [
              Expanded(
                child: Text(t.t('payment_methods.favorite'), style: Theme.of(context).textTheme.labelLarge),
              ),
              const SizedBox(width: AppSpacing.sm),
              AppSwitch(
                value: _favorite!,
                onChanged: (v) => setState(() => _favorite = v),
                semanticLabel: t.t('payment_methods.favorite'),
              ),
            ],
          ),
        if (widget.withColor)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t.t('common.color'), style: appHeaderStyle(context.appColors)),
              const SizedBox(height: AppSpacing.xs),
              // Lines the dots up with the fields: their targets are larger.
              Transform.translate(
                offset: const Offset(-10, 0),
                child: Wrap(children: [
                  for (final (index, color) in chartPalette.indexed)
                    _Swatch(
                      color: color,
                      selected: _color == colorToHex(color),
                      label: t.t('a11y.color_swatch').replaceAll('{{n}}', '${index + 1}'),
                      // Tapping the picked one again leaves it without color.
                      onTap: () => setState(() => _color = _color == colorToHex(color) ? null : colorToHex(color)),
                    ),
                ]),
              ),
            ],
          ),
        if (widget.withIcon && widget.asCategory)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t.t('common.icon_optional'), style: appHeaderStyle(context.appColors)),
              const SizedBox(height: AppSpacing.xs),
              Transform.translate(
                offset: const Offset(-10, 0),
                child: ValueListenableBuilder(
                  valueListenable: _icon,
                  builder: (context, value, _) => Wrap(children: [
                    for (final (index, MapEntry(key: name, value: icon)) in categoryIcons.entries.indexed)
                      _IconOption(
                        icon: icon,
                        selected: value.text == categoryIconValue(name),
                        label: t.t('a11y.icon_option').replaceAll('{{n}}', '${index + 1}'),
                        // Tapping the picked one again goes back to the initial.
                        onTap: () =>
                            _icon.text = value.text == categoryIconValue(name) ? '' : categoryIconValue(name),
                      ),
                  ]),
                ),
              ),
            ],
          ),
      ],
    );
  }
}

class _IconOption extends StatelessWidget {
  const _IconOption({required this.icon, required this.selected, required this.label, required this.onTap});

  final IconData icon;
  final bool selected;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox.square(
          dimension: 48,
          child: Center(
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(width: 2, color: selected ? colors.text : Colors.transparent),
              ),
              child: Icon(icon, size: 22, color: selected ? colors.text : colors.textMuted),
            ),
          ),
        ),
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({required this.color, required this.selected, required this.label, required this.onTap});

  final Color color;
  final bool selected;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox.square(
          dimension: 48,
          child: Center(
            child: Container(
              width: 38,
              height: 38,
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(width: 2, color: selected ? context.appColors.text : Colors.transparent),
              ),
              child: DecoratedBox(decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
            ),
          ),
        ),
      ),
    );
  }
}
