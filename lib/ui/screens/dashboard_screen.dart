import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/jalali_utils.dart';
import '../../core/utils/persian_formatters.dart';
import '../../providers/shop_provider.dart';
import '../widgets/expense_form_sheet.dart';
import 'accounts_screen.dart';
import 'create_purchase_screen.dart';
import 'create_sale_screen.dart';
import 'settings_screen.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final shop = context.watch<ShopProvider>();
    final c = shop.settings.currency;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(shop.settings.shopName),
            Text(
              JalaliUtils.formatReadableToday(),
              style: const TextStyle(
                fontSize: 12,
                color: AppTheme.textSecondary,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'حساب‌ها و بدهی‌ها',
            icon: const Icon(Icons.account_balance_wallet_outlined),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AccountsScreen()),
              );
            },
          ),
          IconButton(
            tooltip: 'تنظیمات و بکاپ',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const SettingsScreen()),
              );
            },
          ),
        ],
      ),
      body: shop.isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: shop.refreshAll,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  // دکمه‌های اقدام سریع
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: FilledButton.icon(
                          icon: const Icon(Icons.add_shopping_cart),
                          label: const Text('ثبت فروش سریع'),
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const CreateSaleScreen(),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: FilledButton.tonalIcon(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 48),
                          ),
                          icon: const Icon(Icons.shopping_bag_outlined, size: 20),
                          label: const Text('خرید جدید'),
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const CreatePurchaseScreen(),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 44),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.remove_circle_outline, size: 18),
                    label: const Text('ثبت هزینه'),
                    onPressed: () {
                      showModalBottomSheet(
                        context: context,
                        isScrollControlled: true,
                        builder: (_) => const ExpenseFormSheet(),
                      );
                    },
                  ),
                  const SizedBox(height: 16),

                  // کارت خلاصه امروز
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [AppTheme.primary, Color(0xFF115E59)],
                        begin: Alignment.topRight,
                        end: Alignment.bottomLeft,
                      ),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'فروش امروز',
                          style: TextStyle(color: Colors.white70, fontSize: 13),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          PersianFormatters.formatMoney(
                            shop.todaySales,
                            currency: c,
                          ),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            _MiniStat(
                              label: 'سود فروش امروز',
                              value: PersianFormatters.formatMoney(
                                shop.todayGrossProfit,
                                currency: c,
                              ),
                            ),
                            _MiniStat(
                              label: 'هزینه امروز',
                              value: PersianFormatters.formatMoney(
                                shop.todayExpenses,
                                currency: c,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // کارت‌های آمار ماهانه و بدهکاران
                  GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 1.55,
                    children: [
                      _KpiCard(
                        title: 'فروش این ماه',
                        value: PersianFormatters.formatMoney(
                          shop.monthSales,
                          currency: c,
                        ),
                        icon: Icons.trending_up,
                        color: AppTheme.accent,
                      ),
                      _KpiCard(
                        title: 'سود خالص این ماه',
                        value: PersianFormatters.formatMoney(
                          shop.monthNetProfit,
                          currency: c,
                        ),
                        icon: Icons.savings_outlined,
                        color: shop.monthNetProfit >= 0
                            ? AppTheme.success
                            : AppTheme.danger,
                      ),
                      _KpiCard(
                        title: 'خرید انبار این ماه',
                        value: PersianFormatters.formatMoney(
                          shop.monthPurchases,
                          currency: c,
                        ),
                        icon: Icons.local_mall_outlined,
                        color: AppTheme.primary,
                      ),
                      _KpiCard(
                        title: 'مرجوعی این ماه',
                        value: PersianFormatters.formatMoney(
                          shop.monthReturnsTotal,
                          currency: c,
                        ),
                        icon: Icons.undo,
                        color: shop.monthReturnsTotal > 0
                            ? AppTheme.warning
                            : AppTheme.textSecondary,
                      ),
                      _KpiCard(
                        title: 'طلب از مشتریان (نسیه)',
                        value: PersianFormatters.formatMoney(
                          shop.totalCustomerDebt,
                          currency: c,
                        ),
                        icon: Icons.people_outline,
                        color: AppTheme.warning,
                      ),
                      _KpiCard(
                        title: 'ارزش موجودی انبار',
                        value: PersianFormatters.formatMoney(
                          shop.totalInventoryValue,
                          currency: c,
                        ),
                        icon: Icons.warehouse_outlined,
                        color: AppTheme.accent,
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // هشدار کالاهای کم‌موجود
                  if (shop.lowStockProducts.isNotEmpty) ...[
                    Row(
                      children: [
                        const Icon(
                          Icons.warning_amber_rounded,
                          color: AppTheme.warning,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'کالاهای رو به اتمام (${PersianFormatters.formatNumber(shop.lowStockProducts.length)})',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ...shop.lowStockProducts.take(5).map(
                          (p) => Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ListTile(
                              title: Text(
                                p.displayTitle,
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                              subtitle: p.sku.isNotEmpty
                                  ? Text('کد: ${p.sku}')
                                  : null,
                              trailing: Chip(
                                backgroundColor: p.isOutOfStock
                                    ? AppTheme.danger.withAlpha(28)
                                    : AppTheme.warning.withAlpha(28),
                                label: Text(
                                  p.isOutOfStock
                                      ? 'ناموجود'
                                      : 'موجودی: ${PersianFormatters.formatNumber(p.stock)}',
                                  style: TextStyle(
                                    color: p.isOutOfStock
                                        ? AppTheme.danger
                                        : AppTheme.warning,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                  ] else if (shop.products.isEmpty) ...[
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(20),
                        child: Column(
                          children: [
                            Icon(
                              Icons.storefront_outlined,
                              size: 44,
                              color: AppTheme.primary,
                            ),
                            SizedBox(height: 10),
                            Text(
                              'به حسابینو خوش آمدید!',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            SizedBox(height: 6),
                            Text(
                              'برای شروع، از تب «انبار» اولین کالای مغازه یا آنلاین‌شاپ خود را ثبت کنید تا فروش و سود شما خودکار محاسبه شود.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: AppTheme.textSecondary),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final String label;
  final String value;
  const _MiniStat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11)),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _KpiCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;

  const _KpiCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: color),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
