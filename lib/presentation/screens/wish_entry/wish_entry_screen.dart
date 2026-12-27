import 'dart:async';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/haptics/haptics.dart';
import '../../../core/i18n/display_name.dart';
import '../../../core/i18n/translations.dart';
import '../../../core/images/shrink_photo.dart';
import '../../../core/navigation/bottom_up_route.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/links/link_metadata.dart';
import '../../../domain/links/link_reader.dart';
import '../../../domain/repositories/wish_repository.dart';
import '../../widgets/amount_input_field.dart';
import '../../widgets/app_switch.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/category_picker_sheet.dart';
import '../../widgets/entry_scaffold.dart';
import '../../widgets/field_row.dart';
import '../../widgets/simple_picker_sheet.dart';
import '../../widgets/tag_picker_sheet.dart';
import '../../widgets/unsaved_changes_guard.dart';
import '../../widgets/wish_row.dart';
import '../expense_entry/expense_entry_screen.dart';

/// Where a photo comes from, or that it goes.
enum _PhotoSource { device, url, page, remove }

/// Create/edit a wish. Its link goes first, since the page can fill in the
/// rest: only what is still empty, never over what the user wrote.
class WishEntryScreen extends ConsumerStatefulWidget {
  const WishEntryScreen({super.key, this.entry, this.onClose});

  final WishEntry? entry;

  /// Overlay-mode close hook (see the other entry screens).
  final void Function(Object? result)? onClose;

  @override
  ConsumerState<WishEntryScreen> createState() => _WishEntryScreenState();
}

class _WishEntryScreenState extends ConsumerState<WishEntryScreen> {
  static const _maxTitle = 300;
  static const _maxDescription = 1000;

  bool get _isEdit => widget.entry != null;
  bool get _isBought => widget.entry?.isBought ?? false;

  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _linkController = TextEditingController();
  final _photoUrlController = TextEditingController();
  final _titleFocus = FocusNode();
  final _descriptionFocus = FocusNode();
  final _linkFocus = FocusNode();
  final _photoUrlFocus = FocusNode();
  final _amountFocus = FocusNode();

  int _priceCents = 0;
  String? _categoryId;
  String? _categoryLabel;
  List<String> _tagIds = [];
  String? _tagsLabel;
  List<String> _links = [];
  bool _previewed = false;

  Uint8List? _photo;
  bool _photoChanged = false;

  /// The link field, always there until the wish has a link.
  bool _addingLink = false;

  /// The field for the link of an image.
  bool _askingPhotoUrl = false;
  bool _loadingPhoto = false;

  /// What came of the last link: a line under it.
  String? _linkStatus;

  /// The read under way. Null once done, or when its link was removed.
  Future<void>? _reading;

  /// Image of the last page read.
  Uri? _pageImage;

  String? _openPanel;
  Widget? _panelContent;
  final _categoryRow = GlobalKey();
  final _tagsRow = GlobalKey();

  late List<Object?> _initialSnapshot;
  bool _confirmingClose = false;
  bool _saving = false;
  bool _showMissing = false;

  Translations? get _t => ref.read(translationsProvider).valueOrNull;
  String _tr(String key, String fallback) => _t?.t(key) ?? fallback;

  @override
  void initState() {
    super.initState();
    if (widget.entry case final entry?) _hydrate(entry);
    _initialSnapshot = _snapshot();
    _titleController.addListener(() {
      if (_showMissing) setState(() {});
    });
    for (final focus in [_titleFocus, _descriptionFocus, _linkFocus, _photoUrlFocus, _amountFocus]) {
      focus.addListener(() {
        if (focus.hasFocus && _openPanel != null) _closePanel();
      });
    }
  }

