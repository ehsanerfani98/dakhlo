import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/jalali_utils.dart';
import '../../core/utils/persian_formatters.dart';
import '../../data/models/customer.dart';
import '../../providers/shop_provider.dart';
import '../widgets/customer_form_sheet.dart';
import '../widgets/expense_form_sheet.dart';

class AccountsScreen extends StatelessWidget {
  const AccountsScreen({super.key});

  Future<void> _showSettleDialog(BuildContext context, Customer customer) async {
    final ctrl = TextEditingController(
      text: PersianFormatters.formatNumber(customer.debt),
    );
    final currency = context.read<ShopProvider>().settings.currency;

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('تسویه حساب ${customer.name}'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          inputFormatters: [ThousandsSeparatorInputFormatter()],
          decoration: InputDecoration(labelText: 'مبلغ پرداختی ($currency)'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: () async {
              final amount = PersianFormatters.parseInt(ctrl.text);
              if (amount > 0 && customer.id != null) {
                await context.read<ShopProvider>().settleDebt(customer.id!, amount);
              }
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('ثبت پرداخت'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shop = context.watch<ShopProvider>();
    final c = shop.settings.currency;

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('حساب‌ها و هزینه‌ها'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'مشتریان و نسیه'),
              Tab(text: 'هزینه‌های مغازه'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            // تب ۱: مشتریان و دفتر نسیه
            Scaffold(
              floatingActionButton: FloatingActionButton.extended(
                heroTag: 'add_customer',
                onPressed: () {
                  showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => const CustomerFormSheet(),
                  );
                },
                icon: const Icon(Icons.person_add),
                label: const Text('مشتری جدید'),
              ),
              body: shop.customers.isEmpty
                  ? const Center(
                      child: Text(
                        'مشتری ثبت نشده است.',
                        style: TextStyle(color: AppTheme.textSecondary),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
                      itemCount: shop.customers.length,
                      itemBuilder: (_, i) {
                        final cust = shop.customers[i];
                        return Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: ListTile(
                            title: Text(
                              cust.name,
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            subtitle: Text(
                              [
                                if (cust.phone.isNotEmpty) cust.phone,
                                if (cust.note.isNotEmpty) cust.note,
                                cust.debt > 0
                                    ? 'بدهی: ${PersianFormatters.formatMoney(cust.debt, currency: c)}'
                                    : 'تسویه شده',
                              ].join(' • '),
                              style: TextStyle(
                                color: cust.debt > 0
                                    ? AppTheme.danger
                                    : AppTheme.success,
                              ),
                            ),
                            trailing: cust.debt > 0
                                ? Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        tooltip: 'ارسال یادآوری محترمانه',
                                        icon: const Icon(Icons.share_outlined),
                                        onPressed: () {
                                          final msg =
                                              'سلام ${cust.name} عزیز، مانده حساب شما در ${shop.settings.shopName} مبلغ ${PersianFormatters.formatMoney(cust.debt, currency: c)} می‌باشد.'
                                              '${shop.settings.cardNumber.isNotEmpty ? '\nشماره کارت: ${shop.settings.cardNumber}' : ''}';
                                          SharePlus.instance
                                              .share(ShareParams(text: msg));
                                        },
                                      ),
                                      FilledButton.tonal(
                                        onPressed: () =>
                                            _showSettleDialog(context, cust),
                                        child: const Text('تسویه'),
                                      ),
                                    ],
                                  )
                                : IconButton(
                                    icon: const Icon(Icons.edit_outlined),
                                    onPressed: () {
                                      showModalBottomSheet(
                                        context: context,
                                        isScrollControlled: true,
                                        builder: (_) =>
                                            CustomerFormSheet(existing: cust),
                                      );
                                    },
                                  ),
                          ),
                        );
                      },
                    ),
            ),

            // تب ۲: هزینه‌ها
            Scaffold(
              floatingActionButton: FloatingActionButton.extended(
                heroTag: 'add_expense',
                onPressed: () {
                  showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => const ExpenseFormSheet(),
                  );
                },
                icon: const Icon(Icons.add),
                label: const Text('ثبت هزینه'),
              ),
              body: shop.expenses.isEmpty
                  ? const Center(
                      child: Text(
                        'هزینه‌ای ثبت نشده است.',
                        style: TextStyle(color: AppTheme.textSecondary),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
                      itemCount: shop.expenses.length,
                      itemBuilder: (_, i) {
                        final exp = shop.expenses[i];
                        return Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: ListTile(
                            title: Text(
                              exp.title,
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            subtitle: Text(
                              '${exp.category.label} • ${JalaliUtils.formatDate(exp.createdDate)}',
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  PersianFormatters.formatMoney(
                                    exp.amount,
                                    currency: c,
                                  ),
                                  style: const TextStyle(
                                    color: AppTheme.danger,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline, size: 20),
                                  onPressed: exp.id != null
                                      ? () => shop.deleteExpense(exp.id!)
                                      : null,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
