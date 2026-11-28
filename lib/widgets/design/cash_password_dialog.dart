import 'package:material_ui/material_ui.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_spacing.dart';
import 'cash_button.dart';
import 'cash_input.dart';

/// Pide la contraseña elegida por el usuario para cifrar o restaurar un
/// respaldo. En modo creación pide también la confirmación.
///
/// Devuelve `null` si se cancela. Nunca guarda la contraseña.
Future<String?> showCashPasswordDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String passwordLabel,
  required String confirmLabel,
  required String cancelLabel,
  required String confirmPasswordLabel,
  required String shortError,
  required String mismatchError,
  bool confirmPassword = false,
}) {
  return showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (BuildContext ctx) => _CashPasswordDialog(
      title: title,
      message: message,
      passwordLabel: passwordLabel,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel,
      confirmPasswordLabel: confirmPasswordLabel,
      shortError: shortError,
      mismatchError: mismatchError,
      confirmPassword: confirmPassword,
    ),
  );
}

class _CashPasswordDialog extends StatefulWidget {
  const _CashPasswordDialog({
    required this.title,
    required this.message,
    required this.passwordLabel,
    required this.confirmLabel,
    required this.cancelLabel,
    required this.confirmPasswordLabel,
    required this.shortError,
    required this.mismatchError,
    required this.confirmPassword,
  });

  final String title;
  final String message;
  final String passwordLabel;
  final String confirmLabel;
  final String cancelLabel;
  final String confirmPasswordLabel;
  final String shortError;
  final String mismatchError;
  final bool confirmPassword;

  @override
  State<_CashPasswordDialog> createState() => _CashPasswordDialogState();
}

class _CashPasswordDialogState extends State<_CashPasswordDialog> {
  final TextEditingController _password = TextEditingController();
  final TextEditingController _confirmation = TextEditingController();
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  void _submit() {
    final String value = _password.text;
    if (value.length < 8) {
      setState(() => _error = widget.shortError);
      return;
    }
    if (widget.confirmPassword && value != _confirmation.text) {
      setState(() => _error = widget.mismatchError);
      return;
    }
    Navigator.pop(context, value);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: const RoundedRectangleBorder(borderRadius: AppRadius.radiusXxl),
      icon: const Icon(Icons.lock_outline_rounded, color: AppColors.primary),
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(widget.message),
          const SizedBox(height: AppSpacing.md),
          CashInput(
            controller: _password,
            label: widget.passwordLabel,
            obscureText: _obscure,
            autofocus: true,
            textInputAction: widget.confirmPassword
                ? TextInputAction.next
                : TextInputAction.done,
            onSubmitted: (_) {
              if (!widget.confirmPassword) _submit();
            },
            suffix: IconButton(
              icon: Icon(
                _obscure
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
              ),
              tooltip: _obscure ? 'Mostrar' : 'Ocultar',
              onPressed: () => setState(() => _obscure = !_obscure),
            ),
          ),
          if (widget.confirmPassword) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            CashInput(
              controller: _confirmation,
              label: widget.confirmPasswordLabel,
              obscureText: _obscure,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
            ),
          ],
          if (_error != null) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            Text(
              _error!,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: Theme.of(context).colorScheme.error),
            ),
          ],
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(widget.cancelLabel),
        ),
        CashButton(
          label: widget.confirmLabel,
          fullWidth: false,
          onPressed: _submit,
        ),
      ],
    );
  }
}
