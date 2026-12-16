import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/links.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/dates.dart';
import '../data/exchange_rate_repository.dart';

/// One currency, one rate: "1 US Dollar = Nu. 88.60".
class ExchangeRateCard extends ConsumerWidget {
  const ExchangeRateCard({super.key});

  Future<void> _pickCurrency(BuildContext context, WidgetRef ref, String current) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.9,
        builder: (context, controller) => ListView(
          controller: controller,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text('Your currency', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            ),
            for (final c in supportedCurrencies)
              ListTile(
                leading: const Icon(Icons.payments_outlined, color: AppColors.stoneGrey),
                title: Text(c.name),
                trailing: Text(c.code,
                    style: TextStyle(
                      fontWeight: c.code == current ? FontWeight.w800 : FontWeight.w500,
                      color: c.code == current ? AppColors.himalayanGreen : AppColors.stoneGrey,
                    )),
                selected: c.code == current,
                onTap: () => Navigator.of(context).pop(c.code),
              ),
          ],
        ),
      ),
    );
    if (picked != null) await ref.read(selectedCurrencyProvider.notifier).select(picked);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final code = ref.watch(selectedCurrencyProvider).valueOrNull ?? 'USD';
    final currency = currencyFor(code);
    final rateAsync = ref.watch(exchangeRateProvider);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(child: Text('Exchange rate', style: Theme.of(context).textTheme.titleLarge)),
                ActionChip(
                  avatar: const Icon(Icons.currency_exchange_rounded, size: 18),
                  label: Text(currency.code),
                  tooltip: 'Change currency',
                  onPressed: () => _pickCurrency(context, ref, code),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (!rateAsync.hasError || rateAsync.hasValue)
              Text('1 ${currency.name} =',
                  style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.stoneGrey)),
            rateAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(14),
                child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2)),
              ),
              error: (_, _) => Column(
                children: [
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text('Couldn\'t load today\'s rate. Check your connection.',
                        textAlign: TextAlign.center, style: TextStyle(color: AppColors.stoneGrey)),
                  ),
                  TextButton(
                    onPressed: () => ref.invalidate(exchangeRateProvider),
                    child: const Text('Try again'),
                  ),
                ],
              ),
              data: (rate) => Column(
                children: [
                  Text(
                    'Nu. ${_format(rate.ngultrumPerUnit)}',
                    style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800, color: AppColors.himalayanGreen),
                  ),
                  const Text('Bhutanese Ngultrum', style: TextStyle(fontSize: 12, color: AppColors.stoneGrey)),
                  const SizedBox(height: 8),
                  Text(
                    code == 'INR'
                        ? 'The Ngultrum is pegged 1:1 to the Indian rupee.'
                        : 'Daily rate, updated ${formatDate(rate.updatedAt)}. The Ngultrum equals the '
                            'Indian rupee. Banks and money changers may differ slightly.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 11.5, color: AppColors.stoneGrey, height: 1.4),
                  ),
                  if (code != 'INR')
                    TextButton(
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(0, 32),
                        textStyle: const TextStyle(fontSize: 11.5),
                      ),
                      onPressed: () => openExternal(context, 'https://www.exchangerate-api.com'),
                      child: const Text('Rates by Exchange Rate API'),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _format(double value) {
    if (value >= 100) return value.toStringAsFixed(1);
    if (value >= 1) return value.toStringAsFixed(2);
    return value.toStringAsFixed(4);
  }
}
