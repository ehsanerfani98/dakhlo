import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shamsi_date/shamsi_date.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/jalali_utils.dart';
import '../../core/utils/persian_formatters.dart';
import '../../data/models/expense.dart';
import '../../providers/shop_provider.dart';
import 'jalali_date_picker.dart';

class ExpenseFormSheet extends StatefulWidget {
  const ExpenseFormSheet({super.key});

  @override
  State<ExpenseFormSheet> createState() => _ExpenseFormSheetState();
}

class _ExpenseFormSheetState extends State<ExpenseFormSheet> {
  final _formKey = GlobalKey<FormState>();
  final _titleCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  ExpenseCategory _category = ExpenseCategory.shipping;
  DateTime _selectedDate = DateTime.now();

  @override
  void dispose() {
    _titleCtrl.dispose();
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final expense = Expense(
      title: _titleCtrl.text.trim(),
      category: _category,
      amount: PersianFormatters.parseInt(_amountCtrl.text),
      note: _noteCtrl.text.trim(),
      createdAt: _selectedDate.millisecondsSinceEpoch,
    );
    await context.read<ShopProvider>().addExpense(expense);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final currency = context.read<ShopProvider>().settings.currency;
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
              const Text(
                'ثبت هزینه مغازه / آنلاین‌شاپ',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _titleCtrl,
                decoration: const InputDecoration(
                  labelText: 'عنوان هزینه (مثلاً هزینه پست یا اجاره) *',
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'عنوان هزینه الزامی است' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _amountCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [ThousandsSeparatorInputFormatter()],
                decoration: InputDecoration(labelText: 'مبلغ ($currency) *'),
                validator: (v) => PersianFormatters.parseInt(v ?? '') <= 0
                    ? 'مبلغ معتبر وارد کنید'
                    : null,
              ),
              const SizedBox(height: 12),
              Card(
                child: ListTile(
                  dense: true,
                  leading: const Icon(Icons.event_outlined, size: 20),
                  title: const Text(
                    'تاریخ هزینه',
                    style: TextStyle(fontSize: 14),
                  ),
                  subtitle: Text(
                    JalaliUtils.formatDate(_selectedDate),
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppTheme.primary,
                      fontSize: 13,
                    ),
                  ),
                  trailing: const Icon(Icons.chevron_left, size: 20),
                  onTap: () async {
                    final j = await showJalaliDatePicker(
                      context,
                      initial: Jalali.fromDateTime(_selectedDate),
                    );
                    if (j != null) {
                      setState(() => _selectedDate = j.toDateTime());
                    }
                  },
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: ExpenseCategory.values.map((cat) {
                  return ChoiceChip(
                    label: Text(cat.label),
                    selected: _category == cat,
                    onSelected: (_) => setState(() => _category = cat),
                  );
                }).toList(),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _noteCtrl,
                decoration: const InputDecoration(labelText: 'توضیحات (اختیاری)'),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _save,
                child: const Text('ثبت هزینه'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
