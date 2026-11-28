import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../screens/receipt_image_viewer_screen.dart';
import '../../services/localization_service.dart';
import '../../services/receipt_storage_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_spacing.dart';
import 'cash_bottom_sheet.dart';
import 'cash_button.dart';
import 'cash_card.dart';

/// Selección actual de la foto de un recibo.
///
/// [pickedLocalPath] apunta a la imagen temporal devuelta por el selector;
/// sólo se copia a la carpeta definitiva cuando el formulario se guarda.
class ReceiptSelection {
  final String? existingFileName;
  final String? pickedLocalPath;
  final bool removed;

  const ReceiptSelection({
    this.existingFileName,
    this.pickedLocalPath,
    this.removed = false,
  });

  bool get hasExistingReceipt =>
      existingFileName != null && existingFileName!.trim().isNotEmpty;

  /// Ruta visible ahora mismo: la imagen nueva tiene prioridad y, si el
  /// usuario quitó el recibo, no se muestra la anterior.
  String? get previewPath {
    if (pickedLocalPath != null) return pickedLocalPath;
    if (removed) return null;
    return ReceiptStorageService.resolve(existingFileName);
  }
}

/// Selector reutilizable de la foto del recibo (cámara o galería).
///
/// Lo usan los gastos del negocio y los movimientos personales. La imagen se
/// guarda en local al confirmar el formulario; este widget sólo gestiona la
/// elección, la vista previa y la vista ampliada.
class CashReceiptPicker extends StatefulWidget {
  /// Recibo ya guardado en el registro que se edita, si existe.
  final String? initialFileName;

  /// Color de acento del módulo que lo usa (gasto, ingreso o negocio).
  final Color? accentColor;

  /// Notifica cada cambio de selección para que el formulario lo persista.
  final ValueChanged<ReceiptSelection>? onChanged;

  /// Informa si hay un selector abierto para bloquear el botón de guardar.
  final ValueChanged<bool>? onBusyChanged;

  const CashReceiptPicker({
    super.key,
    this.initialFileName,
    this.accentColor,
    this.onChanged,
    this.onBusyChanged,
  });

  @override
  State<CashReceiptPicker> createState() => _CashReceiptPickerState();
}

class _CashReceiptPickerState extends State<CashReceiptPicker> {
  late String? _existingFileName;
  String? _pickedLocalPath;
  bool _removed = false;
  ImageSource? _pickingSource;

  bool get _isPicking => _pickingSource != null;

  Color get _accent => widget.accentColor ?? AppColors.primary;

  @override
  void initState() {
    super.initState();
    _existingFileName = widget.initialFileName;
  }

