import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/saving_goal.dart';
import '../providers/app_provider.dart';
import '../services/localization_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../utils/number_format_utils.dart';
import '../widgets/design/cash_card.dart';
import '../widgets/design/cash_empty_state.dart';
import '../widgets/design/cash_floating_button.dart';
import '../widgets/design/cash_progress_bar.dart';
import '../widgets/design/cash_snack.dart';

/// Lista de metas de ahorro con su progreso.
///
/// Cada meta guarda sólo el objetivo y lo aportado; el porcentaje se calcula en
/// el modelo para que la barra y el texto nunca se contradigan. Los aportes son
/// acumulativos y se pueden retirar con importes negativos desde el mismo
/// diálogo.
class SavingsGoalsScreen extends StatelessWidget {
  const SavingsGoalsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.transparent,
        centerTitle: true,
        title: Text(
          context.t('savings_goals_title'),
          style: Theme.of(context).textTheme.titleLarge
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
      ),
      body: Consumer<AppProvider>(
        builder: (context, provider, _) {
          final List<SavingGoal> goals = provider.savingGoals;
          if (goals.isEmpty) {
            return CashEmptyState(
              icon: Icons.savings_outlined,
              title: context.t('savings_goal_empty_title'),
              message: context.t('savings_goal_empty_message'),
              buttonLabel: context.t('savings_goal_new'),
              onButtonPressed: () => _openGoalForm(context, provider),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.screenHorizontal,
              vertical: AppSpacing.screenVertical,
            ),
            itemCount: goals.length + 1,
            separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
            itemBuilder: (context, index) {
              if (index == 0) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: Text(
                    context.t('savings_goals_subtitle'),
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).brightness == Brightness.dark
                          ? AppColors.textSecondaryDark
                          : AppColors.textSecondary,
                    ),
                  ),
                );
              }
              return _GoalCard(goal: goals[index - 1]);
            },
          );
        },
      ),
      floatingActionButton: Builder(
        builder: (fabContext) => CashFloatingButton(
          heroTag: 'savings_goal_add',
          icon: Icons.add_rounded,
          label: context.t('savings_goal_new'),
          onPressed: () {
            final AppProvider provider = context.read<AppProvider>();
            _openGoalForm(context, provider);
          },
        ),
      ),
    );
  }
}

class _GoalCard extends StatelessWidget {
  const _GoalCard({required this.goal});

  final SavingGoal goal;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color secondary = isDark
        ? AppColors.textSecondaryDark
        : AppColors.textSecondary;
    final Color accent = Color(goal.colorValue);
    final String symbol = _currencySymbol(context, goal.currency);

    final DateFormat dateFormat = DateFormat('dd/MM/yyyy');

