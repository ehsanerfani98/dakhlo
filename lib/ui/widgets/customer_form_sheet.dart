import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/utils/persian_formatters.dart';
import '../../data/models/customer.dart';
import '../../providers/shop_provider.dart';

class CustomerFormSheet extends StatefulWidget {
  final Customer? existing;
  const CustomerFormSheet({super.key, this.existing});

  @override
  State<CustomerFormSheet> createState() => _CustomerFormSheetState();
}

class _CustomerFormSheetState extends State<CustomerFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _noteCtrl;
  late final TextEditingController _debtCtrl;

  @override
  void initState() {
    super.initState();
    final c = widget.existing;
    _nameCtrl = TextEditingController(text: c?.name ?? '');
    _phoneCtrl = TextEditingController(text: c?.phone ?? '');
    _noteCtrl = TextEditingController(text: c?.note ?? '');
    _debtCtrl = TextEditingController(
      text: c != null && c.debt > 0 ? PersianFormatters.formatNumber(c.debt) : '',
    );
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _noteCtrl.dispose();
    _debtCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final customer = Customer(
      id: widget.existing?.id,
      name: _nameCtrl.text.trim(),
      phone: _phoneCtrl.text.trim(),
      note: _noteCtrl.text.trim(),
      debt: PersianFormatters.parseInt(_debtCtrl.text),
      createdAt:
          widget.existing?.createdAt ?? DateTime.now().millisecondsSinceEpoch,
    );
    await context.read<ShopProvider>().addOrUpdateCustomer(customer);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final currency = context.read<ShopProvider>().settings.currency;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, bottomInset + 16),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.existing == null ? 'افزودن مشتری جدید' : 'ویرایش مشتری',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _nameCtrl,
              decoration: const InputDecoration(labelText: 'نام و نام خانوادگی *'),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'نام مشتری الزامی است' : null,
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'شماره تماس'),
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _noteCtrl,
              decoration: const InputDecoration(
                labelText: 'آیدی اینستاگرام / آدرس (اختیاری)',
              ),
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _debtCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [ThousandsSeparatorInputFormatter()],
              decoration: InputDecoration(
                labelText: 'بدهی قبلی ($currency - اختیاری)',
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _save,
              child: const Text('ذخیره مشتری'),
            ),
          ],
        ),
      ),
    );
  }
}