  void _hydrate(WishEntry entry) {
    final wish = entry.wish;
    _titleController.text = wish.title;
    _descriptionController.text = wish.description ?? '';
    _priceCents = wish.price ?? 0;
    _categoryId = wish.categoryId;
    _tagIds = List.of(entry.tagIds);
    _links = List.of(entry.links);
    _previewed = wish.previewed;
    _resolveCategoryLabel();
    _resolveTagsLabel();
    ref.read(wishRepositoryProvider).watchPhoto(wish.id).first.then((photo) {
      if (mounted && !_photoChanged) setState(() => _photo = photo);
    });
  }

  @override
  void dispose() {
    for (final controller in [_titleController, _descriptionController, _linkController, _photoUrlController]) {
      controller.dispose();
    }
    for (final focus in [_titleFocus, _descriptionFocus, _linkFocus, _photoUrlFocus, _amountFocus]) {
      focus.dispose();
    }
    super.dispose();
  }

  List<Object?> _snapshot() => [
        _titleController.text.trim(),
        _descriptionController.text.trim(),
        _priceCents,
        _categoryId,
        ([..._tagIds]..sort()).join(','),
        _links.join('\n'),
        _linkController.text.trim(),
        _previewed,
        _photoChanged,
      ];

  bool get _isDirty => !listEquals(_snapshot(), _initialSnapshot);

  Future<void> _requestClose() async {
    if (_confirmingClose) return;
    if (_isDirty) {
      _confirmingClose = true;
      final discard = await confirmDiscardChanges(context, _t);
      _confirmingClose = false;
      if (!discard || !mounted) return;
    }
    _close();
  }

  void _close([Object? result]) {
    final onClose = widget.onClose;
    if (onClose != null) {
      onClose(result);
    } else if (mounted) {
      Navigator.of(context).pop(result);
    }
  }

  // Link ----------------------------------------------------------------------

  Future<void> _paste() async {
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
    if (!mounted || text.trim().isEmpty) return;
    ref.read(hapticsProvider).selection();
    _linkController.text = text.trim();
    _addLink();
  }

  /// Takes what is in the link field. False when it isn't a link.
  bool _addLink() {
    final text = _linkController.text.trim();
    if (text.isEmpty) return true;
    final url = LinkReader.urlIn(text);
    if (url == null) {
      setState(() => _linkStatus = _tr('wishes.link_invalid', "This doesn't look like a link."));
      return false;
    }
    _linkFocus.unfocus();
    setState(() {
      _linkController.clear();
      _addingLink = false;
      if (!_links.contains('$url')) _links = [..._links, '$url'];
    });
    _readLink(url);
    return true;
  }

  void _removeLink(String link) => setState(() {
        _links = [for (final l in _links) if (l != link) l];
        _linkStatus = null;
        _reading = null;
        _pageImage = null;
      });

  void _readLink(Uri url) {
    late final Future<void> reading;
    // Only the last read, and only while its link is still there.
    bool current() => mounted && identical(_reading, reading);
    reading = Future(() => _fillFrom(url, current)).whenComplete(() {
      if (current()) setState(() => _reading = null);
    });
    setState(() {
      _linkStatus = null;
      _reading = reading;
    });
  }

