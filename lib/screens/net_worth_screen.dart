import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../models/net_worth_snapshot.dart';
import '../models/product.dart';
import '../providers/app_provider.dart';
import '../providers/business_provider.dart';
import '../providers/loan_provider.dart';
import '../services/localization_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../utils/number_format_utils.dart';
import '../widgets/design/cash_button.dart';
import '../widgets/design/cash_card.dart';
import '../widgets/design/cash_chart_card.dart';
import '../widgets/design/cash_section.dart';
import '../widgets/design/cash_snack.dart';

/// Desglose del patrimonio neto en la moneda principal.
class _NetWorthBreakdown {
  const _NetWorthBreakdown({
    required this.cash,
    required this.inventory,
    required this.receivables,
  });

  final double cash;
  final double inventory;
  final double receivables;

  double get assets => cash + inventory + receivables;
}

/// Dashboard de patrimonio neto.
///
/// Suma en la moneda principal los saldos de las cuentas, el inventario de los
/// negocios (a precio de venta) y el dinero pendiente de cobro de los préstamos.
/// Cada mes se puede guardar una foto del valor total para dibujar la evolución
/// en el tiempo sin recalcular el historial de movimientos.
class NetWorthScreen extends StatefulWidget {
  const NetWorthScreen({super.key});

  @override
  State<NetWorthScreen> createState() => _NetWorthScreenState();
}

