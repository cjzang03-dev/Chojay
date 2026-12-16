import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class Currency {
  const Currency(this.code, this.name, this.flag);

  final String code;
  final String name;
  final String flag;
}

const supportedCurrencies = [
  Currency('USD', 'US Dollar', '🇺🇸'),
  Currency('EUR', 'Euro', '🇪🇺'),
  Currency('GBP', 'British Pound', '🇬🇧'),
  Currency('AUD', 'Australian Dollar', '🇦🇺'),
  Currency('CAD', 'Canadian Dollar', '🇨🇦'),
  Currency('NZD', 'New Zealand Dollar', '🇳🇿'),
  Currency('SGD', 'Singapore Dollar', '🇸🇬'),
  Currency('HKD', 'Hong Kong Dollar', '🇭🇰'),
  Currency('JPY', 'Japanese Yen', '🇯🇵'),
  Currency('KRW', 'South Korean Won', '🇰🇷'),
  Currency('CNY', 'Chinese Yuan', '🇨🇳'),
  Currency('THB', 'Thai Baht', '🇹🇭'),
  Currency('MYR', 'Malaysian Ringgit', '🇲🇾'),
  Currency('CHF', 'Swiss Franc', '🇨🇭'),
  Currency('SEK', 'Swedish Krona', '🇸🇪'),
  Currency('AED', 'UAE Dirham', '🇦🇪'),
  Currency('INR', 'Indian Rupee', '🇮🇳'),
  Currency('BDT', 'Bangladeshi Taka', '🇧🇩'),
  Currency('NPR', 'Nepalese Rupee', '🇳🇵'),
];

Currency currencyFor(String code) =>
    supportedCurrencies.firstWhere((c) => c.code == code, orElse: () => supportedCurrencies.first);

class ExchangeRate {
  const ExchangeRate({required this.currency, required this.ngultrumPerUnit, required this.updatedAt});

  final String currency;

  /// How many Ngultrum one unit of [currency] buys.
  final double ngultrumPerUnit;
  final DateTime updatedAt;
}

/// Live rates from ExchangeRate-API's free open endpoint (no key; it
/// refreshes about once a day and asks for attribution, shown on the card).
/// The last good rate per currency is cached on the device so the card
/// still works offline. The Ngultrum is pegged 1:1 to the Indian rupee, so
/// INR is used if a response ever lacks BTN.
class ExchangeRateRepository {
  static const _currencyKey = 'exchange_rate_currency';
  static const _maxAge = Duration(hours: 6);

  Future<String> savedCurrency() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_currencyKey) ?? 'USD';
  }

  Future<void> saveCurrency(String code) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_currencyKey, code);
  }

  Future<ExchangeRate> rateFor(String code) async {
    if (code == 'INR') {
      return ExchangeRate(currency: code, ngultrumPerUnit: 1, updatedAt: DateTime.now());
    }
    final prefs = await SharedPreferences.getInstance();
    final cachedRate = prefs.getDouble('exchange_rate_$code');
    final cachedAt = prefs.getInt('exchange_rate_${code}_at');
    final cached = cachedRate != null && cachedAt != null
        ? ExchangeRate(
            currency: code,
            ngultrumPerUnit: cachedRate,
            updatedAt: DateTime.fromMillisecondsSinceEpoch(cachedAt),
          )
        : null;
    // Reuse a rate for a while after fetching it. (The provider's own update
    // time can be up to a day old, so it can't be used to judge freshness.)
    final fetchedAt = prefs.getInt('exchange_rate_${code}_fetched');
    if (cached != null &&
        fetchedAt != null &&
        DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(fetchedAt)) < _maxAge) {
      return cached;
    }

    try {
      final response = await http
          .get(Uri.parse('https://open.er-api.com/v6/latest/$code'))
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) throw Exception('HTTP ${response.statusCode}');
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      if (body['result'] != 'success') throw Exception('rate service error');
      final rates = body['rates'] as Map<String, dynamic>;
      final rate = ((rates['BTN'] ?? rates['INR']) as num).toDouble();
      final updatedUnix = body['time_last_update_unix'] as int?;
      final updatedAt = updatedUnix != null
          ? DateTime.fromMillisecondsSinceEpoch(updatedUnix * 1000)
          : DateTime.now();
      await prefs.setDouble('exchange_rate_$code', rate);
      await prefs.setInt('exchange_rate_${code}_at', updatedAt.millisecondsSinceEpoch);
      await prefs.setInt('exchange_rate_${code}_fetched', DateTime.now().millisecondsSinceEpoch);
      return ExchangeRate(currency: code, ngultrumPerUnit: rate, updatedAt: updatedAt);
    } catch (_) {
      if (cached != null) return cached;
      rethrow;
    }
  }
}

final exchangeRateRepositoryProvider =
    Provider<ExchangeRateRepository>((ref) => ExchangeRateRepository());

final selectedCurrencyProvider =
    AsyncNotifierProvider<SelectedCurrencyNotifier, String>(SelectedCurrencyNotifier.new);

class SelectedCurrencyNotifier extends AsyncNotifier<String> {
  @override
  Future<String> build() => ref.watch(exchangeRateRepositoryProvider).savedCurrency();

  Future<void> select(String code) async {
    state = AsyncData(code);
    await ref.read(exchangeRateRepositoryProvider).saveCurrency(code);
  }
}

final exchangeRateProvider = FutureProvider.autoDispose<ExchangeRate>((ref) async {
  final code = await ref.watch(selectedCurrencyProvider.future);
  return ref.watch(exchangeRateRepositoryProvider).rateFor(code);
});