  Future<void> _fillFrom(Uri url, bool Function() current) async {
    final reader = ref.read(linkReaderProvider);
    final LinkMetadata found;
    try {
      found = await reader.read(url);
    } catch (e) {
      developer.log('link not read', name: 'WishEntryScreen', error: e);
      if (current()) {
        setState(() => _linkStatus =
            _tr('wishes.link_failed', 'Could not read the page. The link is saved anyway.'));
      }
      return;
    }
    if (!current()) return;
    final currency = ref.read(profileStreamProvider).valueOrNull?.currency ?? 'EUR';
    final filled = <String>[];
    setState(() {
      _pageImage = found.imageUrl;
      if (found.title case final title? when _titleController.text.trim().isEmpty) {
        _titleController.text = _cut(title, _maxTitle);
        filled.add(_tr('wishes.title', 'Title'));
      }
      // A price in another currency would be a wrong one.
      if (found.priceCents case final price?
          when _priceCents == 0 && (found.currency == null || found.currency == currency)) {
        _priceCents = price;
        filled.add(_tr('wishes.price', 'Price'));
      }
      if (found.description case final description? when _descriptionController.text.trim().isEmpty) {
        _descriptionController.text = _cut(description, _maxDescription);
        filled.add(_tr('common.description', 'Description'));
      }
    });
    if (_photo == null && found.imageUrl != null) {
      final photo = await _download(found.imageUrl!);
      if (!current()) return;
      if (photo != null && _photo == null) {
        setState(() => _setPhoto(photo));
        filled.add(_tr('wishes.photo', 'Photo'));
      }
    }
    setState(() => _linkStatus = filled.isEmpty
        ? _tr('wishes.link_nothing', 'This page has no details to add.')
        : _tr('wishes.link_filled', 'Filled in: {{fields}}').replaceAll('{{fields}}', filled.join(', ')));
  }

  /// [text] in at most [length] units, without splitting a character.
  static String _cut(String text, int length) {
    if (text.length <= length) return text;
    final buffer = StringBuffer();
    for (final character in text.characters) {
      if (buffer.length + character.length > length - 1) break;
      buffer.write(character);
    }
    return '${buffer.toString().trimRight()}…';
  }

  Future<void> _openLink(String link) async {
    var opened = false;
    try {
      opened = await launchUrl(Uri.parse(link), mode: LaunchMode.externalApplication);
    } catch (e) {
      developer.log('link not opened', name: 'WishEntryScreen', error: e);
    }
    if (!opened && mounted) {
      showAppToast(context, _tr('wishes.link_open_failed', 'Could not open the link.'), variant: ToastVariant.error);
    }
  }

  // Photo ---------------------------------------------------------------------

  void _setPhoto(Uint8List? photo) {
    _photo = photo;
    _photoChanged = true;
  }

  Future<Uint8List?> _download(Uri url) async {
    try {
      return await shrinkPhoto(await ref.read(linkReaderProvider).readImage(url));
    } catch (e) {
      developer.log('photo not loaded', name: 'WishEntryScreen', error: e);
      return null;
    }
  }

  /// Puts what [load] brings, or says that it brought nothing.
  Future<void> _loadPhoto(Future<Uint8List?> Function() load) async {
    if (_loadingPhoto) return;
    setState(() => _loadingPhoto = true);
    final photo = await load();
    if (!mounted) return;
    setState(() {
      _loadingPhoto = false;
      if (photo != null) {
        _setPhoto(photo);
        _askingPhotoUrl = false;
        _photoUrlController.clear();
      }
    });
    if (photo == null) {
      showAppToast(context, _tr('wishes.photo_failed', 'Could not load the photo.'), variant: ToastVariant.error);
    }
  }

  void _openPhotoPanel() {
    FocusManager.instance.primaryFocus?.unfocus();
    final options = [
      _PhotoSource.device,
      _PhotoSource.url,
      if (_links.isNotEmpty) _PhotoSource.page,
      if (_photo != null) _PhotoSource.remove,
    ];
    setState(() {
      _openPanel = 'photo';
      _panelContent = SimplePickerContent<_PhotoSource>(
        title: _tr('wishes.photo', 'Photo'),
        items: options,
        labelOf: (source) => switch (source) {
          _PhotoSource.device => _tr('wishes.photo_device', 'From this phone'),
          _PhotoSource.url => _tr('wishes.photo_url', 'From a link'),
          _PhotoSource.page => _tr('wishes.photo_page', "The page's own"),
          _PhotoSource.remove => _tr('wishes.photo_remove', 'Remove photo'),
        },
        onSelected: _choosePhoto,
      );
    });
  }

