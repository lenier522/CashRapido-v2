import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/exchange_rate_history_entry.dart';
import '../providers/app_provider.dart';
import '../services/localization_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../utils/number_format_utils.dart';
import '../widgets/design/cash_card.dart';
import '../widgets/design/cash_dialog.dart';
import '../widgets/design/cash_empty_state.dart';
import '../widgets/design/cash_snack.dart';

/// Historial de las tasas de cambio que el usuario ha guardado.
///
/// Muestra los cambios de más reciente a más antiguo. Borrar el historial no
/// afecta a las tasas configuradas.
class ExchangeRateHistoryScreen extends StatelessWidget {
  const ExchangeRateHistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final AppProvider provider = Provider.of<AppProvider>(context);
    final List<ExchangeRateHistoryEntry> entries = provider.exchangeRateHistory;
    final List<ExchangeRateHistoryEntry?> previousEntries = _previousEntries(
      entries,
    );

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(context.t('exchange_rate_history_title')),
        centerTitle: true,
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          if (entries.isNotEmpty)
            IconButton(
              tooltip: context.t('clear_exchange_rate_history'),
              icon: const Icon(Icons.delete_sweep_outlined),
              onPressed: () => _confirmClear(context, provider),
            ),
        ],
      ),
      body: entries.isEmpty
          ? CashEmptyState(
              icon: Icons.currency_exchange_rounded,
              title: context.t('exchange_rate_history_empty'),
              message: context.t('exchange_rate_history_empty_desc'),
            )
          : ListView.separated(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.screenHorizontal,
                vertical: AppSpacing.screenVertical,
              ),
              itemCount: entries.length,
              separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
              itemBuilder: (BuildContext context, int index) => _HistoryTile(
                entry: entries[index],
                previous: previousEntries[index],
              ),
            ),
    );
  }

  Future<void> _confirmClear(BuildContext context, AppProvider provider) async {
    final bool? confirmed = await showCashConfirmDialog(
      context,
      title: context.t('clear_exchange_rate_history'),
      message: context.t('clear_exchange_rate_history_desc'),
      confirmLabel: context.t('clear_exchange_rate_history'),
      cancelLabel: context.t('cancel'),
      icon: Icons.delete_sweep_outlined,
    );
    if (confirmed != true) return;

    await provider.clearExchangeRateHistory();
    if (!context.mounted) return;
    CashSnack.success(context, context.t('exchange_rate_history_cleared'));
  }

  /// Devuelve, para cada entrada, el registro anterior del mismo par.
  ///
  /// La lista llega de más reciente a más antiguo, así que se recorre al revés
  /// guardando la última tasa vista de cada par. La dirección no importa: el
  /// par se identifica con sus dos monedas ordenadas.
  List<ExchangeRateHistoryEntry?> _previousEntries(
    List<ExchangeRateHistoryEntry> entries,
  ) {
    final Map<String, ExchangeRateHistoryEntry> latest =
        <String, ExchangeRateHistoryEntry>{};
    final List<ExchangeRateHistoryEntry?> previous =
        List<ExchangeRateHistoryEntry?>.filled(entries.length, null);

    for (int i = entries.length - 1; i >= 0; i -= 1) {
      final ExchangeRateHistoryEntry entry = entries[i];
      final String key = _pairKey(entry);
      previous[i] = latest[key];
      latest[key] = entry;
    }
    return previous;
  }

  static String _pairKey(ExchangeRateHistoryEntry entry) {
    final List<String> codes = <String>[entry.fromCode, entry.toCode]..sort();
    return '${codes[0]}|${codes[1]}';
  }
}

class _HistoryTile extends StatelessWidget {
  const _HistoryTile({required this.entry, this.previous});

  final ExchangeRateHistoryEntry entry;

  /// Registro anterior del mismo par, si lo hay.
  final ExchangeRateHistoryEntry? previous;

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color secondaryText = isDark
        ? AppColors.textSecondaryDark
        : AppColors.textSecondary;
    final ExchangeRateHistoryEntry? previousEntry = previous;
    final double? variation = previousEntry == null
        ? null
        : entry.variationFrom(previousEntry);

    return CashCard(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: isDark ? AppColors.surfaceDark2 : AppColors.primarySurface,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.currency_exchange_rounded,
              size: 20,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '1 ${entry.fromCode} = '
                  '${_formatRate(entry.rate)} ${entry.toCode}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  DateFormat('dd/MM/yyyy HH:mm').format(entry.savedAt),
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: secondaryText),
                ),
              ],
            ),
          ),
          if (variation != null) ...[
            const SizedBox(width: AppSpacing.sm),
            _VariationBadge(variation: variation),
          ],
        ],
      ),
    );
  }

  /// Mantiene la misma precisión que el formulario de tasas: los valores
  /// pequeños necesitan más decimales para no perder información.
  String _formatRate(double rate) {
    if (!rate.isFinite || rate <= 0) return '-';
    if (rate >= 1000) return rate.toStringAsFixed(2);
    if (rate < 0.00000001) return rate.toString();
    if (rate >= 1) {
      return rate
          .toStringAsFixed(4)
          .replaceFirst(RegExp(r'0+$'), '')
          .replaceFirst(RegExp(r'\.$'), '');
    }
    return rate
        .toStringAsFixed(8)
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }
}

/// Distintivo con la variación porcentual frente al registro anterior.
class _VariationBadge extends StatelessWidget {
  const _VariationBadge({required this.variation});

  final double variation;

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    // Por debajo de medio centésimo el porcentaje se redondea a 0,00.
    final bool flat = variation.abs() < 0.005;
    final bool up = variation > 0;
    final Color color = flat
        ? (isDark ? AppColors.textSecondaryDark : AppColors.textSecondary)
        : up
        ? AppColors.income
        : AppColors.expense;
    final IconData icon = flat
        ? Icons.trending_flat_rounded
        : up
        ? Icons.trending_up_rounded
        : Icons.trending_down_rounded;
    final double shown = flat ? 0 : variation;
    final String label =
        '${shown > 0 ? '+' : ''}${shown.toFormattedString(2)}%';

    return Tooltip(
      message: context.t('exchange_rate_history_variation'),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.xs,
        ),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: AppRadius.radiusFull,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 3),
            Text(
              label,
              maxLines: 1,
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: color, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}