  @override
  void didUpdateWidget(covariant CashReceiptPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialFileName != widget.initialFileName) {
      _existingFileName = widget.initialFileName;
      _pickedLocalPath = null;
      _removed = false;
    }
  }

  String? get _currentPath {
    if (_pickedLocalPath != null) return _pickedLocalPath;
    if (_removed) return null;
    return ReceiptStorageService.resolve(_existingFileName);
  }

  void _notify() {
    widget.onChanged?.call(
      ReceiptSelection(
        existingFileName: _existingFileName,
        pickedLocalPath: _pickedLocalPath,
        removed: _removed,
      ),
    );
  }

  void _setPicking(ImageSource? source) {
    setState(() => _pickingSource = source);
    widget.onBusyChanged?.call(source != null);
  }

  Future<void> _showSourceSheet() async {
    final ImageSource? source = await CashBottomSheet.show<ImageSource>(
      context,
      builder: (sheetContext) => CashBottomSheet(
        title: sheetContext.t('receipt_source_title'),
        subtitle: sheetContext.t('receipt_source_hint'),
        child: Column(
          children: [
            _ReceiptSourceTile(
              icon: Icons.photo_camera_outlined,
              title: sheetContext.t('receipt_take_photo'),
              subtitle: sheetContext.t('receipt_take_photo_hint'),
              accent: _accent,
              onTap: () => Navigator.pop(sheetContext, ImageSource.camera),
            ),
            const SizedBox(height: AppSpacing.sm),
            _ReceiptSourceTile(
              icon: Icons.photo_library_outlined,
              title: sheetContext.t('receipt_choose_gallery'),
              subtitle: sheetContext.t('receipt_choose_gallery_hint'),
              accent: _accent,
              onTap: () => Navigator.pop(sheetContext, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source != null && mounted) {
      await _pickReceipt(source);
    }
  }

  Future<void> _pickReceipt(ImageSource source) async {
    if (_isPicking) return;

    // Android exige conceder el permiso declarado de cámara antes de abrir el
    // selector. La galería usa el selector del sistema y no lo necesita.
    if (source == ImageSource.camera) {
      PermissionStatus status = PermissionStatus.granted;
      try {
        status = await Permission.camera.request();
      } catch (_) {
        // En escritorio no hay permiso gestionado; el selector decide.
      }
      if (!mounted) return;
      if (!status.isGranted) {
        _showError(
          status.isPermanentlyDenied
              ? context.t('receipt_camera_blocked')
              : context.t('receipt_camera_denied'),
          offerSettings: status.isPermanentlyDenied,
        );
        return;
      }
    }

    _setPicking(source);
    try {
      final XFile? picked = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 82,
        preferredCameraDevice: CameraDevice.rear,
        requestFullMetadata: false,
      );
      if (picked == null || !mounted) return;
      setState(() {
        _pickedLocalPath = picked.path;
        _removed = false;
      });
      _notify();
    } catch (_) {
      if (!mounted) return;
      _showError(
        source == ImageSource.camera
            ? context.t('receipt_camera_error')
            : context.t('receipt_gallery_error'),
      );
    } finally {
      if (mounted) _setPicking(null);
    }
  }

  void _removeReceipt() {
    setState(() {
      _pickedLocalPath = null;
      _removed = true;
    });
    _notify();
  }

  void _openViewer(String path) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ReceiptImageViewerScreen(filePath: path),
      ),
    );
  }

  void _showError(String message, {bool offerSettings = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppColors.error,
        behavior: SnackBarBehavior.floating,
        action: offerSettings
            ? SnackBarAction(
                label: context.t('receipt_settings'),
                textColor: Colors.white,
                onPressed: () {
                  openAppSettings();
                },
              )
            : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final String? path = _currentPath;
    final bool hasFile = path != null && File(path).existsSync();
    final bool hadReceipt =
        !_removed &&
        _existingFileName != null &&
        _existingFileName!.trim().isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.photo_camera_outlined, size: 20, color: _accent),
            const SizedBox(width: AppSpacing.sm),
            Text(
              context.t('receipt_section_title'),
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        if (hasFile)
          _buildPreview(context, path)
        else
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: BoxDecoration(
              color: isDark
                  ? AppColors.surfaceDark2
                  : AppColors.surfaceVariantLight,
              borderRadius: AppRadius.radiusXl,
              border: Border.all(
                color: isDark ? AppColors.borderDark : AppColors.borderLight,
              ),
            ),
            child: Column(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: _accent.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    hadReceipt
                        ? Icons.image_not_supported_outlined
                        : Icons.receipt_long_outlined,
                    color: _accent,
                    size: 26,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  hadReceipt
                      ? context.t('receipt_missing_title')
                      : context.t('receipt_add_title'),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  hadReceipt
                      ? context.t('receipt_missing_hint')
                      : context.t('receipt_add_hint'),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: isDark
                        ? AppColors.textSecondaryDark
                        : AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                Row(
                  children: [
                    Expanded(
                      child: CashButton(
                        label: context.t('receipt_camera'),
                        icon: const Icon(Icons.photo_camera_outlined, size: 18),
                        type: CashButtonType.secondary,
                        height: 46,
                        loading: _pickingSource == ImageSource.camera,
                        onPressed: _isPicking
                            ? null
                            : () => _pickReceipt(ImageSource.camera),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: CashButton(
                        label: context.t('receipt_gallery'),
                        icon: const Icon(
                          Icons.photo_library_outlined,
                          size: 18,
                        ),
                        type: CashButtonType.secondary,
                        height: 46,
                        loading: _pickingSource == ImageSource.gallery,
                        onPressed: _isPicking
                            ? null
                            : () => _pickReceipt(ImageSource.gallery),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildPreview(BuildContext context, String path) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;

    return CashCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          GestureDetector(
            onTap: () => _openViewer(path),
            child: Stack(
              children: [
                AspectRatio(
                  aspectRatio: 4 / 3,
                  child: Container(
                    color: isDark
                        ? AppColors.surfaceDark2
                        : AppColors.surfaceVariantLight,
                    child: Image.file(
                      File(path),
                      width: double.infinity,
                      fit: BoxFit.contain,
                      errorBuilder: (context, error, stackTrace) =>
                          Center(child: Text(context.t('receipt_image_error'))),
                    ),
                  ),
                ),
                Positioned(
                  right: AppSpacing.sm,
                  bottom: AppSpacing.sm,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.xs,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.60),
                      borderRadius: AppRadius.radiusFull,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.zoom_in_rounded,
                          color: Colors.white,
                          size: 16,
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Text(
                          context.t('receipt_enlarge'),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.xs,
              AppSpacing.xs,
              AppSpacing.xs,
            ),
            child: Row(
              children: [
                Icon(Icons.check_circle_rounded, color: _accent, size: 18),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    context.t('receipt_attached'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: isDark
                          ? AppColors.textSecondaryDark
                          : AppColors.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: _isPicking ? null : _showSourceSheet,
                  child: Text(context.t('receipt_change')),
                ),
                IconButton(
                  tooltip: context.t('receipt_remove'),
                  onPressed: _isPicking ? null : _removeReceipt,
                  icon: const Icon(Icons.delete_outline_rounded, size: 20),
                  color: AppColors.error,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ReceiptSourceTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color accent;
  final VoidCallback onTap;

  const _ReceiptSourceTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color secondary = isDark
        ? AppColors.textSecondaryDark
        : AppColors.textSecondary;

    return CashCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: AppRadius.radiusMd,
            ),
            child: Icon(icon, color: accent, size: 21),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: secondary),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: secondary, size: 20),
        ],
      ),
    );
  }
}
