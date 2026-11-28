import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../screens/receipt_image_viewer_screen.dart';
import '../../services/localization_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_radius.dart';

/// Miniatura cuadrada de la foto de un recibo.
///
/// Se usa en las listas de movimientos personales. Al tocarla abre la imagen
/// ampliada sin ejecutar la acción del elemento que la contiene.
class CashReceiptThumbnail extends StatelessWidget {
  final String path;
  final Color? accent;

  const CashReceiptThumbnail({super.key, required this.path, this.accent});

  void _openViewer(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ReceiptImageViewerScreen(filePath: path),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color color = accent ?? AppColors.primary;

    return Tooltip(
      message: context.t('receipt_view'),
      child: InkWell(
        onTap: () => _openViewer(context),
        borderRadius: AppRadius.radiusMd,
        child: ClipRRect(
          borderRadius: AppRadius.radiusMd,
          child: SizedBox(
            width: 48,
            height: 48,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(
                  color: isDark
                      ? AppColors.surfaceDark2
                      : AppColors.surfaceVariantLight,
                ),
                Image.file(
                  File(path),
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) => Center(
                    child: Icon(
                      Icons.receipt_long_outlined,
                      color: color,
                      size: 22,
                    ),
                  ),
                ),
                Positioned(
                  right: 2,
                  bottom: 2,
                  child: Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isDark
                            ? AppColors.surfaceDark
                            : AppColors.surfaceLight,
                        width: 1.5,
                      ),
                    ),
                    child: const Icon(
                      Icons.receipt_long_rounded,
                      color: Colors.white,
                      size: 11,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
