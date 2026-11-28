import 'package:cashrapido/services/whatsapp_share_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('WhatsAppShareService', () {
    test('compone el mensaje con el encabezado y el cuerpo', () {
      expect(
        WhatsAppShareService.composeMessage(
          'Ingresos: 100\nGastos: 40',
          caption: 'Informe CashRapido',
        ),
        'Informe CashRapido\n\nIngresos: 100\nGastos: 40',
      );
    });

    test('no duplica el encabezado cuando es igual al cuerpo', () {
      const String text = 'Informe CashRapido';
      expect(WhatsAppShareService.composeMessage(text, caption: text), text);
    });

    test('acepta un cuerpo vacío', () {
      expect(
        WhatsAppShareService.composeMessage('  ', caption: 'Informe'),
        'Informe',
      );
      expect(WhatsAppShareService.composeMessage(''), '');
    });
  });
}
