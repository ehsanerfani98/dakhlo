import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/persian_formatters.dart';
import '../../data/models/invoice.dart';
import '../../providers/shop_provider.dart';

class ReturnFormSheet extends StatefulWidget {
  final Invoice invoice;
  const ReturnFormSheet({super.key, required this.invoice});

  @override
  State<ReturnFormSheet> createState() => _ReturnFormSheetState();
}

class _ReturnFormSheetState extends State<ReturnFormSheet> {
  late final Map<int, int> _qty; // invoiceItemId → تعداد مرجوعی
  final _reasonCtrl = TextEditingController();
  Map<int, int> _alreadyReturned = {};

  @override
  void initState() {
    super.initState();
    final shop = context.read<ShopProvider>();
    _alreadyReturned = shop.returnedQtyForInvoice(widget.invoice.id!);
    _qty = {
      for (final item in widget.invoice.items)
        if (item.id != null) item.id!: 0,
    };
  }

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  int _maxFor(InvoiceItem item) {
    final returned = _alreadyReturned[item.id] ?? 0;
    return (item.quantity - returned).clamp(0, item.quantity);
  }

  int get _totalRefund {
    int total = 0;
    for (final item in widget.invoice.items) {
      if (item.id == null) continue;
      total += (_qty[item.id] ?? 0) * item.unitSellPrice;
    }
    return total;
  }

  bool get _hasAny =>
      _qty.values.fold(0, (s, q) => s + q) > 0;

  Future<void> _submit() async {
    if (!_hasAny) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تعداد مرجوعی حداقل یک کالا را مشخص کنید'),
        ),
      );
      return;
    }
    final shop = context.read<ShopProvider>();
    try {
      final ret = await shop.registerSalesReturn(
        invoice: widget.invoice,
        returnedQtyByItemId: Map<int, int>.from(_qty),
        reason: _reasonCtrl.text,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'مرجوعی ثبت شد (${PersianFormatters.formatMoney(ret.refundTotal, currency: shop.settings.currency)}) و کالاها به انبار برگشت خوردند',
            ),
          ),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('خطا در ثبت مرجوعی: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.read<ShopProvider>().settings.currency;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, bottomInset + 16),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'ثبت مرجوعی فاکتور',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            Text(
              'فاکتور ${PersianFormatters.toPersianDigits(widget.invoice.invoiceNumber)} • ${widget.invoice.customerName}',
              style: const TextStyle(
                fontSize: 13,
                color: AppTheme.textSecondary,
              ),
            ),
            const SizedBox(height: 12),

            ...widget.invoice.items.map((item) {
              final maxQty = _maxFor(item);
              final qty = _qty[item.id] ?? 0;
              final fullyReturned = maxQty <= 0;

              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                color: fullyReturned ? AppTheme.background : null,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.displayTitle,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              fullyReturned
                                  ? 'کل این ردیف مرجوع شده است'
                                  : 'فروخته‌شده: ${PersianFormatters.formatNumber(item.quantity)} • قابل برگشت: ${PersianFormatters.formatNumber(maxQty)}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (!fullyReturned) ...[
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.remove_circle_outline),
                          onPressed: qty <= 0
                              ? null
                              : () => setState(() =>
                                  _qty[item.id!] = qty - 1),
                        ),
                        Text(
                          PersianFormatters.formatNumber(qty),
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.add_circle_outline),
                          onPressed: qty >= maxQty
                              ? null
                              : () => setState(() =>
                                  _qty[item.id!] = qty + 1),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            }),

            const SizedBox(height: 8),
            TextField(
              controller: _reasonCtrl,
              decoration: const InputDecoration(
                labelText: 'دلیل مرجوعی (اختیاری)',
                hintText: 'مثلاً: آسیب‌دیده در حمل، پشیمانی مشتری',
              ),
            ),
            const SizedBox(height: 12),

            Card(
              color: AppTheme.warning.withAlpha(28),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'مبلغ بازگشایی:',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      PersianFormatters.formatMoney(_totalRefund, currency: c),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.warning,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'در صورت نسیه بودن فاکتور، بدهی مشتری به همین اندازه کاهش می‌یابد.',
              style: TextStyle(
                fontSize: 11,
                color: AppTheme.textSecondary,
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _submit,
              child: const Text('ثبت مرجوعی و برگشت به انبار'),
            ),
          ],
        ),
      ),
    );
  }
}
