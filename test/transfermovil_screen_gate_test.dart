import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:cashrapido/providers/app_provider.dart';
import 'package:cashrapido/screens/transfermovil_screen.dart';
import 'package:cashrapido/services/localization_service.dart';

class _UnlicensedProvider extends AppProvider {
  @override
  bool get canUseTransferMovil => false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'la pantalla de Transfermóvil bloquea el acceso sin licencia activa',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AppProvider>.value(
          value: _UnlicensedProvider(),
          child: MaterialApp(
            locale: const Locale('es'),
            localizationsDelegates: <LocalizationsDelegate<dynamic>>[
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: const <Locale>[
              Locale('es'),
              Locale('en'),
              Locale('fr'),
            ],
            home: const TransferMovilScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.byKey(const Key('transfermovil-locked')), findsOneWidget);
      expect(find.text('No se encontraron transferencias'), findsNothing);
    },
  );
}
