import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';

import '../../core/i18n/display_name.dart';
import '../../core/i18n/translations.dart';
import '../../core/theme/app_theme.dart';
import '../../data/database.dart';
import '../../domain/repositories/category_repository.dart';
import 'empty_state.dart';

/// Drill-down category picker (plan §3.1): a leaf (no children) selects and
/// closes immediately; a branch descends into its children, named in the header.
Future<Category?> showCategoryPickerSheet(
  BuildContext context, {
  required CategoryRepository repository,
  required Translations translations,
  required String type,
}) {
  return showModalBottomSheet<Category>(
    context: context,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.7,
        child: CategoryPickerContent(
          repository: repository,
          translations: translations,
          type: type,
          onSelected: (category) => Navigator.of(context).pop(category),
        ),
      ),
    ),
  );
}

/// Embeddable body of the category picker, usable inside a [BottomActionPanel]
/// or a modal sheet.
class CategoryPickerContent extends StatefulWidget {
  const CategoryPickerContent({
    super.key,
    required this.repository,
    required this.translations,
    required this.type,
    required this.onSelected,
    this.selectedId,
    this.allowBranches = false,
  });

  final CategoryRepository repository;
  final Translations translations;

  /// Transaction type whose category forest to show (expense/income/refund/ahorro).
  final String type;
  final ValueChanged<Category> onSelected;

  /// Current selection: checked, as are the branches that lead to it.
  final String? selectedId;

  /// Adds an "All of X" row on top of every branch's children, selecting the
  /// branch itself. Only for scopes that cover a whole subtree (budgets);
  /// transactions must keep the leaf-only rule.
  final bool allowBranches;

  @override
  State<CategoryPickerContent> createState() => _CategoryPickerContentState();
}

class _CategoryPickerContentState extends State<CategoryPickerContent> {
  /// Every category by parent id (null = roots of the type), loaded once so
  /// that changing level is instant. Null until loaded.
  Map<String?, List<Category>>? _byParent;

  /// Branches entered so far, outermost first.
  List<Category> _path = const [];

  /// The selection and its ancestors.
  Set<String> _selectedPath = const {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final categories = await widget.repository.listAll();
    if (!mounted) return;
    final byParent = <String?, List<Category>>{};
    for (final c in categories) {
      if (c.parentId == null && c.type != widget.type) continue;
      (byParent[c.parentId] ??= []).add(c);
    }
    final byId = {for (final c in categories) c.id: c};
    final selectedPath = <String>{};
    for (var c = byId[widget.selectedId]; c != null && selectedPath.add(c.id);) {
      c = byId[c.parentId];
    }
    setState(() {
      _byParent = byParent;
      _selectedPath = selectedPath;
    });
  }

  List<Category> _childrenOf(Category? category) => _byParent?[category?.id] ?? const [];

  String _label(Category c) => displayNameFor(widget.translations, name: c.name, isDefault: c.isDefault);

  void _tap(Category category) {
    if (_childrenOf(category).isEmpty) {
      widget.onSelected(category);
    } else {
      setState(() => _path = [..._path, category]);
    }
  }

  void _goBack() => setState(() => _path = _path.sublist(0, _path.length - 1));

  @override
  Widget build(BuildContext context) {
    if (_byParent == null) return const SizedBox.shrink();
    final t = widget.translations;
    final branch = _path.lastOrNull;
    final children = _childrenOf(branch);
    final rows = [
      if (widget.allowBranches && branch != null)
        _CategoryRow(
          label: t.t('budgets.whole_category').replaceAll('{{name}}', _label(branch)),
          selected: branch.id == widget.selectedId,
          onTap: () => widget.onSelected(branch),
        ),
      for (final category in children)
        _CategoryRow(
          label: _label(category),
          selected: _selectedPath.contains(category.id),
          isBranch: _childrenOf(category).isNotEmpty,
          onTap: () => _tap(category),
        ),
    ];
    return Column(
      children: [
        _LevelHeader(
          ancestors: [for (final c in _path.take(_path.isEmpty ? 0 : _path.length - 1)) _label(c)],
          title: branch == null ? t.t('expenses.category') : _label(branch),
          onBack: branch == null ? null : _goBack,
        ),
        Expanded(
          child: AnimatedSwitcher(
            duration: AppDimens.animFast,
            child: rows.isEmpty
                ? EmptyState(t
                    .t('expenses.picker_empty')
                    .replaceAll('{{path}}', '${t.t('nav.settings')} › ${t.t('settings_nav.categories')}'))
                : ListView.separated(
                    key: ValueKey(branch?.id),
                    padding: const EdgeInsets.only(bottom: AppSpacing.md),
                    itemCount: rows.length,
                    separatorBuilder: (context, _) => Divider(
                      height: 1,
                      indent: AppSpacing.md,
                      endIndent: AppSpacing.md,
                      color: context.appColors.divider,
                    ),
                    itemBuilder: (context, index) => rows[index],
                  ),
          ),
        ),
      ],
    );
  }
}

/// Names the level being listed, once for all its rows. Inside a branch the
/// whole header goes back one level.
class _LevelHeader extends StatelessWidget {
  const _LevelHeader({required this.ancestors, required this.title, required this.onBack});

  final List<String> ancestors;
  final String title;

  /// Null at the root.
  final VoidCallback? onBack;

  static const double _height = 56;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final header = SizedBox(
      height: _height,
      child: Row(
        children: [
          SizedBox(
            width: _height,
            child: onBack == null ? null : Icon(LucideIcons.arrowLeft300, size: 20, color: colors.text),
          ),
          Expanded(
            child: Text.rich(
              TextSpan(children: [
                for (final ancestor in ancestors)
                  TextSpan(text: '$ancestor › ', style: TextStyle(color: colors.textMuted)),
                TextSpan(text: title),
              ]),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          // Keeps the title centered.
          const SizedBox(width: _height),
        ],
      ),
    );
    if (onBack == null) return Semantics(header: true, child: header);
    return Semantics(
      button: true,
      hint: MaterialLocalizations.of(context).backButtonTooltip,
      child: InkWell(onTap: onBack, child: header),
    );
  }
}

/// One category: a check on the current selection, a chevron when it opens
/// another level.
class _CategoryRow extends StatelessWidget {
  const _CategoryRow({
    required this.label,
    required this.selected,
    required this.onTap,
    this.isBranch = false,
  });

  final String label;
  final bool selected;
  final bool isBranch;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: AppSpacing.xxl),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              ),
              if (selected) ...[
                const SizedBox(width: AppSpacing.sm),
                Icon(LucideIcons.check300, size: 18, color: colors.accent),
              ],
              if (isBranch) ...[
                const SizedBox(width: AppSpacing.sm),
                Icon(LucideIcons.chevronRight300, size: 16, color: colors.textMuted),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