class _NetWorthScreenState extends State<NetWorthScreen> {
  bool _autoSaved = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_autoSaved) return;
    _autoSaved = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => _autoRecord());
  }

  Future<void> _autoRecord() async {
    if (!mounted) return;
    final AppProvider app = context.read<AppProvider>();
    final BusinessProvider business = context.read<BusinessProvider>();
    final LoanProvider loans = context.read<LoanProvider>();
    // Espera a que los proveedores estén listos. Si no cargan, no guarda.
    final DateTime deadline = DateTime.now().add(const Duration(seconds: 10));
    while (mounted && DateTime.now().isBefore(deadline)) {
      if (app.isInitialized && business.isInitialized && loans.isInitialized) {
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    if (!mounted) return;
    if (!app.isInitialized || !business.isInitialized || !loans.isInitialized) {
      return;
    }
    final _NetWorthBreakdown breakdown = _computeBreakdown(
      app,
      business,
      loans,
    );
    // Guarda solo si el valor cambió; la salvaguarda vive en el provider.
    await app.recordNetWorthSnapshot(breakdown.assets, date: DateTime.now());
  }

  @override
  Widget build(BuildContext context) {
    final AppProvider app = context.watch<AppProvider>();
    final BusinessProvider business = context.watch<BusinessProvider>();
    final LoanProvider loans = context.watch<LoanProvider>();
    final _NetWorthBreakdown breakdown = _computeBreakdown(
      app,
      business,
      loans,
    );
    final String symbol = _currencySymbol(app);

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.transparent,
        centerTitle: true,
        title: Text(
          context.t('net_worth_title'),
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
          _HeroCard(
            value: breakdown.assets,
            symbol: symbol,
            snapshots: app.netWorthSnapshots,
            onSave: () => _saveSnapshot(context, app, breakdown.assets),
          ),
          const SizedBox(height: AppSpacing.lg),
          CashSection(
            title: context.t('net_worth_breakdown'),
            child: CashCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  _BreakdownRow(
                    icon: Icons.account_balance_wallet_outlined,
                    color: AppColors.primary,
                    label: context.t('net_worth_cash'),
                    hint: context.t('net_worth_cash_hint'),
                    value: '$symbol${breakdown.cash.toFormattedString()}',
                  ),
                  const Divider(height: 1),
                  _BreakdownRow(
                    icon: Icons.inventory_2_outlined,
                    color: AppColors.warning,
                    label: context.t('net_worth_inventory'),
                    hint: context.t('net_worth_inventory_hint'),
                    value: '$symbol${breakdown.inventory.toFormattedString()}',
                  ),
                  const Divider(height: 1),
                  _BreakdownRow(
                    icon: Icons.handshake_outlined,
                    color: AppColors.income,
                    label: context.t('net_worth_receivables'),
                    hint: context.t('net_worth_receivables_hint'),
                    value:
                        '$symbol${breakdown.receivables.toFormattedString()}',
                  ),
                  const Divider(height: 1),
                  _BreakdownRow(
                    icon: Icons.account_balance_outlined,
                    color: AppColors.textPrimary,
                    label: context.t('net_worth_total'),
                    value: '$symbol${breakdown.assets.toFormattedString()}',
                    emphasize: true,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          _HistoryChart(
            snapshots: app.netWorthSnapshots,
            currentValue: breakdown.assets,
            symbol: symbol,
          ),
        ],
      ),
    );
  }

  /// Convierte cada activo a la moneda principal antes de sumarlo.
  static _NetWorthBreakdown _computeBreakdown(
    AppProvider app,
    BusinessProvider business,
    LoanProvider loans,
  ) {
    final String main = app.mainCurrency;

    final double cash = app.getTotalBalanceInMainCurrency();

    double inventory = 0;
    for (final Product product in business.allProducts) {
      final double stock = product.currentStock;
      if (stock <= 0) continue;
      inventory += app.convertCurrency(
        stock * product.salePrice,
        product.currency,
        main,
      );
    }

    double receivables = 0;
    for (final loan in loans.loans) {
      if (loan.status == 'written_off') continue;
      if (loan.remainingAmount <= 0) continue;
      receivables += app.convertCurrency(
        loan.remainingAmount,
        loan.currency,
        main,
      );
    }

    return _NetWorthBreakdown(
      cash: cash,
      inventory: inventory,
      receivables: receivables,
    );
  }

  String _currencySymbol(AppProvider app) {
    for (final Currency currency in app.availableCurrencies) {
      if (currency.code == app.mainCurrency) return currency.symbol;
    }
    return app.mainCurrency;
  }

  Future<void> _saveSnapshot(
    BuildContext context,
    AppProvider app,
    double value,
  ) async {
    final bool saved = await app.recordNetWorthSnapshot(value);
    if (context.mounted) {
      if (saved) {
        CashSnack.success(context, context.t('net_worth_saved'));
      } else {
        CashSnack.show(context, context.t('net_worth_already_current'));
      }
    }
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({
    required this.value,
    required this.symbol,
    required this.snapshots,
    required this.onSave,
  });

  final double value;
  final String symbol;
  final List<NetWorthSnapshot> snapshots;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final double? change = _monthlyChange();

    return CashCard(
      padding: EdgeInsets.zero,
      gradient: isDark ? AppColors.darkGradient : AppColors.heroGradient,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.t('net_worth_current'),
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: Colors.white.withValues(alpha: 0.82)),
            ),
            const SizedBox(height: AppSpacing.xs),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                '$symbol${value.toFormattedString()}',
                style: Theme.of(context).textTheme.displaySmall?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
              ),
            ),
            if (change != null) ...[
              const SizedBox(height: AppSpacing.xs),
              Row(
                children: [
                  Icon(
                    change >= 0
                        ? Icons.trending_up_rounded
                        : Icons.trending_down_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      context
                          .t('net_worth_month_change')
                          .replaceAll(
                            '{value}',
                            '$symbol${change.abs().toFormattedString()}',
                          ),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Colors.white.withValues(alpha: 0.9),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            CashButton(
              label: context.t('net_worth_save_snapshot'),
              type: CashButtonType.secondary,
              height: 46,
              icon: const Icon(Icons.camera_alt_outlined, size: 20),
              onPressed: onSave,
            ),
          ],
        ),
      ),
    );
  }

  /// Diferencia entre la foto de este mes y la anterior.
  ///
  /// Devuelve `null` cuando todavía no hay dos fotos comparables.
  double? _monthlyChange() {
    if (snapshots.length < 2) return null;
    final NetWorthSnapshot last = snapshots.last;
    final NetWorthSnapshot previous = snapshots[snapshots.length - 2];
    return last.value - previous.value;
  }
}

class _BreakdownRow extends StatelessWidget {
  const _BreakdownRow({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    this.hint,
    this.emphasize = false,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final String? hint;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color secondary = isDark
        ? AppColors.textSecondaryDark
        : AppColors.textSecondary;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.md,
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: color.withValues(alpha: isDark ? 0.22 : 0.14),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: emphasize ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),
                if (hint != null)
                  Text(
                    hint!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: secondary,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Text(
            value,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: emphasize ? FontWeight.w800 : FontWeight.w700,
              fontSize: emphasize ? 16 : null,
            ),
          ),
        ],
      ),
    );
  }
}

