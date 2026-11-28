import 'package:cashrapido/models/currency_conversion.dart';
import 'package:cashrapido/providers/app_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('guarda pares, calcula inversas y cruces', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final AppProvider provider = AppProvider();

    await provider.replaceCurrencyConversions(const <CurrencyConversion>[
      CurrencyConversion(fromCode: 'USD', toCode: 'CUP', rate: 320),
      CurrencyConversion(fromCode: 'EUR', toCode: 'CUP', rate: 340),
    ]);

    expect(provider.currencyConversions.length, 2);
    expect(provider.getExchangeRate('USD'), 320);
    expect(provider.getExchangeRate('EUR'), 340);
    expect(provider.getConversionRate('CUP', 'USD'), closeTo(1 / 320, 1e-12));
    expect(provider.getConversionRate('USD', 'EUR'), closeTo(320 / 340, 1e-12));
    expect(provider.convertCurrency(10, 'USD', 'CUP'), 3200);

    final SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('exchange_rate_pairs')?.length, 2);
    expect(prefs.getString('exchange_rates'), isNotNull);
  });

  test('registra solo los cambios de tasas en el historial', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final AppProvider provider = AppProvider();

    await provider.replaceCurrencyConversions(const <CurrencyConversion>[
      CurrencyConversion(fromCode: 'USD', toCode: 'CUP', rate: 320),
    ]);
    expect(provider.exchangeRateHistory.length, 1);
    expect(provider.exchangeRateHistory.first.rate, 320);

    // Guardar la misma tasa otra vez no llena el historial.
    await provider.replaceCurrencyConversions(provider.currencyConversions);
    expect(provider.exchangeRateHistory.length, 1);

    await provider.replaceCurrencyConversions(const <CurrencyConversion>[
      CurrencyConversion(fromCode: 'USD', toCode: 'CUP', rate: 330),
      CurrencyConversion(fromCode: 'EUR', toCode: 'CUP', rate: 340),
    ]);
    expect(provider.exchangeRateHistory.length, 3);
    expect(provider.exchangeRateHistory[0].rate, 330);
    expect(provider.exchangeRateHistory[1].fromCode, 'EUR');
    expect(provider.exchangeRateHistory[2].rate, 320);

    final SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('exchange_rate_history')?.length, 3);

    await provider.clearExchangeRateHistory();
    expect(provider.exchangeRateHistory, isEmpty);
    expect(
      (await SharedPreferences.getInstance()).getStringList(
        'exchange_rate_history',
      ),
      isEmpty,
    );
  });
}