  Future<void> _choosePhoto(_PhotoSource source) async {
    ref.read(hapticsProvider).selection();
    _closePanel();
    switch (source) {
      case _PhotoSource.device:
        final String? path;
        try {
          path = (await FilePicker.pickFiles(type: FileType.image))?.files.single.path;
        } on PlatformException catch (e) {
          developer.log('gallery not opened', name: 'WishEntryScreen', error: e);
          return _loadPhoto(() async => null);
        }
        if (path == null || !mounted) return;
        await _loadPhoto(() async {
          try {
            return await shrinkPhoto(await File(path!).readAsBytes());
          } on FileSystemException {
            return null;
          }
        });
      case _PhotoSource.url:
        setState(() => _askingPhotoUrl = true);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _photoUrlFocus.requestFocus();
        });
      case _PhotoSource.page:
        await _loadPhoto(() => _pagePhoto(Uri.parse(_links.first)));
      case _PhotoSource.remove:
        setState(() => _setPhoto(null));
    }
  }

  Future<Uint8List?> _pagePhoto(Uri page) async {
    var image = _pageImage;
    if (image == null) {
      try {
        image = (await ref.read(linkReaderProvider).read(page)).imageUrl;
      } catch (e) {
        developer.log('page not read', name: 'WishEntryScreen', error: e);
      }
    }
    return image == null ? null : _download(image);
  }

  Future<void> _usePhotoUrl() async {
    final url = LinkReader.urlIn(_photoUrlController.text);
    if (url == null) {
      showAppToast(context, _tr('wishes.link_invalid', "This doesn't look like a link."),
          variant: ToastVariant.warning);
      return;
    }
    _photoUrlFocus.unfocus();
    await _loadPhoto(() => _download(url));
  }

  // Category and tags ---------------------------------------------------------

  Future<void> _resolveCategoryLabel() async {
    final translations = await ref.read(translationsProvider.future);
    final match = (await ref.read(referenceDataCacheProvider).categories()).where((c) => c.id == _categoryId);
    if (!mounted || match.isEmpty) return;
    setState(() => _categoryLabel =
        displayNameFor(translations, name: match.first.name, isDefault: match.first.isDefault));
  }

  Future<void> _resolveTagsLabel() async {
    final translations = await ref.read(translationsProvider.future);
    final tags = await ref.read(referenceDataCacheProvider).tags();
    if (!mounted) return;
    final names = [
      for (final tag in tags)
        if (_tagIds.contains(tag.id)) displayNameFor(translations, name: tag.name, isDefault: tag.isDefault),
    ];
    setState(() => _tagsLabel = names.isEmpty ? null : names.join(', '));
  }

  void _closePanel() => setState(() {
        _openPanel = null;
        _panelContent = null;
      });

  Future<void> _openCategoryPanel() async {
    final translations = await ref.read(translationsProvider.future);
    if (!mounted) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _openPanel = 'category';
      _panelContent = CategoryPickerContent(
        repository: ref.read(categoryRepositoryProvider),
        translations: translations,
        type: 'expense',
        selectedId: _categoryId,
        onSelected: (selected) {
          ref.read(hapticsProvider).selection();
          setState(() {
            _categoryId = selected.id;
            _categoryLabel = displayNameFor(translations, name: selected.name, isDefault: selected.isDefault);
          });
          _closePanel();
        },
      );
    });
  }

  Future<void> _openTagsPanel() async {
    final cache = ref.read(referenceDataCacheProvider);
    final translations = await ref.read(translationsProvider.future);
    final groups = await cache.tagGroups();
    final tags = await cache.tags();
    if (!mounted) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _openPanel = 'tags';
      _panelContent = TagPickerContent(
        groups: groups,
        tags: tags,
        initialSelectedIds: _tagIds,
        translations: translations,
        emptyMessage: translations.t('expenses.picker_empty').replaceAll(
            '{{path}}', '${translations.t('nav.settings')} › ${translations.t('settings_nav.tags')}'),
        onChanged: (selected) {
          ref.read(hapticsProvider).selection();
          setState(() => _tagIds = selected);
          _resolveTagsLabel();
        },
        onDone: (_) => _closePanel(),
      );
    });
  }

  // Saving --------------------------------------------------------------------

  String? _missing(Translations? t) => EntryScaffold.missing(t, [
        if (_titleController.text.trim().isEmpty) t?.t('wishes.title') ?? 'Title',
      ]);

  /// Runs [action] with the form locked, once it is complete.
  Future<void> _whenComplete(Future<void> Function() action) async {
    if (_saving || !_addLink()) return;
    setState(() => _saving = true);
    try {
      // What the page brings is worth a moment, but not to be stuck without it.
      if (_reading case final reading?) {
        await reading.timeout(const Duration(seconds: 6), onTimeout: () {});
        if (!mounted) return;
        // Whatever it brings later comes too late.
        _reading = null;
      }
      if (_missing(null) != null) {
        ref.read(hapticsProvider).medium();
        setState(() => _showMissing = true);
        _titleFocus.requestFocus();
        return;
      }
      await action();
    } catch (e, st) {
      developer.log('save failed', name: 'WishEntryScreen', error: e, stackTrace: st);
      if (mounted) {
        showAppToast(context, _tr('common.error_save', 'Could not save.'), variant: ToastVariant.error);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _store() async {
    final repo = ref.read(wishRepositoryProvider);
    final description = _descriptionController.text.trim();
    final draft = WishDraft(
      title: _titleController.text.trim(),
      currency: (await ref.read(profileRepositoryProvider).get()).currency,
      priceCents: _priceCents == 0 ? null : _priceCents,
      description: description.isEmpty ? null : description,
      categoryId: _categoryId,
      tagIds: _tagIds,
      links: _links,
      previewed: _previewed,
    );
    if (widget.entry case final entry?) {
      await repo.update(entry.wish.id, draft, photoChanged: _photoChanged, photo: _photo);
    } else {
      await repo.create(draft, photo: _photo);
    }
  }

  Future<void> _save() => _whenComplete(() async {
        await _store();
        if (mounted) _close(true);
      });

  /// Records the expense in its own form, filled in with the wish; saving it
  /// there archives the wish.
  Future<void> _buy() => _whenComplete(() async {
        if (_isDirty) {
          await _store();
          if (!mounted) return;
          _photoChanged = false;
          _initialSnapshot = _snapshot();
        }
        final bought = await Navigator.of(context).push<bool>(bottomUpRoute(ExpenseEntryScreen(
          seed: ExpenseSeed(
            type: 'expense',
            amountCents: _priceCents,
            date: DateTime.now(),
            description: _titleController.text.trim(),
            categoryId: _categoryId,
            tagIds: _tagIds,
            wishId: widget.entry!.wish.id,
          ),
        )));
        if (bought == true && mounted) _close(true);
      });

  Future<void> _undoBought() => _whenComplete(() async {
        await _store();
        await ref.read(wishRepositoryProvider).undoBought(widget.entry!.wish.id);
        if (mounted) _close(true);
      });

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translationsProvider).valueOrNull;
    final currency = ref.watch(profileStreamProvider).valueOrNull?.currency ?? 'EUR';
    final optional = t?.t('common.optional') ?? 'Optional';

    return EntryScaffold(
      overlayMode: widget.onClose != null,
      onRequestClose: _requestClose,
      translations: t,
      title: _isEdit ? t?.t('wishes.edit') ?? 'Edit wish' : t?.t('wishes.new') ?? 'New wish',
      problem: _showMissing ? _missing(t) : null,
      onSave: _saving ? null : _save,
      panel: _panelContent,
      activeRow: switch (_openPanel) { 'category' => _categoryRow, 'tags' => _tagsRow, _ => null },
      children: [
        ..._buildLinks(t),
        const SizedBox(height: AppSpacing.lg),
        _buildPhotoAndPrice(t, currency),
        if (_askingPhotoUrl) ...[
          const SizedBox(height: AppSpacing.md),
          _UrlField(
            controller: _photoUrlController,
            focusNode: _photoUrlFocus,
            hint: t?.t('wishes.photo_url_hint') ?? 'Image link',
            action: t?.t('wishes.use') ?? 'Use',
            onAction: _loadingPhoto ? null : _usePhotoUrl,
            onSubmitted: _usePhotoUrl,
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
        FieldRows([
          TextFieldRow(
            fieldKey: const Key('wish-title'),
            label: t?.t('wishes.title') ?? 'Title',
            controller: _titleController,
            focusNode: _titleFocus,
            maxLines: 2,
            textInputAction: TextInputAction.next,
            onSubmitted: _descriptionFocus.requestFocus,
          ),
          TextFieldRow(
            label: t?.t('common.description') ?? 'Description',
            placeholder: optional,
            controller: _descriptionController,
            focusNode: _descriptionFocus,
            maxLength: _maxDescription,
            maxLines: 4,
          ),
          FieldRow(
            key: _categoryRow,
            label: t?.t('expenses.category') ?? 'Category',
            value: _categoryId == null ? null : _categoryLabel,
            placeholder: optional,
            clearLabel: t?.t('common.delete') ?? 'Delete',
            onClear: () => setState(() => _categoryId = null),
            inset: AppSpacing.sm,
            active: _openPanel == 'category',
            onTap: _openCategoryPanel,
          ),
          FieldRow(
            key: _tagsRow,
            label: t?.t('expenses.tags') ?? 'Tags',
            value: _tagsLabel,
            placeholder: optional,
            inset: AppSpacing.sm,
            active: _openPanel == 'tags',
            onTap: _openTagsPanel,
          ),
          if (_links.isNotEmpty && !_addingLink)
            FieldRow(
              label: t?.t('wishes.add_link') ?? 'Another link',
              value: null,
              placeholder: optional,
              inset: AppSpacing.sm,
              onTap: () {
                setState(() => _addingLink = true);
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) _linkFocus.requestFocus();
                });
              },
            ),
          if (!_isBought) _buildPreviewRow(t),
        ]),
        if (_isEdit) ...[
          const SizedBox(height: AppSpacing.md),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _saving ? null : (_isBought ? _undoBought : _buy),
              icon: Icon(_isBought ? LucideIcons.undo2300 : LucideIcons.shoppingBag300, size: 20),
              label: Text(_isBought
                  ? t?.t('wishes.buy_back') ?? 'Back to the list'
                  : t?.t('wishes.buy') ?? 'I bought it'),
            ),
          ),
        ],
      ],
    );
  }

  List<Widget> _buildLinks(Translations? t) {
    final textTheme = Theme.of(context).textTheme;
    final colors = context.appColors;
    final status = _reading != null ? t?.t('wishes.link_reading') ?? 'Looking for details…' : _linkStatus;
    return [
      for (final link in _links)
        Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: () => _openLink(link),
                borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                child: Tooltip(
                  message: t?.t('wishes.open_link') ?? 'Open link',
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 48),
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                    child: Row(
                      children: [
                        Icon(LucideIcons.link300, size: 18, color: colors.textMuted),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(
                            link.replaceFirst(RegExp(r'^https?://(www\.)?'), ''),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.labelLarge,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            IconButton(
              icon: Icon(LucideIcons.x300, size: 18, color: colors.textMuted),
              tooltip: t?.t('wishes.remove_link') ?? 'Remove link',
              onPressed: () => _removeLink(link),
            ),
          ],
        ),
      if (_links.isEmpty || _addingLink)
        _UrlField(
          controller: _linkController,
          focusNode: _linkFocus,
          hint: t?.t('wishes.link_hint') ?? 'Paste a link',
          action: t?.t('wishes.paste') ?? 'Paste',
          onAction: _paste,
          onSubmitted: _addLink,
        ),
      if (status != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(AppSpacing.sm, AppSpacing.sm, AppSpacing.sm, 0),
          child: Row(
            children: [
              if (_reading != null) ...[
                SizedBox.square(
                  dimension: 14,
                  child: CircularProgressIndicator(strokeWidth: 2, color: colors.textMuted),
                ),
                const SizedBox(width: AppSpacing.sm),
              ],
              Expanded(
                child: Semantics(liveRegion: true, child: Text(status, style: textTheme.bodySmall)),
              ),
            ],
          ),
        ),
    ];
  }

  Widget _buildPhotoAndPrice(Translations? t, String currency) {
    final colors = context.appColors;
    final photoLabel = _photo == null
        ? t?.t('wishes.photo_add') ?? 'Add photo'
        : t?.t('wishes.photo_change') ?? 'Change photo';
    return Row(
      children: [
        GestureDetector(
          onTap: _loadingPhoto ? null : _openPhotoPanel,
          excludeFromSemantics: true,
          child: Stack(
            alignment: Alignment.center,
            children: [
              WishPhotoBox(bytes: _photo, size: 112, icon: LucideIcons.imagePlus300),
              if (_loadingPhoto) const CircularProgressIndicator(),
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LabelledAmount(
                label: t?.t('wishes.price') ?? 'Price',
                child: AmountInputField(
                  amountCents: _priceCents,
                  focusNode: _amountFocus,
                  currency: currency,
                  fontSize: 34,
                  onAmountChanged: (v) => setState(() => _priceCents = v),
                  onSubmitted: _titleFocus.requestFocus,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Padding(
                padding: const EdgeInsets.only(left: AppSpacing.sm),
                child: TextButton(
                  onPressed: _loadingPhoto ? null : _openPhotoPanel,
                  style: TextButton.styleFrom(
                    backgroundColor: colors.mutedFill(0.7),
                    foregroundColor: colors.text,
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                  ),
                  child: Text(photoLabel),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPreviewRow(Translations? t) {
    final textTheme = Theme.of(context).textTheme;
    final label = t?.t('wishes.preview') ?? 'Preview';
    final hasPrice = _priceCents > 0;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ExcludeSemantics(
                    child: Text(label, style: textTheme.bodyMedium!.copyWith(color: context.appColors.textMuted)),
                  ),
                  if (!hasPrice)
                    Text(t?.t('wishes.preview_needs_price') ?? 'Needs a price', style: textTheme.bodySmall),
                ],
              ),
            ),
            AppSwitch(
              value: _previewed && hasPrice,
              onColor: context.wishColors.fill,
              semanticLabel: label,
              onChanged: !hasPrice
                  ? null
                  : (value) {
                      ref.read(hapticsProvider).selection();
                      setState(() => _previewed = value);
                    },
            ),
          ],
        ),
      ),
    );
  }
}

/// A web address with its button at the end.
class _UrlField extends StatelessWidget {
  const _UrlField({
    required this.controller,
    required this.focusNode,
    required this.hint,
    required this.action,
    required this.onAction,
    required this.onSubmitted,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String hint;
  final String action;
  final VoidCallback? onAction;
  final VoidCallback onSubmitted;

  @override
  Widget build(BuildContext context) => TextField(
        controller: controller,
        focusNode: focusNode,
        keyboardType: TextInputType.url,
        textInputAction: TextInputAction.done,
        autocorrect: false,
        onSubmitted: (_) => onSubmitted(),
        decoration: InputDecoration(
          hintText: hint,
          prefixIcon: Icon(LucideIcons.link300, size: 18, color: context.appColors.textMuted),
          suffixIcon: Padding(
            padding: const EdgeInsets.only(right: AppSpacing.xs),
            child: TextButton(onPressed: onAction, child: Text(action)),
          ),
        ),
      );
}
