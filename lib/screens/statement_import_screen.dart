import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../providers/app_provider.dart';
import '../services/import_service.dart';
import '../services/localization_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../utils/number_format_utils.dart';
import '../widgets/design/cash_button.dart';
import '../widgets/design/cash_card.dart';
import '../widgets/design/cash_section.dart';
import '../widgets/design/cash_snack.dart';
import 'profile/profile_helpers.dart';

/// Importa un estado de cuenta CSV u OFX como movimientos.
///
/// El archivo se analiza en memoria y se muestra una vista previa antes de
/// escribir nada. La pantalla decide cuenta y categoría; el usuario confirma y
/// sólo entonces se crean los movimientos que no existían ya. Esto evita
/// duplicados al reimportar el mismo estado de cuenta.
class StatementImportScreen extends StatefulWidget {
  const StatementImportScreen({super.key});

  @override
  State<StatementImportScreen> createState() => _StatementImportScreenState();
}

class _StatementImportScreenState extends State<StatementImportScreen> {
  final ImportService _service = const ImportService();

  String? _fileName;
  String? _fileContent;
  List<String> _csvHeaders = const <String>[];
  Map<String, int?> _columnMap = <String, int?>{
    'date': null,
    'description': null,
    'amount': null,
    'currency': null,
  };
  bool _isCsv = false;
  ImportParseResult? _parsed;
  List<ImportedTransaction> _newItems = <ImportedTransaction>[];
  String? _accountId;
  String? _error;
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final AppProvider provider = context.watch<AppProvider>();
    final List<AccountCard> accounts = provider.cards;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.transparent,
        centerTitle: true,
        title: Text(
          context.t('import_statement_title'),
          style: Theme.of(context).textTheme.titleLarge
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.screenHorizontal,
          vertical: AppSpacing.screenVertical,
        ),
        children: [
          Text(
            context.t('import_statement_subtitle'),
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: _secondaryColor(context)),
          ),
          const SizedBox(height: AppSpacing.lg),
          CashCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.upload_file_rounded, size: 26),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        _fileName ?? context.t('import_no_file'),
                        style: Theme.of(context).textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w700),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  context.t('import_ofx_csv_hint'),
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: _secondaryColor(context)),
                ),
                const SizedBox(height: AppSpacing.md),
                CashButton(
                  label: context.t('import_pick_file'),
                  icon: const Icon(Icons.folder_open_rounded, size: 20),
                  loading: _busy,
                  onPressed: _busy ? null : _pickFile,
                ),
              ],
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: AppSpacing.md),
            _MessageBanner(
              icon: Icons.error_outline_rounded,
              color: AppColors.error,
              message: _error!,
            ),
          ],
          if (_parsed != null) ...[
            const SizedBox(height: AppSpacing.lg),
            CashSection(
              title: context.t('import_preview_title'),
              child: CashCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _summaryRow(
                      context,
                      context.t('import_format'),
                      _parsed!.format.toUpperCase(),
                    ),
                    _summaryRow(
                      context,
                      context.t('import_detected'),
                      '${_parsed!.transactions.length}',
                    ),
                    if (_parsed!.skippedLines > 0)
                      _summaryRow(
                        context,
                        context.t('import_skipped'),
                        '${_parsed!.skippedLines}',
                      ),
                    _summaryRow(
                      context,
                      context.t('import_duplicates'),
                      '${_parsed!.transactions.length - _newItems.length}',
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    DropdownButtonFormField<String>(
                      initialValue: _accountId,
                      decoration: InputDecoration(
                        labelText: context.t('import_choose_account'),
                      ),
                      items: accounts
                          .map(
                            (AccountCard card) => DropdownMenuItem<String>(
                              value: card.id,
                              child: Text(
                                '${card.name} · ${card.currency}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (value) => setState(() => _accountId = value),
                    ),
                    if (_isCsv && _csvHeaders.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.md),
                      ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        title: Text(
                          context.t('import_map_columns'),
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          context.t('import_map_hint'),
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: _secondaryColor(context)),
                        ),
                        children: [
                          _columnDropdown(
                            context,
                            label: context.t('import_col_date'),
                            keyName: 'date',
                            requiredField: true,
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          _columnDropdown(
                            context,
                            label: context.t('import_col_description'),
                            keyName: 'description',
                            requiredField: true,
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          _columnDropdown(
                            context,
                            label: context.t('import_col_amount'),
                            keyName: 'amount',
                            requiredField: true,
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          _columnDropdown(
                            context,
                            label: context.t('import_col_currency'),
                            keyName: 'currency',
                            requiredField: false,
                          ),
                          const SizedBox(height: AppSpacing.xs),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            if (_newItems.isEmpty)
              _MessageBanner(
                icon: Icons.check_circle_outline_rounded,
                color: AppColors.income,
                message: context.t('import_nothing_new'),
              )
            else
              _PreviewList(items: _newItems, provider: provider),
            const SizedBox(height: AppSpacing.lg),
            if (_newItems.isNotEmpty)
              CashButton(
                label: context.t('import_confirm'),
                icon: const Icon(Icons.download_done_rounded, size: 20),
                loading: _busy,
                onPressed: accounts.isEmpty || _busy ? null : _import,
              ),
            if (accounts.isEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                context.t('import_no_accounts'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: _secondaryColor(context)),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Color _secondaryColor(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? AppColors.textSecondaryDark
      : AppColors.textSecondary;

  Widget _summaryRow(BuildContext context, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: _secondaryColor(context)),
            ),
          ),
          Text(
            value,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }

  Future<void> _pickFile() async {
    final AppProvider provider = context.read<AppProvider>();
    if (!provider.canImportData) {
      showFeatureLockedDialog(context);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: <String>['csv', 'ofx', 'qfx'],
        withData: true,
      );
      if (result == null || result.files.isEmpty) {
        return;
      }
      final PlatformFile file = result.files.first;
      final Uint8List? bytes = file.bytes;
      if (bytes == null) {
        setState(() => _error = context.t('import_read_error'));
        return;
      }
      final String content = _decode(bytes);
      final String lower = file.name.toLowerCase();
      final bool isCsv =
          lower.endsWith('.csv') ||
          !(lower.endsWith('.ofx') ||
              lower.endsWith('.qfx') ||
              content.trimLeft().toLowerCase().startsWith('<ofx') ||
              content.toLowerCase().contains('<ofx>'));
      List<String> headers = const <String>[];
      Map<String, int?> columnMap = <String, int?>{
        'date': null,
        'description': null,
        'amount': null,
        'currency': null,
      };
      if (isCsv) {
        headers = _service.csvHeaders(content);
        final Map<String, int>? detected = _service.detectCsvMapping(content);
        if (detected != null) {
          columnMap = {
            'date': detected['date'],
            'description': detected['description'],
            'amount': detected['amount'],
            'currency': detected['currency'],
          };
        } else {
          // Heurística por defecto para archivos sin encabezado.
          columnMap = {
            'date': 0,
            'description': headers.length > 2 ? 1 : 1,
            'amount': headers.length > 2 ? 2 : 1,
            'currency': null,
          };
          if (headers.length >= 3) {
            columnMap = {
              'date': 0,
              'description': 1,
              'amount': 2,
              'currency': null,
            };
          }
        }
      }

      final ImportParseResult parsed = isCsv
          ? _service.parseCsv(
              content,
              defaultCurrency: provider.mainCurrency,
              columnMapping: isCsv ? _toIntMap(columnMap) : null,
            )
          : _service.parse(
              content,
              fileName: file.name,
              defaultCurrency: provider.mainCurrency,
            );
      final List<ImportedTransaction> unique = _service.filterDuplicates(
        parsed.transactions,
        provider.transactions,
      );
      if (!mounted) return;
      setState(() {
        _fileName = file.name;
        _fileContent = content;
        _isCsv = isCsv;
        _csvHeaders = headers;
        _columnMap = columnMap;
        _parsed = parsed;
        _newItems = unique;
        _accountId ??= provider.cards.isEmpty ? null : provider.cards.first.id;
        if (parsed.transactions.isEmpty) {
          _error = context.t('import_empty');
        }
      });
    } catch (_) {
      if (mounted) setState(() => _error = context.t('import_read_error'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Map<String, int>? _toIntMap(Map<String, int?> map) {
    final int? date = map['date'];
    final int? description = map['description'];
    final int? amount = map['amount'];
    final int? currency = map['currency'];
    if (date == null || description == null || amount == null) {
      return null;
    }
    // Evita asignar la misma columna a varios campos.
    final Set<int> used = <int>{date, description, amount};
    if (used.length != 3) return null;
    if (currency != null && used.contains(currency)) return null;
    final Map<String, int> out = <String, int>{
      'date': date,
      'description': description,
      'amount': amount,
    };
    if (currency != null) out['currency'] = currency;
    return out;
  }

  void _reparseWithMapping() {
    final String? content = _fileContent;
    if (content == null || !_isCsv) return;
    final AppProvider provider = context.read<AppProvider>();
    final ImportParseResult parsed = _service.parseCsv(
      content,
      defaultCurrency: provider.mainCurrency,
      columnMapping: _toIntMap(_columnMap),
    );
    final List<ImportedTransaction> unique = _service.filterDuplicates(
      parsed.transactions,
      provider.transactions,
    );
    setState(() {
      _parsed = parsed;
      _newItems = unique;
      _error = parsed.transactions.isEmpty ? context.t('import_empty') : null;
    });
  }

  String _decode(Uint8List bytes) {
    try {
      return utf8.decode(bytes);
    } catch (_) {
      // Algunos bancos exportan en Latin-1.
      return latin1.decode(bytes, allowInvalid: true);
    }
  }

  Widget _columnDropdown(
    BuildContext context, {
    required String label,
    required String keyName,
    required bool requiredField,
  }) {
    final int? value = _columnMap[keyName];
    final List<DropdownMenuItem<int?>> items = <DropdownMenuItem<int?>>[
      if (!requiredField)
        DropdownMenuItem<int?>(
          value: null,
          child: Text(context.t('import_col_none')),
        ),
      ...List<DropdownMenuItem<int?>>.generate(_csvHeaders.length, (int i) {
        final String name = _csvHeaders[i].trim().isEmpty
            ? 'Columna ${i + 1}'
            : _csvHeaders[i];
        return DropdownMenuItem<int?>(
          value: i,
          child: Text('$i · $name', overflow: TextOverflow.ellipsis),
        );
      }),
    ];
    return DropdownButtonFormField<int?>(
      key: ValueKey<String>(
        '$keyName-${_fileName ?? ''}-${_csvHeaders.length}',
      ),
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: items,
      onChanged: (int? v) {
        setState(() => _columnMap[keyName] = v);
        _reparseWithMapping();
      },
    );
  }

  Future<void> _import() async {
    final AppProvider provider = context.read<AppProvider>();
    final String? accountId = _accountId;
    if (accountId == null) return;
    final AccountCard account = provider.cards.firstWhere(
      (AccountCard card) => card.id == accountId,
      orElse: () => provider.cards.first,
    );

    setState(() => _busy = true);
    int imported = 0;
    int failed = 0;
    try {
      for (final ImportedTransaction item in _newItems) {
        final bool isExpense = item.isExpense;
        final List<Category> candidates = provider.categoriesFor(isExpense);
        String categoryId =
            _service.suggestCategoryId(item.description, candidates) ??
            (candidates.isEmpty ? '' : candidates.first.id);

        // El importe del archivo se convierte a la moneda de la cuenta antes
        // de guardarlo: si no, un extracto en USD importado a una cuenta CUP
        // crearía movimientos con el número sin convertir (12.50 en vez de
        // ~320 CUP) y corrompería los totales del mes. `convertCurrency`
        // devuelve el importe sin cambios cuando no hay tasa configurada
        // entre ambas monedas, que es el comportamiento histórico de la app.
        final double convertedAmount = provider.convertCurrency(
          item.amount,
          item.currency,
          account.currency,
        );

        final String? error = await provider.addTransaction(
          amount: convertedAmount,
          title: item.description,
          categoryId: categoryId,
          currency: account.currency,
          cardId: account.id,
          date: item.date,
          bypassBalanceCheck: true,
        );
        if (error == null) {
          imported++;
        } else {
          failed++;
        }
      }
      if (!mounted) return;
      setState(() {
        _parsed = null;
        _newItems = <ImportedTransaction>[];
        _fileName = null;
      });
      if (imported > 0) {
        CashSnack.success(
          context,
          context.t('import_success').replaceAll('{count}', '$imported'),
        );
      }
      if (failed > 0) {
        CashSnack.warning(
          context,
          context.t('import_partial').replaceAll('{count}', '$failed'),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}

class _PreviewList extends StatelessWidget {
  const _PreviewList({required this.items, required this.provider});

  final List<ImportedTransaction> items;
  final AppProvider provider;

  @override
  Widget build(BuildContext context) {
    final DateFormat dateFormat = DateFormat('dd/MM/yyyy');
    final int shown = items.length > 50 ? 50 : items.length;

    return CashCard(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: Column(
        children: [
          for (int i = 0; i < shown; i++) ...[
            if (i > 0) const Divider(height: 16),
            _PreviewRow(item: items[i], dateFormat: dateFormat),
          ],
          if (items.length > shown)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: Text(
                context
                    .t('import_more')
                    .replaceAll('{count}', '${items.length - shown}'),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? AppColors.textSecondaryDark
                      : AppColors.textSecondary,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PreviewRow extends StatelessWidget {
  const _PreviewRow({required this.item, required this.dateFormat});

  final ImportedTransaction item;
  final DateFormat dateFormat;

  @override
  Widget build(BuildContext context) {
    final bool isExpense = item.isExpense;
    final Color color = isExpense ? AppColors.error : AppColors.income;
    final String sign = isExpense ? '−' : '+';

    return Row(
      children: [
        SizedBox(
          width: 78,
          child: Text(
            dateFormat.format(item.date),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).brightness == Brightness.dark
                  ? AppColors.textSecondaryDark
                  : AppColors.textSecondary,
            ),
          ),
        ),
        Expanded(
          child: Text(
            item.description,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Text(
          '$sign${item.absoluteAmount.toFormattedString()} ${item.currency}',
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(fontWeight: FontWeight.w700, color: color),
        ),
      ],
    );
  }
}

class _MessageBanner extends StatelessWidget {
  const _MessageBanner({
    required this.icon,
    required this.color,
    required this.message,
  });

  final IconData icon;
  final Color color;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(message, style: Theme.of(context).textTheme.bodySmall),
          ),
        ],
      ),
    );
  }
}
