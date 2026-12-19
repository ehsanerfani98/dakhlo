import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/jalali_utils.dart';
import '../../core/utils/persian_formatters.dart';
import '../../data/models/invoice.dart';
import '../../providers/shop_provider.dart';
import '../widgets/return_form_sheet.dart';
import 'create_sale_screen.dart';
import 'returns_screen.dart';

class SalesScreen extends StatefulWidget {
  const SalesScreen({super.key});

  @override
  State<SalesScreen> createState() => _SalesScreenState();
}

class _SalesScreenState extends State<SalesScreen> {
  String _filter = 'all'; // all | credit | online

  @override
  Widget build(BuildContext context) {
    final shop = context.watch<ShopProvider>();
    final c = shop.settings.currency;

    final list = shop.invoices.where((inv) {
      if (_filter == 'credit') return inv.remainingDebt > 0;
      if (_filter == 'online') return inv.shippingStatus != ShippingStatus.none;
      return true;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('فاکتورهای فروش'),
        actions: [
          IconButton(
            tooltip: 'لیست مرجوعی‌ها',
            icon: const Icon(Icons.undo),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ReturnsScreen()),
              );
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const CreateSaleScreen()),
          );
        },
        icon: const Icon(Icons.add_shopping_cart),
        label: const Text('فروش جدید'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('همه'),
                  selected: _filter == 'all',
                  onSelected: (_) => setState(() => _filter = 'all'),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('نسیه'),
                  selected: _filter == 'credit',
                  onSelected: (_) => setState(() => _filter = 'credit'),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('ارسالی / آنلاین‌شاپ'),
                  selected: _filter == 'online',
                  onSelected: (_) => setState(() => _filter = 'online'),
                ),
              ],
            ),
          ),
          Expanded(
            child: list.isEmpty
                ? const Center(
                    child: Text(
                      'هنوز فاکتوری ثبت نشده است.',
                      style: TextStyle(color: AppTheme.textSecondary),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 90),
                    itemCount: list.length,
                    itemBuilder: (_, i) {
                      final inv = list[i];
                      final returnedTotal =
                          shop.returnedTotalForInvoice(inv.id!);
                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ExpansionTile(
                          title: Text(
                            '${inv.customerName} • ${PersianFormatters.formatMoney(inv.total, currency: c)}',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            '${JalaliUtils.formatDateTime(inv.createdDate)} • ${inv.paymentMethod.label}'
                            '${inv.shippingStatus != ShippingStatus.none ? ' • ${inv.shippingStatus.label}' : ''}'
                            '${returnedTotal > 0 ? ' • مرجوعی: ${PersianFormatters.formatMoney(returnedTotal, currency: c)}' : ''}',
                            style: const TextStyle(fontSize: 12),
                          ),
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const Divider(),
                                  ...inv.items.map(
                                    (item) => Padding(
                                      padding: const EdgeInsets.symmetric(vertical: 2),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          Expanded(
                                            child: Text(
                                              '${item.displayTitle} × ${PersianFormatters.formatNumber(item.quantity)}',
                                            ),
                                          ),
                                          Text(
                                            PersianFormatters.formatMoney(
                                              item.lineTotal,
                                              currency: c,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'سود این فاکتور: ${PersianFormatters.formatMoney(inv.totalProfit, currency: c)}',
                                    style: const TextStyle(
                                      color: AppTheme.success,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  if (inv.trackingCode.isNotEmpty)
                                    Text('کد رهگیری: ${inv.trackingCode}'),
                                  const SizedBox(height: 10),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: OutlinedButton.icon(
                                          icon: const Icon(Icons.share, size: 18),
                                          label: const Text('ارسال فاکتور'),
                                          onPressed: () {
                                            final txt =
                                                shop.buildShareableInvoiceText(inv);
                                            SharePlus.instance
                                                .share(ShareParams(text: txt));
                                          },
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: OutlinedButton.icon(
                                          icon: const Icon(
                                            Icons.undo,
                                            size: 18,
                                            color: AppTheme.warning,
                                          ),
                                          label: const Text('ثبت مرجوعی'),
                                          onPressed: () {
                                            showModalBottomSheet(
                                              context: context,
                                              isScrollControlled: true,
                                              builder: (_) =>
                                                  ReturnFormSheet(invoice: inv),
                                            );
                                          },
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      IconButton(
                                        tooltip: 'حذف و برگشت به انبار',
                                        icon: const Icon(
                                          Icons.delete_outline,
                                          color: AppTheme.danger,
                                        ),
                                        onPressed: () async {
                                          await shop.deleteInvoice(inv);
                                        },
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
