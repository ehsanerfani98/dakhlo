import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shamsi_date/shamsi_date.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/jalali_utils.dart';
import '../../core/utils/persian_formatters.dart';
import '../../providers/shop_provider.dart';
import '../widgets/jalali_date_picker.dart';

enum _Period { last7Days, last30Days, thisMonth, lastMonth, custom }

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  _Period _period = _Period.last30Days;
  DateTime? _customStart;
  DateTime? _customEnd;

  (DateTime, DateTime) get _range {
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final tomorrow = todayStart.add(const Duration(days: 1));
    switch (_period) {
      case _Period.last7Days:
        return (todayStart.subtract(const Duration(days: 6)), tomorrow);
      case _Period.last30Days:
        return (todayStart.subtract(const Duration(days: 29)), tomorrow);
      case _Period.thisMonth:
        final j = Jalali.now();
        final start = Jalali(j.year, j.month, 1).toDateTime();
        return (start, tomorrow);
      case _Period.lastMonth:
        final j = Jalali.now();
        var y = j.year;
        var m = j.month - 1;
        if (m < 1) {
          m += 12;
          y -= 1;
        }
        final jm = Jalali(y, m, 1);
        final start = jm.toDateTime();
        final end = Jalali(y, m, jm.monthLength)
            .toDateTime()
            .add(const Duration(days: 1));
        return (start, end);
      case _Period.custom:
        final start = _customStart ?? todayStart.subtract(const Duration(days: 29));
        final end = (_customEnd ?? now).add(const Duration(days: 1));
        return (DateTime(start.year, start.month, start.day), end);
    }
  }

  String get _periodLabel {
    switch (_period) {
      case _Period.last7Days:
        return '۷ روز اخیر';
      case _Period.last30Days:
        return '۳۰ روز اخیر';
      case _Period.thisMonth:
        return 'ماه جاری';
      case _Period.lastMonth:
        return 'ماه گذشته';
      case _Period.custom:
        final (start, end) = _range;
        return '${JalaliUtils.formatDate(start)} تا ${JalaliUtils.formatDate(end.subtract(const Duration(days: 1)))}';
    }
  }

  Future<void> _pickCustomRange() async {
    final now = Jalali.now();
    var y = now.year;
    var m = now.month - 1;
    if (m < 1) {
      m += 12;
      y -= 1;
    }
    final defaultFrom = Jalali(y, m, 1);
    final from = await showJalaliDatePicker(
      context,
      initial: _customStart != null
          ? Jalali.fromDateTime(_customStart!)
          : defaultFrom,
    );
    if (from == null || !mounted) return;
    final to = await showJalaliDatePicker(
      context,
      initial: Jalali.fromDateTime(_customEnd ?? DateTime.now()),
    );
    if (to == null || !mounted) return;
    setState(() {
      _customStart = from.toDateTime();
      _customEnd = to.toDateTime();
      _period = _Period.custom;
    });
  }

  @override
  Widget build(BuildContext context) {
    final shop = context.watch<ShopProvider>();
    final c = shop.settings.currency;
    final (start, end) = _range;

    final rangeInvoices = shop.invoices
        .where((inv) =>
            !inv.createdDate.isBefore(start) && inv.createdDate.isBefore(end))
        .toList();
    final rangeExpenses = shop.expenses
        .where((exp) =>
            !exp.createdDate.isBefore(start) && exp.createdDate.isBefore(end))
        .toList();
    final rangePurchases = shop.purchases
        .where((p) =>
            !p.purchaseDate.isBefore(start) && p.purchaseDate.isBefore(end))
        .toList();
    final rangeReturns = shop.returns
        .where((r) =>
            !r.returnDate.isBefore(start) && r.returnDate.isBefore(end))
        .toList();

    final sales = rangeInvoices.fold(0, (s, i) => s + i.total);
    final grossProfit = rangeInvoices.fold(0, (s, i) => s + i.totalProfit);
    final expensesTotal = rangeExpenses.fold(0, (s, e) => s + e.amount);
    final purchasesTotal = rangePurchases.fold(0, (s, p) => s + p.total);
    final returnsTotal = rangeReturns.fold(0, (s, r) => s + r.refundTotal);
    final netProfit = grossProfit - expensesTotal;

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('گزارش‌ها و نمودارها'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'نمودارها و گزارش'),
              Tab(text: 'مرجوعی‌ها'),
            ],
          ),
        ),
        body: shop.isLoading
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                children: [
                  _buildChartsTab(shop, c, sales, grossProfit, expensesTotal,
                      purchasesTotal, returnsTotal, netProfit),
                  _buildReturnsTab(shop, c),
                ],
              ),
      ),
    );
  }

  Widget _buildChartsTab(
    ShopProvider shop,
    String c,
    int sales,
    int grossProfit,
    int expensesTotal,
    int purchasesTotal,
    int returnsTotal,
    int netProfit,
  ) {
    return RefreshIndicator(
      onRefresh: shop.refreshAll,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // ---- انتخاب بازه ----
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                label: const Text('۷ روز'),
                selected: _period == _Period.last7Days,
                onSelected: (_) => setState(() => _period = _Period.last7Days),
              ),
              ChoiceChip(
                label: const Text('۳۰ روز'),
                selected: _period == _Period.last30Days,
                onSelected: (_) => setState(() => _period = _Period.last30Days),
              ),
              ChoiceChip(
                label: const Text('ماه جاری'),
                selected: _period == _Period.thisMonth,
                onSelected: (_) => setState(() => _period = _Period.thisMonth),
              ),
              ChoiceChip(
                label: const Text('ماه گذشته'),
                selected: _period == _Period.lastMonth,
                onSelected: (_) => setState(() => _period = _Period.lastMonth),
              ),
              ActionChip(
                avatar: const Icon(Icons.date_range, size: 18),
                label: Text(
                  _period == _Period.custom
                      ? _periodLabel
                      : 'بازه دلخواه (شمسی)',
                ),
                onPressed: _pickCustomRange,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'بازه گزارش: $_periodLabel',
            style: const TextStyle(
              fontSize: 12,
              color: AppTheme.textSecondary,
            ),
          ),
          const SizedBox(height: 14),

          // ---- KPI بازه ----
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 1.15,
            children: [
              _Kpi(
                title: 'فروش',
                value: sales,
                currency: c,
                icon: Icons.sell_outlined,
                color: AppTheme.primary,
              ),
              _Kpi(
                title: 'سود ناخالص',
                value: grossProfit,
                currency: c,
                icon: Icons.trending_up,
                color: AppTheme.accent,
              ),
              _Kpi(
                title: 'هزینه‌ها',
                value: expensesTotal,
                currency: c,
                icon: Icons.receipt_outlined,
                color: AppTheme.warning,
              ),
              _Kpi(
                title: 'سود خالص',
                value: netProfit,
                currency: c,
                icon: Icons.savings_outlined,
                color: netProfit >= 0 ? AppTheme.success : AppTheme.danger,
              ),
              _Kpi(
                title: 'خرید انبار',
                value: purchasesTotal,
                currency: c,
                icon: Icons.local_mall_outlined,
                color: AppTheme.textSecondary,
              ),
              _Kpi(
                title: 'مرجوعی',
                value: returnsTotal,
                currency: c,
                icon: Icons.undo,
                color: AppTheme.danger,
              ),
            ],
          ),
          const SizedBox(height: 18),

          // ---- نمودار میله‌ای ۱۴ روز ----
          _ChartCard(
            title: 'فروش و سود روزانه (۱۴ روز اخیر)',
            legend: const [
              (label: 'فروش', color: AppTheme.primary),
              (label: 'سود', color: AppTheme.success),
            ],
            child: SizedBox(
              height: 230,
              child: _buildDailyBarChart(shop),
            ),
          ),
          const SizedBox(height: 16),

          // ---- نمودار خطی ۶ ماه ----
          _ChartCard(
            title: 'روند ۶ ماه شمسی اخیر',
            legend: const [
              (label: 'فروش', color: AppTheme.accent),
              (label: 'سود', color: AppTheme.success),
            ],
            child: SizedBox(
              height: 220,
              child: _buildMonthlyLineChart(shop),
            ),
          ),
          const SizedBox(height: 16),

          // ---- پرفروش‌ترین‌ها ----
          _ChartCard(
            title: 'پرفروش‌ترین کالاها (بر اساس درآمد)',
            child: _buildTopProducts(shop, c),
          ),
          const SizedBox(height: 16),

          // ---- روش‌های پرداخت ----
          _ChartCard(
            title: 'سهم روش‌های پرداخت (کل فروش)',
            child: _buildPaymentPie(shop, c),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildDailyBarChart(ShopProvider shop) {
    final data = shop.salesProfitByDay(14);
    final maxVal = data.fold<int>(
      1,
      (m, e) => m > e.sales ? m : e.sales,
    ).toDouble();

    return BarChart(
      BarChartData(
        alignment: BarChartAlignment.spaceAround,
        maxY: maxVal * 1.25,
        gridData: const FlGridData(show: false),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          leftTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              getTitlesWidget: (value, meta) {
                final idx = value.toInt();
                if (idx < 0 || idx >= data.length) return const SizedBox();
                final j = Jalali.fromDateTime(data[idx].day);
                return Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    PersianFormatters.toPersianDigits('${j.day}'),
                    style: const TextStyle(
                      fontSize: 9,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                );
              },
              reservedSize: 22,
            ),
          ),
        ),
        barGroups: List.generate(data.length, (i) {
          final e = data[i];
          return BarChartGroupData(
            x: i,
            barRods: [
              BarChartRodData(
                toY: e.sales.toDouble(),
                width: 8,
                borderRadius: BorderRadius.circular(3),
                color: AppTheme.primary,
              ),
              BarChartRodData(
                toY: e.profit.toDouble(),
                width: 8,
                borderRadius: BorderRadius.circular(3),
                color: AppTheme.success,
              ),
            ],
          );
        }),
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipItem: (group, gi, rod, ri) {
              final e = data[group.x];
              final label = rod.toY == e.sales.toDouble() ? 'فروش' : 'سود';
              return BarTooltipItem(
                '$label\n${PersianFormatters.formatMoney(rod.toY.toInt())}',
                const TextStyle(color: Colors.white, fontSize: 11),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildMonthlyLineChart(ShopProvider shop) {
    final months = shop.monthlyTotals(6);
    final maxVal = months.fold<int>(
      1,
      (m, e) => m > e.sales ? m : e.sales,
    ).toDouble();

    return LineChart(
      LineChartData(
        minX: 0,
        maxX: (months.length - 1).toDouble(),
        minY: 0,
        maxY: maxVal * 1.25,
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: maxVal / 4,
          getDrawingHorizontalLine: (v) => const FlLine(
            color: Color(0x14143555),
            strokeWidth: 1,
          ),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          leftTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 24,
              interval: 1,
              getTitlesWidget: (value, meta) {
                final idx = value.toInt();
                if (idx < 0 || idx >= months.length) return const SizedBox();
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    months[idx].label,
                    style: const TextStyle(
                      fontSize: 10,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: List.generate(
              months.length,
              (i) => FlSpot(i.toDouble(), months[i].sales.toDouble()),
            ),
            isCurved: true,
            color: AppTheme.accent,
            barWidth: 3,
            dotData: const FlDotData(show: true),
            belowBarData: BarAreaData(
              show: true,
              color: AppTheme.accent.withAlpha(40),
            ),
          ),
          LineChartBarData(
            spots: List.generate(
              months.length,
              (i) => FlSpot(i.toDouble(), months[i].profit.toDouble()),
            ),
            isCurved: true,
            color: AppTheme.success,
            barWidth: 3,
            dotData: const FlDotData(show: true),
          ),
        ],
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipItems: (spots) => spots.map((s) {
              final m = months[s.x.toInt()];
              return LineTooltipItem(
                '${m.label}\nفروش: ${PersianFormatters.formatMoney(m.sales)}\nسود: ${PersianFormatters.formatMoney(m.profit)}',
                const TextStyle(color: Colors.white, fontSize: 11),
              );
            }).toList(),
          ),
        ),
      ),
    );
  }

  Widget _buildTopProducts(ShopProvider shop, String c) {
    final top = shop.topProducts(limit: 5);
    if (top.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(20),
        child: Center(
          child: Text(
            'هنوز فروشی ثبت نشده است',
            style: TextStyle(color: AppTheme.textSecondary),
          ),
        ),
      );
    }

    final colors = [
      AppTheme.primary,
      AppTheme.accent,
      AppTheme.success,
      AppTheme.warning,
      AppTheme.danger,
    ];

    final totalRevenue = top.fold(0, (s, e) => s + e.revenue);
    if (totalRevenue <= 0) {
      return const SizedBox();
    }

    return Column(
      children: [
        SizedBox(
          height: 190,
          child: PieChart(
            PieChartData(
              sectionsSpace: 3,
              centerSpaceRadius: 42,
              sections: List.generate(top.length, (i) {
                final e = top[i];
                final pct = (e.revenue / totalRevenue * 100);
                return PieChartSectionData(
                  value: e.revenue.toDouble(),
                  title: '${pct.round()}٪',
                  radius: 52,
                  color: colors[i % colors.length],
                  titleStyle: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                );
              }),
            ),
          ),
        ),
        const SizedBox(height: 10),
        ...top.asMap().entries.map((entry) {
          final i = entry.key;
          final e = entry.value;
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: colors[i % colors.length],
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    e.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
                Text(
                  '${PersianFormatters.formatNumber(e.qty)} عدد • ${PersianFormatters.formatMoney(e.revenue, currency: c)}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _buildPaymentPie(ShopProvider shop, String c) {
    final byMethod = shop.salesByPaymentMethod();
    if (byMethod.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(20),
        child: Center(
          child: Text(
            'هنوز فروشی ثبت نشده است',
            style: TextStyle(color: AppTheme.textSecondary),
          ),
        ),
      );
    }

    final colors = [
      AppTheme.primary,
      AppTheme.accent,
      AppTheme.success,
      AppTheme.warning,
    ];
    final grand = byMethod.fold(0, (s, e) => s + e.total);

    return Column(
      children: [
        SizedBox(
          height: 180,
          child: PieChart(
            PieChartData(
              sectionsSpace: 3,
              centerSpaceRadius: 40,
              sections: List.generate(byMethod.length, (i) {
                final e = byMethod[i];
                final pct = (e.total / grand * 100).round();
                return PieChartSectionData(
                  value: e.total.toDouble(),
                  title: '$pct٪',
                  radius: 50,
                  color: colors[i % colors.length],
                  titleStyle: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                );
              }),
            ),
          ),
        ),
        const SizedBox(height: 10),
        ...byMethod.asMap().entries.map((entry) {
          final i = entry.key;
          final e = entry.value;
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: colors[i % colors.length],
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(child: Text(e.method.label)),
                Text(
                  PersianFormatters.formatMoney(e.total, currency: c),
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _buildReturnsTab(ShopProvider shop, String c) {
    final list = shop.returns;
    if (list.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.undo_outlined,
                size: 52,
                color: AppTheme.textSecondary,
              ),
              SizedBox(height: 12),
              Text(
                'هنوز مرجوعی‌ای ثبت نشده است',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
              ),
              SizedBox(height: 6),
              Text(
                'برای ثبت مرجوعی، از تب «فروش» فاکتور مربوطه را باز کنید و دکمه «ثبت مرجوعی» را بزنید.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppTheme.textSecondary, fontSize: 13),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: shop.refreshAll,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: list.length,
        itemBuilder: (_, i) {
          final ret = list[i];
          return Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: ExpansionTile(
              title: Text(
                'فاکتور ${PersianFormatters.toPersianDigits(ret.invoiceNumber)} • ${PersianFormatters.formatMoney(ret.refundTotal, currency: c)}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                '${JalaliUtils.formatDateTime(ret.returnDate)} • ${ret.customerName}',
                style: const TextStyle(fontSize: 12),
              ),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Divider(),
                      ...ret.items.map(
                        (item) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  '${item.displayTitle} × ${PersianFormatters.formatNumber(item.quantity)}',
                                ),
                              ),
                              Text(
                                PersianFormatters.formatMoney(
                                  item.lineRefund,
                                  currency: c,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (ret.reason.isNotEmpty)
                        Text(
                          'دلیل: ${ret.reason}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Kpi extends StatelessWidget {
  final String title;
  final int value;
  final String currency;
  final IconData icon;
  final Color color;

  const _Kpi({
    required this.title,
    required this.value,
    required this.currency,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Icon(icon, size: 15, color: color),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                PersianFormatters.formatMoney(value, currency: currency),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChartCard extends StatelessWidget {
  final String title;
  final List<({String label, Color color})>? legend;
  final Widget child;

  const _ChartCard({required this.title, required this.child, this.legend});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (legend != null)
                  ...legend!.map((l) => Padding(
                        padding: const EdgeInsets.only(right: 10),
                        child: Row(
                          children: [
                            Container(
                              width: 9,
                              height: 9,
                              decoration: BoxDecoration(
                                color: l.color,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              l.label,
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      )),
              ],
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}
