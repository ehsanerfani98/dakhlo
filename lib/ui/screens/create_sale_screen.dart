import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/persian_formatters.dart';
import '../../data/models/customer.dart';
import '../../data/models/invoice.dart';
import '../../data/models/product.dart';
import '../../providers/shop_provider.dart';
import '../widgets/customer_form_sheet.dart';
import 'barcode_scanner_screen.dart';

class CreateSaleScreen extends StatefulWidget {
  const CreateSaleScreen({super.key});

  @override
  State<CreateSaleScreen> createState() => _CreateSaleScreenState();
}

class _CreateSaleScreenState extends State<CreateSaleScreen> {
  final List<InvoiceItem> _cart = [];
  Customer? _selectedCustomer;
  PaymentMethod _paymentMethod = PaymentMethod.pos;
  ShippingStatus _shippingStatus = ShippingStatus.none;
  final _discountCtrl = TextEditingController();
  final _shippingCtrl = TextEditingController();
  final _trackingCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();

  @override
  void dispose() {
    _discountCtrl.dispose();
    _shippingCtrl.dispose();
    _trackingCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  int get _subtotal => _cart.fold(0, (s, i) => s + i.lineTotal);
  int get _discount => PersianFormatters.parseInt(_discountCtrl.text);
  int get _shippingCost => PersianFormatters.parseInt(_shippingCtrl.text);
  int get _total => (_subtotal - _discount + _shippingCost).clamp(0, 1 << 60);

  void _addProductToCart(Product p) {
    if (p.id == null) return;
    final idx = _cart.indexWhere((i) => i.productId == p.id);
    setState(() {
      if (idx >= 0) {
        _cart[idx] = _cart[idx].copyWith(quantity: _cart[idx].quantity + 1);
      } else {
        _cart.add(
          InvoiceItem(
            productId: p.id!,
            productName: p.name,
            variant: p.variant,
            quantity: 1,
            unitBuyPrice: p.buyPrice,
            unitSellPrice: p.sellPrice,
          ),
        );
      }
    });
  }

  Future<void> _scanAndAdd() async {
    final code = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const BarcodeScannerScreen()),
    );
    if (code == null || !mounted) return;
    final found = context.read<ShopProvider>().findProductBySku(code);
    if (found != null) {
      _addProductToCart(found);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('«${found.displayTitle}» به فاکتور اضافه شد')),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('کالایی با بارکد $code در انبار پیدا نشد')),
      );
    }
  }

  Future<void> _pickProductSheet() async {
    final products = context.read<ShopProvider>().products;
    final c = context.read<ShopProvider>().settings.currency;
    String search = '';

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final list = products.where((p) {
            if (search.isEmpty) return true;
            final q = search.toLowerCase();
            return p.name.toLowerCase().contains(q) ||
                p.sku.toLowerCase().contains(q) ||
                p.variant.toLowerCase().contains(q);
          }).toList();

          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.75,
            builder: (_, scrollCtrl) => Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  TextField(
                    decoration: const InputDecoration(
                      hintText: 'جستجوی کالا برای افزودن به فاکتور...',
                      prefixIcon: Icon(Icons.search),
                    ),
                    onChanged: (v) => setModalState(() => search = v),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: list.isEmpty
                        ? const Center(child: Text('کالایی یافت نشد'))
                        : ListView.builder(
                            controller: scrollCtrl,
                            itemCount: list.length,
                            itemBuilder: (_, i) {
                              final p = list[i];
                              return ListTile(
                                title: Text(p.displayTitle),
                                subtitle: Text(
                                  'موجودی: ${PersianFormatters.formatNumber(p.stock)} • ${PersianFormatters.formatMoney(p.sellPrice, currency: c)}',
                                ),
                                trailing: FilledButton.tonal(
                                  onPressed: () {
                                    _addProductToCart(p);
                                    Navigator.pop(ctx);
                                  },
                                  child: const Text('افزودن'),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _pickCustomer() async {
    final shop = context.read<ShopProvider>();
    await showModalBottomSheet(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'انتخاب مشتری',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                TextButton.icon(
                  icon: const Icon(Icons.person_add_alt_1),
                  label: const Text('مشتری جدید'),
                  onPressed: () async {
                    Navigator.pop(ctx);
                    await showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      builder: (_) => const CustomerFormSheet(),
                    );
                  },
                ),
              ],
            ),
            ListTile(
              leading: const Icon(Icons.person_outline),
              title: const Text('مشتری حضوری (عمومی)'),
              onTap: () {
                setState(() => _selectedCustomer = null);
                Navigator.pop(ctx);
              },
            ),
            const Divider(),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: shop.customers.length,
                itemBuilder: (_, i) {
                  final cust = shop.customers[i];
                  return ListTile(
                    leading: const Icon(Icons.person),
                    title: Text(cust.name),
                    subtitle: cust.phone.isNotEmpty ? Text(cust.phone) : null,
                    onTap: () {
                      setState(() => _selectedCustomer = cust);
                      Navigator.pop(ctx);
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submitSale({bool shareAfter = false}) async {
    if (_cart.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('حداقل یک کالا به فاکتور اضافه کنید')),
      );
      return;
    }
    if (_paymentMethod == PaymentMethod.credit && _selectedCustomer == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('برای فروش نسیه، انتخاب نام مشتری الزامی است'),
        ),
      );
      return;
    }

    final shop = context.read<ShopProvider>();
    final invoice = await shop.createInvoice(
      items: List.of(_cart),
      customer: _selectedCustomer,
      discount: _discount,
      shippingCost: _shippingCost,
      paymentMethod: _paymentMethod,
      shippingStatus: _shippingStatus,
      trackingCode: _trackingCtrl.text.trim(),
      note: _noteCtrl.text.trim(),
    );

    if (shareAfter) {
      final text = shop.buildShareableInvoiceText(invoice);
      await SharePlus.instance.share(ShareParams(text: text));
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('فاکتور با موفقیت ثبت و از انبار کسر شد')),
      );
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ShopProvider>().settings.currency;

    return Scaffold(
      appBar: AppBar(
        title: const Text('ثبت فروش سریع'),
        actions: [
          IconButton(
            tooltip: 'اسکن بارکد',
            icon: const Icon(Icons.qr_code_scanner),
            onPressed: _scanAndAdd,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // افزودن کالا
          Row(
            children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  icon: const Icon(Icons.add_box_outlined),
                  label: const Text('انتخاب کالا از انبار'),
                  onPressed: _pickProductSheet,
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                tooltip: 'اسکن بارکد',
                icon: const Icon(Icons.qr_code_scanner),
                onPressed: _scanAndAdd,
              ),
            ],
          ),
          const SizedBox(height: 12),

          // اقلام سبد فروش
          if (_cart.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Text(
                  'هنوز کالایی انتخاب نشده است.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppTheme.textSecondary),
                ),
              ),
            )
          else
            ..._cart.asMap().entries.map((entry) {
              final idx = entry.key;
              final item = entry.value;
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  title: Text(
                    item.displayTitle,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    PersianFormatters.formatMoney(item.lineTotal, currency: c),
                    style: const TextStyle(color: AppTheme.primary),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.remove_circle_outline),
                        onPressed: () {
                          setState(() {
                            if (item.quantity <= 1) {
                              _cart.removeAt(idx);
                            } else {
                              _cart[idx] =
                                  item.copyWith(quantity: item.quantity - 1);
                            }
                          });
                        },
                      ),
                      Text(
                        PersianFormatters.formatNumber(item.quantity),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      IconButton(
                        icon: const Icon(Icons.add_circle_outline),
                        onPressed: () {
                          setState(() {
                            _cart[idx] =
                                item.copyWith(quantity: item.quantity + 1);
                          });
                        },
                      ),
                    ],
                  ),
                ),
              );
            }),

          const SizedBox(height: 12),

          // انتخاب مشتری
          Card(
            child: ListTile(
              leading: const Icon(Icons.person_outline),
              title: const Text('مشتری'),
              subtitle: Text(_selectedCustomer?.name ?? 'مشتری حضوری (عمومی)'),
              trailing: const Icon(Icons.chevron_left),
              onTap: _pickCustomer,
            ),
          ),
          const SizedBox(height: 12),

          // روش پرداخت
          const Text('روش پرداخت', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: PaymentMethod.values.map((m) {
              return ChoiceChip(
                label: Text(m.label),
                selected: _paymentMethod == m,
                onSelected: (_) => setState(() => _paymentMethod = m),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),

          // تخفیف و هزینه ارسال (مناسب آنلاین‌شاپ)
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _discountCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [ThousandsSeparatorInputFormatter()],
                  decoration: InputDecoration(labelText: 'تخفیف ($c)'),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _shippingCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [ThousandsSeparatorInputFormatter()],
                  decoration: InputDecoration(labelText: 'هزینه ارسال ($c)'),
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // وضعیت ارسال (آنلاین‌شاپ)
          const Text(
            'نوع تحویل / ارسال (آنلاین‌شاپ)',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: ShippingStatus.values.map((s) {
              return ChoiceChip(
                label: Text(s.label),
                selected: _shippingStatus == s,
                onSelected: (_) => setState(() => _shippingStatus = s),
              );
            }).toList(),
          ),
          if (_shippingStatus != ShippingStatus.none) ...[
            const SizedBox(height: 10),
            TextField(
              controller: _trackingCtrl,
              decoration: const InputDecoration(
                labelText: 'کد رهگیری پست / تیپاکس (اختیاری)',
              ),
            ),
          ],
          const SizedBox(height: 10),
          TextField(
            controller: _noteCtrl,
            decoration: const InputDecoration(labelText: 'توضیحات فاکتور (اختیاری)'),
          ),
          const SizedBox(height: 18),

          // جمع کل و دکمه‌های ثبت
          Card(
            color: AppTheme.primaryLight.withAlpha(110),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'مبلغ قابل پرداخت:',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                  Text(
                    PersianFormatters.formatMoney(_total, currency: c),
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.primary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: () => _submitSale(shareAfter: false),
                  child: const Text('ثبت فاکتور'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.share),
                  label: const Text('ثبت و ارسال'),
                  onPressed: () => _submitSale(shareAfter: true),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
