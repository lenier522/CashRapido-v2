import 'package:flutter_test/flutter_test.dart';

import 'package:cashrapido/services/receipt_storage_service.dart';

void main() {
  group('ReceiptStorageService.isValidFileName', () {
    test('acepta los nombres generados por la app', () {
      expect(
        ReceiptStorageService.isValidFileName('receipt_123e4567-e89b-12d3.jpg'),
        isTrue,
      );
      expect(ReceiptStorageService.isValidFileName('foto.PNG'), isTrue);
    });

    test('rechaza rutas y nombres peligrosos', () {
      expect(ReceiptStorageService.isValidFileName(null), isFalse);
      expect(ReceiptStorageService.isValidFileName(''), isFalse);
      expect(ReceiptStorageService.isValidFileName('../secreto.jpg'), isFalse);
      expect(
        ReceiptStorageService.isValidFileName('carpeta/foto.jpg'),
        isFalse,
      );
      expect(
        ReceiptStorageService.isValidFileName(r'carpeta\foto.jpg'),
        isFalse,
      );
      expect(ReceiptStorageService.isValidFileName('..'), isFalse);
    });
  });
}
