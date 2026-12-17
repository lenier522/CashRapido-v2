import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:cashrapido/licences/license_type.dart';
import 'package:cashrapido/providers/app_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('la preferencia activa sobrevive al vencimiento pero no autoriza Transfermóvil', () async {
    final AppProvider provider = AppProvider();
    provider.setLicenseType(LicenseType.monthlyPersonal);
    await provider.setTransferMovilEnabled(true);

    // Simula el vencimiento: el proveedor baja la licencia a gratuita, pero
    // el interruptor guardado sigue en true (estado obsoleto).
    provider.setLicenseType(LicenseType.free);

    expect(provider.transferMovilEnabled, isTrue);
    expect(provider.canUseTransferMovil, isFalse);
    expect(provider.canAccessTransferMovil, isFalse);
  });

  test(
    'con licencia vigente el acceso depende también del interruptor',
    () async {
      final AppProvider provider = AppProvider();
      provider.setLicenseType(LicenseType.monthlyPersonal);

      expect(provider.canUseTransferMovil, isTrue);
      expect(provider.canAccessTransferMovil, isFalse);

      await provider.setTransferMovilEnabled(true);
      expect(provider.canAccessTransferMovil, isTrue);
    },
  );
}