class _HistoryChart extends StatelessWidget {
  const _HistoryChart({
    required this.snapshots,
    required this.currentValue,
    required this.symbol,
  });

  final List<NetWorthSnapshot> snapshots;
  final double currentValue;
  final String symbol;

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final ThemeData theme = Theme.of(context);
    final String locale = Localizations.localeOf(context).toString();
    final DateFormat monthFormat = DateFormat.MMM(locale);

    if (snapshots.isEmpty) {
      return CashCard(
        child: Row(
          children: [
            Icon(
              Icons.show_chart_rounded,
              color: isDark
                  ? AppColors.textSecondaryDark
                  : AppColors.textSecondary,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                context.t('net_worth_chart_empty'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: isDark
                      ? AppColors.textSecondaryDark
                      : AppColors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final List<NetWorthSnapshot> shown = snapshots.length > 12
        ? snapshots.sublist(snapshots.length - 12)
        : snapshots;
    final bool animate = !MediaQuery.disableAnimationsOf(context);

    final List<FlSpot> spots = <FlSpot>[
      for (int i = 0; i < shown.length; i++)
        FlSpot(i.toDouble(), shown[i].value),
    ];

    double minValue = shown.first.value;
    for (final NetWorthSnapshot snapshot in shown) {
      if (snapshot.value < minValue) minValue = snapshot.value;
    }
    final double minY = (minValue * 0.9).floorToDouble();
    final double maxY = shown
        .map((NetWorthSnapshot s) => s.value)
        .reduce((double a, double b) => a > b ? a : b);

    final Color lineColor = AppColors.primary;
    final int labelStep = (shown.length / 5).ceil().clamp(1, 999);

    return CashChartCard(
      title: context.t('net_worth_evolution'),
      subtitle: context.t('net_worth_evolution_desc'),
      chart: LineChart(
        duration: animate ? const Duration(milliseconds: 450) : Duration.zero,
        curve: Curves.easeOutCubic,
        LineChartData(
          minX: 0,
          maxX: (shown.length - 1).toDouble(),
          minY: minY,
          maxY: maxY == minY ? maxY + 1 : maxY,
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            getDrawingHorizontalLine: (double value) =>
                FlLine(color: CashChartCard.gridColor(context), strokeWidth: 1),
          ),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
            rightTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 46,
                getTitlesWidget: (double value, TitleMeta meta) => Padding(
                  padding: const EdgeInsets.only(right: AppSpacing.xs),
                  child: Text(
                    '$symbol${_short(value)}',
                    maxLines: 1,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: CashChartCard.axisColor(context),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 26,
                interval: 1,
                getTitlesWidget: (double value, TitleMeta meta) {
                  final int index = value.round();
                  if (index % labelStep != 0 ||
                      index < 0 ||
                      index >= shown.length) {
                    return const SizedBox.shrink();
                  }
                  final DateTime date = DateTime.parse(
                    '${shown[index].monthKey}-01',
                  );
                  return Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.xs),
                    child: Text(
                      monthFormat.format(date),
                      maxLines: 1,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: CashChartCard.axisColor(context),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          lineTouchData: LineTouchData(
            handleBuiltInTouches: false,
            touchTooltipData: LineTouchTooltipData(
              getTooltipColor: (_) => CashChartCard.tooltipColor(context),
              tooltipBorderRadius: BorderRadius.circular(AppRadius.sm),
              getTooltipItems: (List<LineBarSpot> touched) => touched
                  .map(
                    (LineBarSpot spot) => LineTooltipItem(
                      '$symbol${spot.y.toFormattedString()}',
                      TextStyle(
                        color: CashChartCard.tooltipTextColor(context),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
          lineBarsData: <LineChartBarData>[
            LineChartBarData(
              spots: spots,
              isCurved: true,
              curveSmoothness: 0.24,
              preventCurveOverShooting: true,
              color: lineColor,
              barWidth: 3,
              isStrokeCapRound: true,
              dotData: const FlDotData(show: false),
              belowBarData: BarAreaData(
                show: true,
                color: lineColor.withValues(alpha: isDark ? 0.22 : 0.12),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Abrevia el importe del eje para que las etiquetas no se solapen.
  String _short(double value) {
    final double abs = value.abs();
    if (abs >= 1000000) return '${(value / 1000000).toStringAsFixed(1)}M';
    if (abs >= 1000) return '${(value / 1000).toStringAsFixed(1)}k';
    return value.toStringAsFixed(0);
  }
}
