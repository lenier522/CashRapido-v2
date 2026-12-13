import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../providers/app_provider.dart';
import '../../providers/business_provider.dart';
import '../../providers/loan_provider.dart';
import '../../services/localization_service.dart';
import '../../services/supabase_service.dart';
import '../../services/support_chat_service.dart';
import '../../services/whatsapp_share_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_spacing.dart';
import '../../utils/export_email_helper.dart';
import '../../widgets/design/cash_button.dart';
import '../../widgets/design/cash_dialog.dart';
import '../../widgets/design/cash_nav_group.dart';
import '../../widgets/design/cash_password_dialog.dart';
import '../../widgets/design/cash_snack.dart';
import '../licenses_screen.dart';
import '../support/support_chat_screen.dart';
import '../support/support_inbox_screen.dart';
import 'account_details_screen.dart';
import 'app_icon_screen.dart';
import 'cloud_backup_screen.dart';
import 'profile_helpers.dart';
import 'promo_code_screen.dart';

/// Apartado «Mi Cuenta» de Perfil.
///
/// Reúne cuenta, licencias, canje de códigos, exportación, importación y
/// restablecimiento. Todas las acciones reutilizan los métodos existentes de
/// los proveedores: no se duplica lógica de licencias, exportación ni copias.
class MyAccountScreen extends StatefulWidget {
  const MyAccountScreen({super.key});

  @override
  State<MyAccountScreen> createState() => _MyAccountScreenState();
}

class _MyAccountScreenState extends State<MyAccountScreen> {
  /// Identificador de la operación de datos en curso (evita reentradas).
  String? _busy;

  /// `true` cuando la cuenta conectada pertenece al equipo de soporte.
  bool _isSupport = false;

  @override
  void initState() {
    super.initState();
    _checkSupport();
  }

  /// Pregunta al servidor si la cuenta es de soporte para mostrar la bandeja.
  ///
  /// Si falla (sin red) la fila simplemente no aparece: la app sigue igual.
  Future<void> _checkSupport() async {
    if (!SupabaseService.isSignedIn) return;
    try {
      final bool isSupport = await SupportChatService.isSupportAdmin();
      if (mounted) setState(() => _isSupport = isSupport);
    } catch (_) {
      // Sin conexión no se muestra la bandeja; no es un error para el usuario.
    }
  }

