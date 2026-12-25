import 'dart:developer' as developer;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/format/date.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/i18n/translations.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/database.dart';
import '../../../domain/export/export_service.dart';
import '../../../domain/repositories/expense_repository.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/app_top_bar.dart';
import '../../widgets/choice_sheet.dart';
import '../../widgets/field_row.dart';

/// Export (plan §9, inside Settings): date range + type filter, 10-column
/// CSV (BOM + escaping) or landscape PDF, delivered via the share sheet.
class ExportScreen extends ConsumerStatefulWidget {
  const ExportScreen({super.key});

  @override
  ConsumerState<ExportScreen> createState() => _ExportScreenState();
}

class _ExportScreenState extends ConsumerState<ExportScreen> {
  DateTime _from = DateTime(DateTime.now().year, DateTime.now().month, 1);
  DateTime _to = DateTime.now();

  /// The exported type; [_allTypes] for every one.
  String _type = _allTypes;
  static const _allTypes = 'all';

  /// The format being made, while it is.
  String? _busyFormat;
  bool get _busy => _busyFormat != null;

  late Stream<int> _count = _watchCount();

  ExpenseFilters get _filters =>
      ExpenseFilters(types: {if (_type != _allTypes) _type}, dateFrom: _from, dateTo: _to);

  /// How many transactions the export would have.
  Stream<int> _watchCount() =>
      ref.read(expenseRepositoryProvider).watchSummary(_filters, 'EUR').map((summary) => summary.count);

