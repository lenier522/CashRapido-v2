import 'package:cashrapido/services/localization_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Claves de correo y presupuesto', () {
    const List<String> languages = <String>['es', 'en', 'fr'];

    const List<String> emailKeys = <String>[
      'export_email',
      'export_email_sub',
      'email_report_subject',
      'email_report_body',
      'email_opened',
      'email_not_available',
      'email_fallback_shared',
    ];

    const List<String> budgetKeys = <String>[
      'notif_budget_section',
      'notif_budget',
      'notif_budget_desc',
      'notif_budget_warning_title',
      'notif_budget_warning_body',
      'notif_budget_exceeded_title',
      'notif_budget_exceeded_body',
      'notif_budget_view',
    ];

    for (final String lang in languages) {
      test('traduce todas las claves de correo en "$lang"', () {
        for (final String key in emailKeys) {
          final String value = AppLocalizations.getString(lang, key);
          expect(value, isNotEmpty, reason: '$lang/$key no debe estar vacío');
          expect(
            value,
            isNot(key),
            reason: 'Falta la traducción de "$key" en "$lang"',
          );
        }
      });

      test('traduce todas las claves de alertas de presupuesto en "$lang"', () {
        for (final String key in budgetKeys) {
          final String value = AppLocalizations.getString(lang, key);
          expect(value, isNotEmpty, reason: '$lang/$key no debe estar vacío');
          expect(
            value,
            isNot(key),
            reason: 'Falta la traducción de "$key" en "$lang"',
          );
        }
      });

      test('los cuerpos de alerta conservan sus marcadores en "$lang"', () {
        for (final String key in <String>[
          'notif_budget_warning_body',
          'notif_budget_exceeded_body',
        ]) {
          final String value = AppLocalizations.getString(lang, key);
          expect(value, contains('{category}'), reason: '$lang/$key');
          expect(value, contains('{spent}'), reason: '$lang/$key');
          expect(value, contains('{budget}'), reason: '$lang/$key');
        }
      });
    }
  });
}
