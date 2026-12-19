import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/models/shop_settings.dart';
import '../../providers/shop_provider.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _cardCtrl;
  late String _currency;
  late BusinessType _businessType;

  @override
  void initState() {
    super.initState();
    final s = context.read<ShopProvider>().settings;
    _nameCtrl = TextEditingController(text: s.shopName);
    _phoneCtrl = TextEditingController(text: s.phone);
    _cardCtrl = TextEditingController(text: s.cardNumber);
    _currency = s.currency;
    _businessType = s.businessType;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _cardCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    await context.read<ShopProvider>().saveSettings(
          ShopSettings(
            shopName: _nameCtrl.text.trim().isEmpty
                ? 'فروشگاه من'
                : _nameCtrl.text.trim(),
            phone: _phoneCtrl.text.trim(),
            cardNumber: _cardCtrl.text.trim(),
            currency: _currency,
            businessType: _businessType,
          ),
        );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تنظیمات با موفقیت ذخیره شد')),
      );
      Navigator.pop(context);
    }
  }

  Future<void> _exportBackup() async {
    final jsonData = await context.read<ShopProvider>().exportBackupJson();
    final dir = await getTemporaryDirectory();
    final file = File(
      '${dir.path}/hesabinoo_backup_${DateTime.now().millisecondsSinceEpoch}.json',
    );
    await file.writeAsString(jsonData);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        text: 'نسخه پشتیبان اطلاعات برنامه حسابینو',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('تنظیمات فروشگاه و پشتیبان')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _nameCtrl,
            decoration: const InputDecoration(labelText: 'نام فروشگاه / پیج'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _phoneCtrl,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'شماره تماس (درج در فاکتور)'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _cardCtrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'شماره کارت بانکی (درج در فاکتور ارسالی)',
            ),
          ),
          const SizedBox(height: 16),
          const Text('نوع کسب‌وکار', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: BusinessType.values.map((t) {
              return ChoiceChip(
                label: Text(t.label),
                selected: _businessType == t,
                onSelected: (_) => setState(() => _businessType = t),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),
          const Text('واحد پول', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: ['تومان', 'ریال'].map((cur) {
              return ChoiceChip(
                label: Text(cur),
                selected: _currency == cur,
                onSelected: (_) => setState(() => _currency = cur),
              );
            }).toList(),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _save,
            child: const Text('ذخیره تنظیمات'),
          ),
          const SizedBox(height: 24),
          const Divider(),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
            icon: const Icon(Icons.backup_outlined),
            label: const Text('تهیه نسخه پشتیبان (ارسال فایل JSON)'),
            onPressed: _exportBackup,
          ),
        ],
      ),
    );
  }
}
