import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../services/localization_service.dart';
import '../theme/app_spacing.dart';

/// Vista ampliada de la foto del recibo de un movimiento o gasto.
///
/// Permite acercar y desplazar la imagen para leer los detalles del recibo.
class ReceiptImageViewerScreen extends StatelessWidget {
  final String filePath;
  final String? title;

  const ReceiptImageViewerScreen({
    super.key,
    required this.filePath,
    this.title,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(title ?? context.t('receipt_viewer_title')),
      ),
      body: SafeArea(
        child: Center(
          child: InteractiveViewer(
            minScale: 0.8,
            maxScale: 5,
            child: Image.file(
              File(filePath),
              fit: BoxFit.contain,
              errorBuilder: (context, error, stackTrace) => Padding(
                padding: const EdgeInsets.all(AppSpacing.xxl),
                child: Text(
                  context.t('receipt_viewer_error'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