  Future<void> _pickDate({required bool from}) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: from ? _from : _to,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    var (start, end) = from ? (picked, _to) : (_from, picked);
    // An inverted range would export nothing: swap it and say so.
    final swap = start.isAfter(end) && !DateUtils.isSameDay(start, end);
    if (swap) (start, end) = (end, start);
    setState(() {
      _from = start;
      _to = end;
      _count = _watchCount();
    });
    if (!swap) return;
    final t = ref.read(translationsProvider).asData?.value;
    showAppToast(
      context,
      t?.t('common.dates_swapped') ?? 'The start date was after the end date, so they were swapped.',
      variant: ToastVariant.warning,
    );
  }

  Future<void> _pickType(String title, List<(String, String)> options) async {
    final picked = await showChoiceSheet(context, title: title, options: options, selected: _type);
    if (picked == null || !mounted) return;
    setState(() {
      _type = picked;
      _count = _watchCount();
    });
  }

  Future<_ExportData> _buildData() async {
    final expenseRepo = ref.read(expenseRepositoryProvider);
    final expenses = await expenseRepo.listAll(filters: _filters);

    final translations = await ref.read(translationsProvider.future);
    final cache = ref.read(referenceDataCacheProvider);
    final categoriesById = {for (final c in await cache.categories()) c.id: c};
    final paymentMethodsById = {for (final m in await cache.paymentMethods()) m.id: m};
    final eventsById = {for (final e in await cache.events()) e.id: e};
    final projectsById = {for (final p in await cache.projects()) p.id: p};
    final tagsById = {for (final t in await cache.tags()) t.id: t};

    final tagIdsByExpenseId = await expenseRepo.tagIdsByExpense(expenses.map((e) => e.id));

    final rows = buildExportRows(
      expenses: expenses,
      categoriesById: categoriesById,
      paymentMethodsById: paymentMethodsById,
      eventsById: eventsById,
      projectsById: projectsById,
      tagIdsByExpenseId: tagIdsByExpenseId,
      tagsById: tagsById,
      translations: translations,
    );
    return _ExportData(translations: translations, expenses: expenses, rows: rows);
  }

  static const _exportFilePrefix = 'despeses_export_';

  /// Writes a uniquely named export file to the temp dir (so a previous export
  /// is never reshared). The file is deliberately NOT deleted after sharing:
  /// on Android `shareXFiles` can resolve before the target app (Gmail, Drive)
  /// has read the attachment. Instead, exports left over from earlier runs are
  /// cleaned up here, at the start of the next export.
  Future<File> _writeExportFile(String extension, List<int> bytes) async {
    final dir = await getTemporaryDirectory();
    await for (final entry in dir.list()) {
      if (entry is File && p.basename(entry.path).startsWith(_exportFilePrefix)) {
        try {
          await entry.delete();
        } catch (_) {
          // Best effort: a leftover temp file is harmless.
        }
      }
    }
    final file = File(p.join(dir.path, '$_exportFilePrefix${DateTime.now().millisecondsSinceEpoch}.$extension'));
    return file.writeAsBytes(bytes);
  }

  String get _rangeLabel => '${formatMediumDate(_from)} - ${formatMediumDate(_to)}';

  Future<void> _exportCsv() async {
    setState(() => _busyFormat = 'csv');
    try {
      final data = await _buildData();
      final linked = await ref
          .read(expenseRepositoryProvider)
          .linkedExpensesByRefund(data.expenses.where((e) => e.type == 'refund').map((e) => e.id));
      final csv = buildExportCsv(
        withLinkedExpensesColumn(data.rows, expenses: data.expenses, linkedExpensesByRefundId: linked),
        header: [...buildExportHeader(data.translations), linkedExpensesHeader(data.translations)],
        format: CsvFormat.forLocale(data.translations.locale),
      );
      final file = await _writeExportFile('csv', encodeCsvUtf8(csv));
      await Share.shareXFiles([XFile(file.path)]);
    } catch (e, st) {
      developer.log('export failed', name: 'ExportScreen', error: e, stackTrace: st);
      if (mounted) {
        final t = ref.read(translationsProvider).asData?.value;
        showAppToast(context, t?.t('export.export_failed') ?? 'Export failed. Please try again.', variant: ToastVariant.error);
      }
    } finally {
      if (mounted) setState(() => _busyFormat = null);
    }
  }

  Future<void> _exportPdf() async {
    setState(() => _busyFormat = 'pdf');
    try {
      final data = await _buildData();
      final bytes = await buildExportPdf(
        data.rows,
        rangeLabel: _rangeLabel,
        header: buildExportHeader(data.translations),
        title: data.translations.t('analytics.transactions'),
        totals: buildExportTotals(expenses: data.expenses, translations: data.translations),
      );
      final file = await _writeExportFile('pdf', bytes);
      await Share.shareXFiles([XFile(file.path)]);
    } catch (e, st) {
      developer.log('export failed', name: 'ExportScreen', error: e, stackTrace: st);
      if (mounted) {
        final t = ref.read(translationsProvider).asData?.value;
        showAppToast(context, t?.t('export.export_failed') ?? 'Export failed. Please try again.', variant: ToastVariant.error);
      }
    } finally {
      if (mounted) setState(() => _busyFormat = null);
    }
  }

  Widget _exportButton(String format, {required IconData icon, required String label, required VoidCallback? onPressed, bool main = false}) {
    final colors = context.appColors;
    return FilledButton.icon(
      onPressed: onPressed,
      style: main
          ? null
          : FilledButton.styleFrom(backgroundColor: pillBackground(colors.accent), foregroundColor: colors.accent),
      icon: _busyFormat == format
          ? SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2, color: colors.textMuted),
            )
          : Icon(icon, size: 20),
      label: Text(label),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translationsProvider).asData?.value;
    String tr(String key) => t?.t(key) ?? key;
    final types = [
      (_allTypes, tr('export.all_types')),
      for (final type in const ['expense', 'income', 'refund', 'ahorro']) (type, tr('expenses.type_$type')),
    ];
    final divider = Divider(height: 1, color: context.appColors.divider);

    return Scaffold(
      body: Column(
        children: [
          AppTopBar(
            title: tr('settings_nav.export'),
            onBack: () => Navigator.of(context).maybePop(),
            showSettings: false,
          ),
          Expanded(
            child: AbsorbPointer(
              absorbing: _busy,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, AppSpacing.xxl),
                children: [
                  FieldRow(
                    label: tr('expenses.date_from'),
                    value: formatMediumDate(_from),
                    onTap: () => _pickDate(from: true),
                  ),
                  divider,
                  FieldRow(
                    label: tr('expenses.date_to'),
                    value: formatMediumDate(_to),
                    onTap: () => _pickDate(from: false),
                  ),
                  divider,
                  FieldRow(
                    label: tr('export.type_filter'),
                    value: types.firstWhere((option) => option.$1 == _type).$2,
                    onTap: () => _pickType(tr('export.type_filter'), types),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  StreamBuilder(
                    stream: _count,
                    builder: (context, snapshot) {
                      final count = snapshot.data;
                      final ready = !_busy && (count ?? 0) > 0;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            switch (count) {
                              null => '',
                              0 => tr('export.no_data'),
                              1 => tr('analytics.transactions_one').replaceAll('{{count}}', '1'),
                              _ => tr('analytics.transactions_other').replaceAll('{{count}}', '$count'),
                            },
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          _exportButton(
                            'csv',
                            icon: LucideIcons.table300,
                            label: tr('export.export_csv'),
                            onPressed: ready ? _exportCsv : null,
                            main: true,
                          ),
                          const SizedBox(height: AppSpacing.smMd),
                          _exportButton(
                            'pdf',
                            icon: LucideIcons.fileText300,
                            label: tr('export.export_pdf'),
                            onPressed: ready ? _exportPdf : null,
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Everything an export needs: the source transactions (for totals), their
/// table rows and the translations they were rendered with.
class _ExportData {
  const _ExportData({required this.translations, required this.expenses, required this.rows});

  final Translations translations;
  final List<Expense> expenses;
  final List<List<String>> rows;
}