    return CashCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: isDark ? 0.22 : 0.14),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  goal.isCompleted
                      ? Icons.check_circle_outline_rounded
                      : Icons.savings_outlined,
                  color: accent,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      goal.name,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (goal.deadline != null)
                      Text(
                        '${context.t('savings_goal_deadline')}: '
                        '${dateFormat.format(goal.deadline!)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: secondary,
                        ),
                      ),
                  ],
                ),
              ),
              if (goal.isCompleted)
                Icon(Icons.verified_rounded, color: accent, size: 22),
              IconButton(
                tooltip: context.t('edit'),
                icon: const Icon(Icons.edit_outlined, size: 20),
                onPressed: () =>
                    _openGoalForm(context, context.read<AppProvider>(), goal),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Text(
                '$symbol${goal.currentAmount.toFormattedString()}',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: accent,
                ),
              ),
              Text(
                ' / $symbol${goal.targetAmount.toFormattedString()}',
                style: theme.textTheme.bodyMedium?.copyWith(color: secondary),
              ),
              const Spacer(),
              Text(
                '${goal.progressPercent}%',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          CashProgressBar(value: goal.progress, color: accent),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              Expanded(
                child: Text(
                  goal.isCompleted
                      ? context.t('savings_goal_completed')
                      : '${context.t('savings_goal_remaining')}: '
                            '$symbol${goal.remaining.toFormattedString()}',
                  style: theme.textTheme.bodySmall?.copyWith(color: secondary),
                ),
              ),
              TextButton.icon(
                onPressed: () => _openContribution(context, goal),
                icon: const Icon(Icons.add_card_rounded, size: 18),
                label: Text(context.t('savings_goal_contribute')),
              ),
            ],
          ),
          Builder(
            builder: (context) {
              final DateTime now = DateTime.now();
              final double? monthly = goal.suggestedMonthlySaving(now);
              final DateTime? estimated = goal.estimatedCompletionDate(now);
              if (monthly == null) {
                return const SizedBox.shrink();
              }
              final String amount = '$symbol${monthly.toFormattedString()}';
              final String text;
              if (estimated != null) {
                final DateFormat df = DateFormat('dd/MM/yyyy');
                text = context
                    .t('savings_goal_suggestion_row')
                    .replaceAll('{amount}', amount)
                    .replaceAll('{date}', df.format(estimated));
              } else if (goal.deadline != null) {
                // Con fecha límite mostramos solo la sugerencia mensual.
                text =
                    '${context.t('savings_goal_monthly_suggestion')}: $amount';
              } else {
                return const SizedBox.shrink();
              }
              return Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xs),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.lightbulb_outline_rounded,
                      size: 16,
                      color: secondary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        text,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: secondary,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

String _currencySymbol(BuildContext context, String code) {
  final AppProvider provider = context.read<AppProvider>();
  for (final currency in provider.availableCurrencies) {
    if (currency.code == code) return currency.symbol;
  }
  return code;
}

Future<void> _openGoalForm(
  BuildContext context,
  AppProvider provider, [
  SavingGoal? goal,
]) async {
  final _GoalFormResult? result = await showDialog<_GoalFormResult>(
    context: context,
    builder: (_) => _GoalFormDialog(goal: goal),
  );
  if (result == null) return;

  try {
    if (goal == null) {
      final SavingGoal created = await provider.addSavingGoal(
        name: result.name,
        targetAmount: result.targetAmount,
        currency: result.currency,
        deadline: result.deadline,
        colorValue: result.colorValue,
      );
      if (result.initialAmount > 0) {
        await provider.contributeToSavingGoal(created.id, result.initialAmount);
      }
      if (context.mounted) {
        CashSnack.success(context, context.t('savings_goal_added'));
      }
    } else {
      await provider.updateSavingGoal(
        goal.copyWith(
          name: result.name,
          targetAmount: result.targetAmount,
          currency: result.currency,
          deadline: result.deadline,
          clearDeadline: result.deadline == null,
          colorValue: result.colorValue,
        ),
      );
      if (context.mounted) {
        CashSnack.success(context, context.t('savings_goal_updated'));
      }
    }
  } catch (_) {
    if (context.mounted) {
      CashSnack.error(context, context.t('operation_failed'));
    }
  }
}

Future<void> _openContribution(BuildContext context, SavingGoal goal) async {
  final double? amount = await showDialog<double>(
    context: context,
    builder: (_) => _ContributionDialog(goal: goal),
  );
  if (amount == null || amount == 0) return;
  if (!context.mounted) return;
  final AppProvider provider = context.read<AppProvider>();
  await provider.contributeToSavingGoal(goal.id, amount);
  if (context.mounted) {
    CashSnack.success(context, context.t('savings_goal_contributed'));
  }
}

class _GoalFormResult {
  const _GoalFormResult({
    required this.name,
    required this.targetAmount,
    required this.initialAmount,
    required this.currency,
    required this.deadline,
    required this.colorValue,
  });

  final String name;
  final double targetAmount;
  final double initialAmount;
  final String currency;
  final DateTime? deadline;
  final int colorValue;
}

class _GoalFormDialog extends StatefulWidget {
  const _GoalFormDialog({this.goal});

  final SavingGoal? goal;

  @override
  State<_GoalFormDialog> createState() => _GoalFormDialogState();
}

class _GoalFormDialogState extends State<_GoalFormDialog> {
  late final TextEditingController _name;
  late final TextEditingController _target;
  late final TextEditingController _initial;
  late String _currency;
  late DateTime? _deadline;
  late int _colorValue;

  static const List<int> _palette = <int>[
    0xFF22C55E,
    0xFF3B82F6,
    0xFFF59E0B,
    0xFFEF4444,
    0xFF8B5CF6,
    0xFF06B6D4,
  ];

  @override
  void initState() {
    super.initState();
    final SavingGoal? goal = widget.goal;
    _name = TextEditingController(text: goal?.name ?? '');
    _target = TextEditingController(
      text: goal != null ? goal.targetAmount.toStringAsFixed(2) : '',
    );
    _initial = TextEditingController();
    _currency = goal?.currency ?? context.read<AppProvider>().mainCurrency;
    _deadline = goal?.deadline;
    _colorValue = goal?.colorValue ?? _palette.first;
  }

  @override
  void dispose() {
    _name.dispose();
    _target.dispose();
    _initial.dispose();
    super.dispose();
  }

  void _submit() {
    final String name = _name.text.trim();
    final double? target = double.tryParse(_target.text.replaceAll(',', '.'));
    final double initial =
        double.tryParse(_initial.text.replaceAll(',', '.')) ?? 0;
    if (name.isEmpty) {
      CashSnack.error(context, context.t('savings_goal_invalid_name'));
      return;
    }
    if (target == null || target <= 0) {
      CashSnack.error(context, context.t('savings_goal_invalid_target'));
      return;
    }
    Navigator.pop(
      context,
      _GoalFormResult(
        name: name,
        targetAmount: target,
        initialAmount: initial,
        currency: _currency,
        deadline: _deadline,
        colorValue: _colorValue,
      ),
    );
  }

  Future<void> _pickDeadline() async {
    final DateTime now = DateTime.now();
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _deadline ?? now.add(const Duration(days: 30)),
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 20),
    );
    if (picked != null) setState(() => _deadline = picked);
  }

  @override
  Widget build(BuildContext context) {
    final AppProvider provider = context.read<AppProvider>();
    final DateFormat format = DateFormat('dd/MM/yyyy');
    final bool isEdit = widget.goal != null;

    return AlertDialog(
      title: Text(
        isEdit ? context.t('savings_goal_edit') : context.t('savings_goal_new'),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: context.t('savings_goal_name'),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: _target,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: context.t('savings_goal_target'),
                prefixIcon: const Icon(Icons.flag_outlined),
              ),
            ),
            if (!isEdit) ...[
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _initial,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: context.t('savings_goal_initial_amount'),
                  prefixIcon: const Icon(Icons.add_card_outlined),
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.sm),
            DropdownButtonFormField<String>(
              initialValue: _currency,
              decoration: InputDecoration(
                labelText: context.t('savings_goal_currency'),
              ),
              items: provider.availableCurrencies
                  .map(
                    (c) => DropdownMenuItem<String>(
                      value: c.code,
                      child: Text('${c.code} · ${c.symbol}'),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value != null) setState(() => _currency = value);
              },
            ),
            const SizedBox(height: AppSpacing.sm),
            OutlinedButton.icon(
              onPressed: _pickDeadline,
              icon: const Icon(Icons.event_outlined),
              label: Text(
                _deadline == null
                    ? context.t('savings_goal_no_deadline')
                    : format.format(_deadline!),
              ),
            ),
            if (_deadline != null)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => setState(() => _deadline = null),
                  child: Text(context.t('savings_goal_clear_deadline')),
                ),
              ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: 10,
              children: _palette
                  .map(
                    (int value) => GestureDetector(
                      onTap: () => setState(() => _colorValue = value),
                      child: Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: Color(value),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _colorValue == value
                                ? Theme.of(context).colorScheme.onSurface
                                : Colors.transparent,
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.t('cancel')),
        ),
        FilledButton(onPressed: _submit, child: Text(context.t('save'))),
      ],
    );
  }
}

class _ContributionDialog extends StatefulWidget {
  const _ContributionDialog({required this.goal});

  final SavingGoal goal;

  @override
  State<_ContributionDialog> createState() => _ContributionDialogState();
}

class _ContributionDialogState extends State<_ContributionDialog> {
  final TextEditingController _amount = TextEditingController();

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _submit({bool withdraw = false}) {
    final double? value = double.tryParse(
      _amount.text.trim().replaceAll(',', '.'),
    );
    if (value == null || value <= 0) {
      CashSnack.error(context, context.t('savings_goal_invalid_amount'));
      return;
    }
    Navigator.pop(context, withdraw ? -value : value);
  }

  @override
  Widget build(BuildContext context) {
    final String symbol = _currencySymbol(context, widget.goal.currency);
    return AlertDialog(
      title: Text(context.t('savings_goal_contribute')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.goal.name,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: AppSpacing.sm),
          TextField(
            controller: _amount,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: context.t('savings_goal_contribution_amount'),
              prefixText: '$symbol ',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => _submit(withdraw: true),
          child: Text(context.t('savings_goal_withdraw')),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.t('cancel')),
        ),
        FilledButton(onPressed: _submit, child: Text(context.t('confirm'))),
      ],
    );
  }
}
