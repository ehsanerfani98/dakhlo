import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/utils/persian_formatters.dart';
import '../../data/models/product.dart';
import '../../providers/shop_provider.dart';
import '../screens/barcode_scanner_screen.dart';

class ProductFormSheet extends StatefulWidget {
  final Product? existing;
  const ProductFormSheet({super.key, this.existing});

  @override
  State<ProductFormSheet> createState() => _ProductFormSheetState();
}

class _ProductFormSheetState extends State<ProductFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _skuCtrl;
  late final TextEditingController _variantCtrl;
  late final TextEditingController _categoryCtrl;
  late final TextEditingController _buyCtrl;
  late final TextEditingController _sellCtrl;
  late final TextEditingController _stockCtrl;
  late final TextEditingController _minStockCtrl;

  @override
  void initState() {
    super.initState();
    final p = widget.existing;
    _nameCtrl = TextEditingController(text: p?.name ?? '');
    _skuCtrl = TextEditingController(text: p?.sku ?? '');
    _variantCtrl = TextEditingController(text: p?.variant ?? '');
    _categoryCtrl = TextEditingController(text: p?.category ?? 'عمومی');
    _buyCtrl = TextEditingController(
      text: p != null ? PersianFormatters.formatNumber(p.buyPrice) : '',
    );
    _sellCtrl = TextEditingController(
      text: p != null ? PersianFormatters.formatNumber(p.sellPrice) : '',
    );
    _stockCtrl = TextEditingController(
      text: p != null ? p.stock.toString() : '1',
    );
    _minStockCtrl = TextEditingController(
      text: p != null ? p.minStock.toString() : '3',
    );
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _skuCtrl.dispose();
    _variantCtrl.dispose();
    _categoryCtrl.dispose();
    _buyCtrl.dispose();
    _sellCtrl.dispose();
    _stockCtrl.dispose();
    _minStockCtrl.dispose();
    super.dispose();
  }

  Future<void> _scanSku() async {
    final code = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const BarcodeScannerScreen()),
    );
    if (code != null && mounted) {
      _skuCtrl.text = code;
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final shop = context.read<ShopProvider>();
    final product = Product(
      id: widget.existing?.id,
      name: _nameCtrl.text.trim(),
      sku: _skuCtrl.text.trim(),
      variant: _variantCtrl.text.trim(),
      category:
          _categoryCtrl.text.trim().isEmpty ? 'عمومی' : _categoryCtrl.text.trim(),
      buyPrice: PersianFormatters.parseInt(_buyCtrl.text),
      sellPrice: PersianFormatters.parseInt(_sellCtrl.text),
      stock: PersianFormatters.parseInt(_stockCtrl.text),
      minStock: PersianFormatters.parseInt(_minStockCtrl.text),
      createdAt:
          widget.existing?.createdAt ?? DateTime.now().millisecondsSinceEpoch,
    );
    await shop.addOrUpdateProduct(product);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.read<ShopProvider>().settings;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, bottomInset + 16),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.existing == null ? 'افزودن کالای جدید' : 'ویرایش کالا',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _nameCtrl,
                decoration: const InputDecoration(labelText: 'نام کالا *'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'نام کالا الزامی است' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _variantCtrl,
                decoration: InputDecoration(
                  labelText: 'ویژگی / تنوع (اختیاری)',
                  hintText: settings.businessType.variantHint,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _skuCtrl,
                      decoration: InputDecoration(
                        labelText: 'کد کالا / بارکد',
                        suffixIcon: IconButton(
                          icon: const Icon(Icons.qr_code_scanner),
                          onPressed: _scanSku,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _categoryCtrl,
                      decoration: const InputDecoration(labelText: 'دسته‌بندی'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _buyCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [ThousandsSeparatorInputFormatter()],
                      decoration: InputDecoration(
                        labelText: 'قیمت خرید (${settings.currency})',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _sellCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [ThousandsSeparatorInputFormatter()],
                      decoration: InputDecoration(
                        labelText: 'قیمت فروش (${settings.currency}) *',
                      ),
                      validator: (v) => PersianFormatters.parseInt(v ?? '') <= 0
                          ? 'قیمت فروش را وارد کنید'
                          : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _stockCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'موجودی فعلی'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _minStockCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'هشدار کم‌موجودی'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _save,
                child: Text(widget.existing == null ? 'ذخیره کالا' : 'بروزرسانی کالا'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