  Future<void> _pickExportFormat() async {
    final AppProvider provider = context.read<AppProvider>();
    if (!provider.canExportExcel && !provider.canExportPDF) {
      showFeatureLockedDialog(context);
      return;
    }

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (BuildContext ctx) {
        final bool isDark = Theme.of(ctx).brightness == Brightness.dark;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Material(
              color: isDark ? AppColors.surfaceDark2 : AppColors.surfaceLight,
              borderRadius: AppRadius.radiusXl,
              clipBehavior: Clip.antiAlias,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Text(
                      context.t('export_choose_title'),
                      style: Theme.of(ctx).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  CashNavRow(
                    icon: Icons.table_chart_outlined,
                    title: context.t('export_excel'),
                    subtitle: context.t('export_excel_sub'),
                    onTap: () {
                      Navigator.pop(ctx);
                      _export('excel');
                    },
                  ),
                  CashNavRow(
                    icon: Icons.picture_as_pdf_outlined,
                    title: context.t('export_pdf'),
                    subtitle: context.t('export_pdf_sub'),
                    onTap: () {
                      Navigator.pop(ctx);
                      _export('pdf');
                    },
                  ),
                  if (provider.canExportPDF)
                    CashNavRow(
                      icon: Icons.chat_bubble_outline_rounded,
                      iconColor: AppColors.whatsapp,
                      title: context.t('whatsapp_send_pdf'),
                      subtitle: context.t('whatsapp_send_pdf_sub'),
                      onTap: () {
                        Navigator.pop(ctx);
                        _export('whatsapp');
                      },
                    ),
                  if (provider.canExportPDF)
                    CashNavRow(
                      icon: Icons.mail_outline_rounded,
                      title: context.t('export_email'),
                      subtitle: context.t('export_email_sub'),
                      onTap: () {
                        Navigator.pop(ctx);
                        _export('email');
                      },
                    ),
                  const SizedBox(height: AppSpacing.sm),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _export(String format) async {
    if (_busy != null) return;
    final AppProvider provider = context.read<AppProvider>();
    final BusinessProvider business = context.read<BusinessProvider>();
    setState(() => _busy = 'export');
    try {
      final String path = format == 'excel'
          ? await provider.exportToExcel(
              businesses: business.businesses,
              products: business.products,
              sales: business.sales,
              businessExpenses: business.expenses,
            )
          : await provider.exportToPDF(
              businesses: business.businesses,
              products: business.products,
              sales: business.sales,
              businessExpenses: business.expenses,
            );
      if (!mounted) return;
      if (format == 'whatsapp') {
        final bool ready = await WhatsAppShareService.shareFiles(
          <String>[path],
          text: context.t('whatsapp_report_caption'),
        );
        if (!mounted) return;
        if (ready) {
          CashSnack.success(context, context.t('whatsapp_share_ready'));
        } else {
          CashSnack.error(context, context.t('whatsapp_not_available'));
        }
        return;
      }
      if (format == 'email') {
        await sendReportByEmail(context, filePath: path);
        return;
      }
      await provider.shareFile(path);
    } catch (_) {
      if (mounted) CashSnack.error(context, context.t('export_error'));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _backupLocal() async {
    if (_busy != null) return;
    final AppProvider provider = context.read<AppProvider>();
    if (!provider.canBackupLocal) {
      showFeatureLockedDialog(context);
      return;
    }
    setState(() => _busy = 'backup');
    try {
      await provider.backupToLocal();
      if (!mounted) return;
      CashSnack.success(context, context.t('backup_success'));
    } catch (_) {
      if (mounted) CashSnack.error(context, context.t('backup_error'));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  /// Pide una contraseña elegida por el usuario y genera un respaldo cifrado.
  Future<void> _backupEncrypted() async {
    if (_busy != null) return;
    final AppProvider provider = context.read<AppProvider>();
    if (!provider.canBackupLocal) {
      showFeatureLockedDialog(context);
      return;
    }

    final String? password = await showCashPasswordDialog(
      context,
      title: context.t('encrypted_backup_title'),
      message: context.t('backup_password_note'),
      passwordLabel: context.t('backup_password_label'),
      confirmLabel: context.t('backup_action'),
      cancelLabel: context.t('cancel'),
      confirmPasswordLabel: context.t('backup_password_confirm_label'),
      shortError: context.t('backup_password_short'),
      mismatchError: context.t('backup_password_mismatch'),
      confirmPassword: true,
    );
    if (password == null || !mounted) return;

    setState(() => _busy = 'backup_encrypted');
    try {
      await provider.backupToLocalEncrypted(password);
      if (!mounted) return;
      CashSnack.success(context, context.t('backup_encrypted_success'));
    } catch (_) {
      if (mounted) CashSnack.error(context, context.t('backup_encrypted_error'));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  /// Restaura un respaldo cifrado con la contraseña que eligió el usuario.
  Future<void> _importEncrypted() async {
    if (_busy != null) return;
    final AppProvider provider = context.read<AppProvider>();
    if (!provider.canImportData || !provider.canBackupLocal) {
      showFeatureLockedDialog(context);
      return;
    }

    final bool? confirm = await showCashConfirmDialog(
      context,
      title: context.t('confirm_import'),
      message: context.t('import_warning'),
      confirmLabel: context.t('confirm'),
      cancelLabel: context.t('cancel'),
      icon: Icons.file_upload_outlined,
    );
    if (confirm != true || !mounted) return;

    final String? password = await showCashPasswordDialog(
      context,
      title: context.t('encrypted_restore_title'),
      message: context.t('encrypted_restore_sub'),
      passwordLabel: context.t('backup_password_label'),
      confirmLabel: context.t('restore_action'),
      cancelLabel: context.t('cancel'),
      confirmPasswordLabel: context.t('backup_password_confirm_label'),
      shortError: context.t('backup_password_short'),
      mismatchError: context.t('backup_password_mismatch'),
    );
    if (password == null || !mounted) return;

    setState(() => _busy = 'restore_encrypted');
    try {
      final bool restored = await provider.restoreFromLocalEncrypted(password);
      if (!mounted || !restored) return;
      CashSnack.success(context, context.t('restore_encrypted_success'));
    } catch (_) {
      if (mounted) {
        CashSnack.error(context, context.t('restore_encrypted_error'));
      }
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _import() async {
    if (_busy != null) return;
    final AppProvider provider = context.read<AppProvider>();
    if (!provider.canImportData || !provider.canBackupLocal) {
      showFeatureLockedDialog(context);
      return;
    }

    final bool? confirm = await showCashConfirmDialog(
      context,
      title: context.t('confirm_import'),
      message: context.t('import_warning'),
      confirmLabel: context.t('confirm'),
      cancelLabel: context.t('cancel'),
      icon: Icons.file_upload_outlined,
    );
    if (confirm != true || !mounted) return;

    setState(() => _busy = 'import');
    try {
      final bool restored = await provider.restoreFromLocal();
      if (!mounted) return;
      if (restored) {
        CashSnack.success(context, context.t('success_restore'));
      }
    } catch (_) {
      if (mounted) CashSnack.error(context, context.t('import_error'));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  /// Confirma el restablecimiento en dos pasos y ofrece una copia previa.
  Future<void> _reset() async {
    if (_busy != null) return;

    final bool? first = await showCashConfirmDialog(
      context,
      title: context.t('reset_warning_title'),
      message: context.t('reset_warning_desc'),
      confirmLabel: context.t('reset_confirm_first'),
      cancelLabel: context.t('cancel'),
      icon: Icons.delete_forever_outlined,
    );
    if (first != true || !mounted) return;

    // Paso intermedio: copia de seguridad opcional (solo con plan de pago).
    final bool canBackup = context.read<AppProvider>().canBackupLocal;
    final String? choice = await showDialog<String>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.radiusXxl),
        icon: const Icon(Icons.backup_outlined, color: AppColors.warning),
        title: Text(context.t('reset_backup_title')),
        content: Text(context.t('reset_backup_desc')),
        actionsOverflowButtonSpacing: AppSpacing.xs,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(context.t('cancel')),
          ),
          if (canBackup)
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'backup'),
              child: Text(context.t('reset_backup_and_reset')),
            ),
          CashButton(
            label: context.t('reset_confirm_final_action'),
            type: CashButtonType.danger,
            fullWidth: false,
            height: 44,
            onPressed: () => Navigator.pop(ctx, 'reset'),
          ),
        ],
      ),
    );
    if (choice == null || !mounted) return;

    // Captura de proveedores antes de cualquier `await` para no usar
    // `context` a través de una brecha asíncrona.
    final AppProvider appProvider = context.read<AppProvider>();
    final BusinessProvider businessProvider = context.read<BusinessProvider>();
    final LoanProvider loanProvider = context.read<LoanProvider>();

    if (choice == 'backup') {
      try {
        await appProvider.backupToLocal();
      } catch (_) {
        if (mounted) {
          CashSnack.error(context, context.t('backup_error'));
          return;
        }
      }
      if (!mounted) return;
    }

    setState(() => _busy = 'reset');
    try {
      await appProvider.resetAllData();
      await businessProvider.clearAllData();
      await loanProvider.clearAllData();
      if (!mounted) return;
      CashSnack.success(context, context.t('reset_success'));
    } catch (_) {
      if (mounted) CashSnack.error(context, context.t('reset_error'));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  /// Cierra la sesión de Google. La app vuelve a la pantalla de acceso.
  Future<void> _signOut() async {
    final bool? confirm = await showCashConfirmDialog(
      context,
      title: context.t('account_sign_out'),
      message: context.t('account_sign_out_desc'),
      confirmLabel: context.t('account_sign_out'),
      cancelLabel: context.t('cancel'),
      icon: Icons.logout_rounded,
    );
    if (confirm != true) return;

    try {
      if (mounted) await context.read<AppProvider>().signOutFromGoogle();
      await SupabaseService.signOut();
    } catch (_) {
      if (mounted) {
        CashSnack.error(context, context.t('operation_failed'));
      }
    }
  }

  /// Conecta la cuenta de Google (misma sesión para la nube y para Drive).
  Future<void> _connect() async {
    final AppProvider provider = context.read<AppProvider>();
    if (!provider.canSyncDrive) {
      showFeatureLockedDialog(context);
      return;
    }
    final bool connected = await connectGoogleAccount(context);
    if (!connected || !mounted) return;
    await provider.syncGoogleProfile();
    await _checkSupport();
  }

  @override
  Widget build(BuildContext context) {
    final bool busy = _busy != null;
    final AppProvider appProvider = context.watch<AppProvider>();
    final bool canChangeIcon = appProvider.isEnterpriseActive;
    final bool hasSession = SupabaseService.currentUser != null;
    final String accountEmail =
        SupabaseService.currentUser?.email ?? context.t('google_login_button');

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(context.t('account_title')),
        centerTitle: true,
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.screenHorizontal,
          vertical: AppSpacing.screenVertical,
        ),
        children: [
          // Cuenta de Google con la que se accede a la nube.
          CashNavGroup(
            children: [
              CashNavRow(
                icon: Icons.account_circle_outlined,
                title: accountEmail,
                subtitle: hasSession
                    ? context.t('account_signed_in')
                    : (appProvider.canSyncDrive
                        ? context.t('profile_drive_not_connected_desc')
                        : '${context.t('profile_drive_not_connected_desc')} • ${context.t('feat_requires_license')}'),
                trailing: (!hasSession && !appProvider.canSyncDrive)
                    ? Icon(
                        Icons.lock_rounded,
                        size: 18,
                        color: Theme.of(context).brightness == Brightness.dark
                            ? AppColors.textTertiaryDark
                            : AppColors.textTertiary,
                      )
                    : null,
                muted: !hasSession && !appProvider.canSyncDrive,
                onTap: hasSession || busy
                    ? null
                    : () {
                        if (!appProvider.canSyncDrive) {
                          showFeatureLockedDialog(context);
                          return;
                        }
                        _connect();
                      },
              ),
              if (hasSession)
                CashNavRow(
                  icon: Icons.logout_rounded,
                  iconColor: AppColors.error,
                  title: context.t('account_sign_out'),
                  subtitle: context.t('account_sign_out_desc'),
                  onTap: busy ? null : _signOut,
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          CashNavGroup(
            children: [
              CashNavRow(
                icon: Icons.badge_outlined,
                title: context.t('account_my_account'),
                subtitle: context.t('account_my_account_desc'),
                onTap: () =>
                    pushProfileScreen(context, const AccountDetailsScreen()),
              ),
              CashNavRow(
                icon: Icons.workspace_premium_outlined,
                title: context.t('account_licenses'),
                subtitle: context.t('account_licenses_desc'),
                onTap: () => pushProfileScreen(context, const LicensesScreen()),
              ),
              CashNavRow(
                icon: Icons.cloud_outlined,
                title: context.t('cloud_title'),
                subtitle: appProvider.canSyncDrive
                    ? context.t('cloud_row_desc')
                    : '${context.t('cloud_row_desc')} • ${context.t('feat_requires_license')}',
                trailing: appProvider.canSyncDrive
                    ? null
                    : Icon(
                        Icons.lock_rounded,
                        size: 18,
                        color: Theme.of(context).brightness == Brightness.dark
                            ? AppColors.textTertiaryDark
                            : AppColors.textTertiary,
                      ),
                muted: !appProvider.canSyncDrive,
                onTap: () {
                  if (!appProvider.canSyncDrive) {
                    showFeatureLockedDialog(context);
                    return;
                  }
                  pushProfileScreen(context, const CloudBackupScreen());
                },
              ),
              CashNavRow(
                icon: Icons.image_rounded,
                title: context.t('app_icon_title'),
                subtitle: context.t('app_icon_desc'),
                muted: !canChangeIcon,
                trailing: canChangeIcon
                    ? null
                    : Icon(
                        Icons.lock_rounded,
                        size: 18,
                        color: Theme.of(context).brightness == Brightness.dark
                            ? AppColors.textTertiaryDark
                            : AppColors.textTertiary,
                      ),
                onTap: () => pushProfileScreen(context, const AppIconScreen()),
              ),
              CashNavRow(
                icon: Icons.redeem_rounded,
                title: context.t('account_redeem'),
                subtitle: context.t('account_redeem_desc'),
                onTap: () =>
                    pushProfileScreen(context, const PromoCodeScreen()),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          CashNavGroup(
            children: [
              CashNavRow(
                icon: Icons.support_agent_rounded,
                title: context.t('support_title'),
                subtitle: appProvider.canSyncDrive
                    ? context.t('support_row_desc')
                    : '${context.t('support_row_desc')} • ${context.t('feat_requires_license')}',
                trailing: appProvider.canSyncDrive
                    ? null
                    : Icon(
                        Icons.lock_rounded,
                        size: 18,
                        color: Theme.of(context).brightness == Brightness.dark
                            ? AppColors.textTertiaryDark
                            : AppColors.textTertiary,
                      ),
                muted: !appProvider.canSyncDrive,
                onTap: () {
                  if (!appProvider.canSyncDrive) {
                    showFeatureLockedDialog(context);
                    return;
                  }
                  pushProfileScreen(context, const SupportChatScreen());
                },
              ),
              if (_isSupport)
                CashNavRow(
                  icon: Icons.forum_outlined,
                  title: context.t('admin_inbox_title'),
                  subtitle: context.t('admin_inbox_row_desc'),
                  onTap: () =>
                      pushProfileScreen(context, const SupportInboxScreen()),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          CashNavGroup(
            children: [
              CashNavRow(
                icon: Icons.ios_share_rounded,
                title: context.t('account_export'),
                subtitle: context.t('account_export_desc'),
                onTap: busy ? null : _pickExportFormat,
                trailing: _busy == 'export' ? const _RowSpinner() : null,
              ),
              CashNavRow(
                icon: Icons.save_alt_rounded,
                title: context.t('backup_local'),
                subtitle: context.t('backup_local_sub'),
                muted: !appProvider.canBackupLocal,
                onTap: busy ? null : _backupLocal,
                trailing: _busy == 'backup' ? const _RowSpinner() : null,
              ),
              CashNavRow(
                icon: Icons.lock_outline,
                iconColor: AppColors.primary,
                title: context.t('encrypted_backup_title'),
                subtitle: context.t('encrypted_backup_sub'),
                muted: !appProvider.canBackupLocal,
                onTap: busy ? null : _backupEncrypted,
                trailing: _busy == 'backup_encrypted'
                    ? const _RowSpinner()
                    : null,
              ),
              CashNavRow(
                icon: Icons.file_download_outlined,
                title: context.t('account_import'),
                subtitle: context.t('account_import_desc'),
                onTap: busy ? null : _import,
                trailing: _busy == 'import' ? const _RowSpinner() : null,
              ),
              CashNavRow(
                icon: Icons.lock_open_outlined,
                iconColor: AppColors.primary,
                title: context.t('encrypted_restore_title'),
                subtitle: context.t('encrypted_restore_sub'),
                muted: !appProvider.canImportData || !appProvider.canBackupLocal,
                onTap: busy ? null : _importEncrypted,
                trailing: _busy == 'restore_encrypted'
                    ? const _RowSpinner()
                    : null,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          CashNavGroup(
            children: [
              CashNavRow(
                icon: Icons.delete_forever_outlined,
                iconColor: AppColors.error,
                title: context.t('account_reset'),
                subtitle: context.t('account_reset_desc'),
                onTap: busy ? null : _reset,
                trailing: _busy == 'reset' ? const _RowSpinner() : null,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Indicador de progreso compacto para una fila ocupada.
class _RowSpinner extends StatelessWidget {
  const _RowSpinner();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 20,
      height: 20,
      child: CircularProgressIndicator(strokeWidth: 2.2),
    );
  }
}
