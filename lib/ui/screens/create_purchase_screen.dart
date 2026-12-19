import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:shamsi_date/shamsi_date.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/jalali_utils.dart';
import '../../core/utils/persian_formatters.dart';
import '../../data/models/product.dart';
import '../../data/models/purchase.dart';
import '../../providers/shop_provider.dart';
import '../widgets/jalali_date_picker.dart';
import '../widgets/product_form_sheet.dart';
import 'barcode_scanner_screen.dart';

class _Line {
  PurchaseItem item;
  final TextEditingController costCtrl;
  _Line(this.item, int cost)
      : costCtrl = TextEditingController(
          text: cost > 0 ? PersianFormatters.formatNumber(cost) : '',
        );
}

class CreatePurchaseScreen extends StatefulWidget {
  const CreatePurchaseScreen({super.key});

  @override
  State<CreatePurchaseScreen> createState() => _CreatePurchaseScreenState();
}

class _CreatePurchaseScreenState extends State<CreatePurchaseScreen> {
  final List<_Line> _lines = [];
  final _supplierCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  DateTime _selectedDate = DateTime.now();

  @override
  void dispose() {
    _supplierCtrl.dispose();
    _noteCtrl.dispose();
    for (final l in _lines) {
      l.costCtrl.dispose();
    }
    super.dispose();
  }

  int get _total => _lines.fold(0, (s, l) => s + l.item.lineCost);

  void _addProduct(Product p) {
    if (p.id == null) return;
    final idx = _lines.indexWhere((l) => l.item.productId == p.id);
    setState(() {
      if (idx >= 0) {
        final item = _lines[idx].item.copyWith(quantity: _lines[idx].item.quantity + 1);
        _lines[idx].item = item;
      } else {
        _lines.add(_Line(
          PurchaseItem(
            productId: p.id!,
            productName: p.name,
            variant: p.variant,
            quantity: 1,
            unitCost: p.buyPrice,
          ),
          p.buyPrice,
        ));
      }
    });
  }

  Future<void> _scanAndAdd() async {
    final code = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const BarcodeScannerScreen()),
    );
    if (code == null || !mounted) return;
    final shop = context.read<ShopProvider>();
    final found = shop.findProductBySku(code);
    if (found != null) {
      _addProduct(found);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('«${found.displayTitle}» به رسید خرید اضافه شد')),
        );
      }
      return;
    }
    // کالا موجود نیست → پیشنهاد ثبت کالای جدید با همین بارکد
    final create = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('کالا یافت نشد'),
        content: Text('کالایی با بارکد $code در انبار نیست.\nمی‌خواهید همین حالا با این بارکد ثبتش کنید؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('نه'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('ثبت کالای جدید'),
          ),
        ],
      ),
    );
    if (create == true && mounted) {
      await showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        builder: (_) => ProductFormSheet(initialSku: code),
      );
      if (!mounted) return;
      final p2 = context.read<ShopProvider>().findProductBySku(code);
      if (p2 != null) {
        _addProduct(p2);
      }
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
                      hintText: 'جستجوی کالا برای افزودن به رسید خرید...',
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
                                  'موجودی: ${PersianFormatters.formatNumber(p.stock)} • بهای خرید: ${PersianFormatters.formatMoney(p.buyPrice, currency: c)}',
                                ),
                                trailing: FilledButton.tonal(
                                  onPressed: () {
                                    _addProduct(p);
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

  Future<void> _pickDate() async {
    final j = await showJalaliDatePicker(
      context,
      initial: Jalali.fromDateTime(_selectedDate),
    );
    if (j != null) {
      setState(() => _selectedDate = j.toDateTime());
    }
  }

  Future<void> _submit() async {
    if (_lines.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('حداقل یک کالا به رسید خرید اضافه کنید')),
      );
      return;
    }

    final shop = context.read<ShopProvider>();
    final items = _lines.map((l) {
      final cost = PersianFormatters.parseInt(l.costCtrl.text);
      return l.item.copyWith(unitCost: cost);
    }).toList();

    await shop.createPurchase(
      items: items,
      supplierName: _supplierCtrl.text,
      note: _noteCtrl.text,
      date: _selectedDate,
    );

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('رسید خرید ثبت شد، موجودی انبار و بهای تمام‌شده بروز شد'),
        ),
      );
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ShopProvider>().settings.currency;

    return Scaffold(
      appBar: AppBar(
        title: const Text('ثبت خرید انبار'),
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
          TextField(
            controller: _supplierCtrl,
            decoration: const InputDecoration(
              labelText: 'تامین‌کننده / فروشنده (اختیاری)',
            ),
          ),
          const SizedBox(height: 10),
          Card(
            child: ListTile(
              leading: const Icon(Icons.event_outlined),
              title: const Text('تاریخ خرید'),
              subtitle: Text(
                JalaliUtils.formatDate(_selectedDate),
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppTheme.primary,
                ),
              ),
              trailing: const Icon(Icons.chevron_left),
              onTap: _pickDate,
            ),
          ),
          const SizedBox(height: 12),

          Row(
            children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  icon: const Icon(Icons.add_box_outlined),
                  label: const Text('انتخاب کالا'),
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

          if (_lines.isEmpty)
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
            ..._lines.asMap().entries.map((entry) {
              final idx = entry.key;
              final line = entry.value;
              final item = line.item;
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              item.displayTitle,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(
                              Icons.delete_outline,
                              size: 20,
                              color: AppTheme.danger,
                            ),
                            onPressed: () {
                              setState(() {
                                line.costCtrl.dispose();
                                _lines.removeAt(idx);
                              });
                            },
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          const Text('تعداد:'),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.remove_circle_outline),
                            onPressed: () {
                              setState(() {
                                if (item.quantity > 1) {
                                  _lines[idx].item =
                                      item.copyWith(quantity: item.quantity - 1);
                                }
                              });
                            },
                          ),
                          Text(
                            PersianFormatters.formatNumber(item.quantity),
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.add_circle_outline),
                            onPressed: () {
                              setState(() {
                                _lines[idx].item =
                                    item.copyWith(quantity: item.quantity + 1);
                              });
                            },
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextField(
                              controller: line.costCtrl,
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                ThousandsSeparatorInputFormatter(),
                              ],
                              decoration: InputDecoration(
                                labelText: 'بهای هر واحد ($c)',
                                isDense: true,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }),

          const SizedBox(height: 12),
          TextField(
            controller: _noteCtrl,
            decoration: const InputDecoration(
              labelText: 'یادداشت (اختیاری)',
            ),
          ),
          const SizedBox(height: 16),

          Card(
            color: AppTheme.primaryLight.withAlpha(110),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'جمع خرید:',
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
          FilledButton(
            onPressed: _submit,
            child: const Text('ثبت رسید خرید'),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
