import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/jalali_utils.dart';
import '../../core/utils/persian_formatters.dart';
import '../../data/models/purchase.dart';
import '../../providers/shop_provider.dart';
import 'create_purchase_screen.dart';

class PurchasesScreen extends StatelessWidget {
  const PurchasesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final shop = context.watch<ShopProvider>();
    final c = shop.settings.currency;
    final list = shop.purchases;

    return Scaffold(
      appBar: AppBar(
        title: const Text('خریدهای انبار'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const CreatePurchaseScreen()),
          );
        },
        icon: const Icon(Icons.shopping_bag_outlined),
        label: const Text('خرید جدید'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                Card(
                  color: AppTheme.primaryLight.withAlpha(110),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    child: Text(
                      'خرید این ماه: ${PersianFormatters.formatMoney(shop.monthPurchases, currency: c)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppTheme.primary,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
                const Spacer(),
                Text(
                  '${PersianFormatters.formatNumber(list.length)} رسید',
                  style: const TextStyle(
                    color: AppTheme.textSecondary,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: list.isEmpty
                ? const Center(
                    child: Text(
                      'هنوز خریدی ثبت نشده است.\nبا دکمه «خرید جدید» موجودی انبار را شارژ کنید.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppTheme.textSecondary),
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: shop.refreshAll,
                    child: ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 90),
                      itemCount: list.length,
                      itemBuilder: (_, i) {
                        final purchase = list[i];
                        return _PurchaseCard(purchase: purchase);
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _PurchaseCard extends StatelessWidget {
  final Purchase purchase;
  const _PurchaseCard({required this.purchase});

  @override
  Widget build(BuildContext context) {
    final shop = context.read<ShopProvider>();
    final c = shop.settings.currency;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ExpansionTile(
        title: Text(
          [
            if (purchase.supplierName.isNotEmpty) purchase.supplierName,
            if (purchase.supplierName.isEmpty) 'خرید انبار',
          ].join(),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          '${JalaliUtils.formatDate(purchase.purchaseDate)} • '
          '${PersianFormatters.formatNumber(purchase.itemsCount)} عدد • '
          '${PersianFormatters.formatMoney(purchase.total, currency: c)}',
          style: const TextStyle(fontSize: 12),
        ),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Divider(),
                ...purchase.items.map(
                  (item) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${item.displayTitle} × ${PersianFormatters.formatNumber(item.quantity)}',
                          ),
                        ),
                        Text(
                          'بهای واحد: ${PersianFormatters.formatMoney(item.unitCost, currency: c)}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (purchase.note.isNotEmpty)
                  Text(
                    'یادداشت: ${purchase.note}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: IconButton(
                    tooltip: 'حذف رسید و کسر از انبار',
                    icon: const Icon(
                      Icons.delete_outline,
                      color: AppTheme.danger,
                    ),
                    onPressed: () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('حذف رسید خرید؟'),
                          content: const Text(
                            'موجودی کالاهای این رسید از انبار کسر می‌شود.',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx, false),
                              child: const Text('انصراف'),
                            ),
                            FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: AppTheme.danger,
                              ),
                              onPressed: () => Navigator.pop(ctx, true),
                              child: const Text('حذف'),
                            ),
                          ],
                        ),
                      );
                      if (ok == true) {
                        await shop.deletePurchase(purchase);
                      }
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
