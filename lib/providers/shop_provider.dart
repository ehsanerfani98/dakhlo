import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shamsi_date/shamsi_date.dart';

import '../core/utils/jalali_utils.dart';
import '../core/utils/persian_formatters.dart';
import '../data/database/app_database.dart';
import '../data/models/customer.dart';
import '../data/models/expense.dart';
import '../data/models/invoice.dart';
import '../data/models/product.dart';
import '../data/models/purchase.dart';
import '../data/models/sales_return.dart';
import '../data/models/shop_settings.dart';

class ShopProvider extends ChangeNotifier {
  final AppDatabase _db = AppDatabase.instance;

  bool isLoading = true;
  List<Product> products = [];
  List<Customer> customers = [];
  List<Invoice> invoices = [];
  List<Expense> expenses = [];
  List<Purchase> purchases = [];
  List<SalesReturn> returns = [];
  ShopSettings settings = const ShopSettings();

  Future<void> initialize() async {
    isLoading = true;
    notifyListeners();
    await _loadSettings();
    await refreshAll();
    isLoading = false;
    notifyListeners();
  }

  Future<void> refreshAll() async {
    products = await _db.getProducts();
    customers = await _db.getCustomers();
    invoices = await _db.getInvoices();
    expenses = await _db.getExpenses();
    purchases = await _db.getPurchases();
    returns = await _db.getSalesReturns();
    notifyListeners();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    settings = ShopSettings(
      shopName: prefs.getString('shop_name') ?? 'فروشگاه من',
      phone: prefs.getString('shop_phone') ?? '',
      cardNumber: prefs.getString('shop_card') ?? '',
      currency: prefs.getString('shop_currency') ?? 'تومان',
      businessType: BusinessType.fromName(prefs.getString('business_type')),
    );
  }

  Future<void> saveSettings(ShopSettings updated) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('shop_name', updated.shopName);
    await prefs.setString('shop_phone', updated.phone);
    await prefs.setString('shop_card', updated.cardNumber);
    await prefs.setString('shop_currency', updated.currency);
    await prefs.setString('business_type', updated.businessType.name);
    settings = updated;
    notifyListeners();
  }

  // ---------------- KPIs ----------------
  int get todaySales {
    final now = DateTime.now();
    return invoices
        .where((inv) => JalaliUtils.isSameJalaliDay(inv.createdDate, now))
        .fold(0, (sum, inv) => sum + inv.total);
  }

  int get todayGrossProfit {
    final now = DateTime.now();
    return invoices
        .where((inv) => JalaliUtils.isSameJalaliDay(inv.createdDate, now))
        .fold(0, (sum, inv) => sum + inv.totalProfit);
  }

  int get todayExpenses {
    final now = DateTime.now();
    return expenses
        .where((exp) => JalaliUtils.isSameJalaliDay(exp.createdDate, now))
        .fold(0, (sum, exp) => sum + exp.amount);
  }

  int get monthSales {
    final now = DateTime.now();
    return invoices
        .where((inv) => JalaliUtils.isSameJalaliMonth(inv.createdDate, now))
        .fold(0, (sum, inv) => sum + inv.total);
  }

  int get monthGrossProfit {
    final now = DateTime.now();
    return invoices
        .where((inv) => JalaliUtils.isSameJalaliMonth(inv.createdDate, now))
        .fold(0, (sum, inv) => sum + inv.totalProfit);
  }

  int get monthExpenses {
    final now = DateTime.now();
    return expenses
        .where((exp) => JalaliUtils.isSameJalaliMonth(exp.createdDate, now))
        .fold(0, (sum, exp) => sum + exp.amount);
  }

  int get monthPurchases {
    final now = DateTime.now();
    return purchases
        .where((p) => JalaliUtils.isSameJalaliMonth(p.purchaseDate, now))
        .fold(0, (sum, p) => sum + p.total);
  }

  int get monthReturnsTotal {
    final now = DateTime.now();
    return returns
        .where((r) => JalaliUtils.isSameJalaliMonth(r.returnDate, now))
        .fold(0, (sum, r) => sum + r.refundTotal);
  }

  int get monthNetProfit => monthGrossProfit - monthExpenses;

  int get totalCustomerDebt => customers.fold(0, (sum, c) => sum + c.debt);

  List<Product> get lowStockProducts =>
      products.where((p) => p.isLowStock).toList();

  int get totalInventoryValue =>
      products.fold(0, (sum, p) => sum + (p.buyPrice * p.stock));

  // ---------------- CRUD Actions ----------------
  Future<void> addOrUpdateProduct(Product product) async {
    if (product.id == null) {
      await _db.insertProduct(product);
    } else {
      await _db.updateProduct(product);
    }
    await refreshAll();
  }

  Future<void> deleteProduct(int id) async {
    await _db.deleteProduct(id);
    await refreshAll();
  }

  Future<void> adjustStock(int productId, int delta) async {
    await _db.adjustStock(productId, delta);
    await refreshAll();
  }

  Product? findProductBySku(String code) {
    final normalized = code.trim().toLowerCase();
    for (final p in products) {
      if (p.sku.trim().toLowerCase() == normalized) {
        return p;
      }
    }
    return null;
  }

  /// ذخیره تصویر محصول در پوشه اختصاصی برنامه و برگرداندن مسیر نهایی
  Future<String> saveProductImage(File source) async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'product_images'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final fileName = 'img_${DateTime.now().millisecondsSinceEpoch}.jpg';
    final saved = await source.copy(p.join(dir.path, fileName));
    return saved.path;
  }

  Future<void> deleteProductImage(String? imagePath) async {
    if (imagePath == null || imagePath.isEmpty) return;
    try {
      final file = File(imagePath);
      if (await file.exists()) await file.delete();
    } catch (_) {
      // حذف فایل اختیاری است
    }
  }

  Future<int> addOrUpdateCustomer(Customer customer) async {
    int id;
    if (customer.id == null) {
      id = await _db.insertCustomer(customer);
    } else {
      await _db.updateCustomer(customer);
      id = customer.id!;
    }
    await refreshAll();
    return id;
  }

  Future<void> deleteCustomer(int id) async {
    await _db.deleteCustomer(id);
    await refreshAll();
  }

  Future<void> settleDebt(int customerId, int amount) async {
    await _db.settleCustomerDebt(customerId, amount);
    await refreshAll();
  }

  Future<Invoice> createInvoice({
    required List<InvoiceItem> items,
    Customer? customer,
    int discount = 0,
    int shippingCost = 0,
    required PaymentMethod paymentMethod,
    int? customPaidAmount,
    ShippingStatus shippingStatus = ShippingStatus.none,
    String trackingCode = '',
    String note = '',
  }) async {
    final subtotal = items.fold(0, (s, i) => s + i.lineTotal);
    final rawProfit = items.fold(0, (s, i) => s + i.lineProfit);
    final total = (subtotal - discount + shippingCost).clamp(0, 1 << 60);
    final totalProfit = rawProfit - discount;

    final int paidAmount;
    if (customPaidAmount != null) {
      paidAmount = customPaidAmount.clamp(0, total);
    } else if (paymentMethod == PaymentMethod.credit) {
      paidAmount = 0;
    } else {
      paidAmount = total;
    }

    final now = DateTime.now();
    final number =
        'F-${(now.millisecondsSinceEpoch % 1000000).toString().padLeft(6, '0')}';

    final invoice = Invoice(
      invoiceNumber: number,
      customerId: customer?.id,
      customerName: customer?.name ?? 'مشتری حضوری',
      subtotal: subtotal,
      discount: discount,
      shippingCost: shippingCost,
      total: total,
      totalProfit: totalProfit,
      paymentMethod: paymentMethod,
      paidAmount: paidAmount,
      shippingStatus: shippingStatus,
      trackingCode: trackingCode,
      note: note,
      createdAt: now.millisecondsSinceEpoch,
      items: items,
    );

    final id = await _db.createInvoice(invoice);
    await refreshAll();
    return invoices.firstWhere((e) => e.id == id, orElse: () => invoice);
  }

  Future<void> updateInvoiceShipping(
    int invoiceId,
    ShippingStatus status,
    String trackingCode,
  ) async {
    await _db.updateInvoiceShipping(
      invoiceId: invoiceId,
      status: status,
      trackingCode: trackingCode,
    );
    await refreshAll();
  }

  Future<void> deleteInvoice(Invoice invoice) async {
    await _db.deleteInvoice(invoice);
    await refreshAll();
  }

  // ---------------- Purchases ----------------
  Future<Purchase> createPurchase({
    required List<PurchaseItem> items,
    String supplierName = '',
    String note = '',
    required DateTime date,
  }) async {
    final total = items.fold(0, (s, i) => s + i.lineCost);
    final purchase = Purchase(
      supplierName: supplierName.trim(),
      total: total,
      note: note.trim(),
      date: date.millisecondsSinceEpoch,
      createdAt: DateTime.now().millisecondsSinceEpoch,
      items: items,
    );
    final id = await _db.createPurchase(purchase);
    await refreshAll();
    return purchases.firstWhere((e) => e.id == id, orElse: () => purchase);
  }

  Future<void> deletePurchase(Purchase purchase) async {
    await _db.deletePurchase(purchase);
    await refreshAll();
  }

  // ---------------- Sales Returns ----------------
  Future<SalesReturn> registerSalesReturn({
    required Invoice invoice,
    required Map<int, int> returnedQtyByItemId,
    String reason = '',
  }) async {
    final items = <SalesReturnItem>[];
    for (final item in invoice.items) {
      final itemId = item.id;
      if (itemId == null) continue;
      final qty = (returnedQtyByItemId[itemId] ?? 0)
          .clamp(0, item.quantity)
          .toInt();
      if (qty <= 0) continue;
      items.add(SalesReturnItem(
        invoiceItemId: itemId,
        productId: item.productId,
        productName: item.productName,
        variant: item.variant,
        quantity: qty,
        unitSellPrice: item.unitSellPrice,
      ));
    }

    if (items.isEmpty) {
      throw ArgumentError('هیچ تعدادی برای مرجوعی انتخاب نشده است');
    }

    final now = DateTime.now();
    final ret = SalesReturn(
      invoiceId: invoice.id!,
      invoiceNumber: invoice.invoiceNumber,
      customerId: invoice.customerId,
      customerName: invoice.customerName,
      refundTotal: items.fold(0, (s, i) => s + i.lineRefund),
      reason: reason.trim(),
      date: now.millisecondsSinceEpoch,
      createdAt: now.millisecondsSinceEpoch,
      items: items,
    );

    final id = await _db.registerSalesReturn(ret);
    await refreshAll();
    return returns.firstWhere((e) => e.id == id, orElse: () => ret);
  }

  /// مجموع تعداد مرجوع‌شده هر ردیف فاکتور (کلید = invoiceItemId)
  Map<int, int> returnedQtyForInvoice(int invoiceId) {
    final map = <int, int>{};
    for (final ret in returns.where((r) => r.invoiceId == invoiceId)) {
      for (final item in ret.items) {
        map[item.invoiceItemId] =
            (map[item.invoiceItemId] ?? 0) + item.quantity;
      }
    }
    return map;
  }

  int returnedTotalForInvoice(int invoiceId) =>
      returns
          .where((r) => r.invoiceId == invoiceId)
          .fold(0, (s, r) => s + r.refundTotal);

  Future<void> addExpense(Expense expense) async {
    await _db.insertExpense(expense);
    await refreshAll();
  }

  Future<void> deleteExpense(int id) async {
    await _db.deleteExpense(id);
    await refreshAll();
  }

  Future<String> exportBackupJson() => _db.exportBackupJson();

  Future<void> importBackupJson(String raw) async {
    await _db.importBackupJson(raw);
    await refreshAll();
  }

  // ---------------- Report Aggregations ----------------
  /// فروش و سود روزانه N روز اخیر (شامل امروز)
  List<({DateTime day, int sales, int profit})> salesProfitByDay(int days) {
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final result = <({DateTime day, int sales, int profit})>[];
    for (var i = days - 1; i >= 0; i--) {
      final day = todayStart.subtract(Duration(days: i));
      final next = day.add(const Duration(days: 1));
      final inDay = invoices.where(
        (inv) =>
            !inv.createdDate.isBefore(day) && inv.createdDate.isBefore(next),
      );
      result.add((
        day: day,
        sales: inDay.fold(0, (s, inv) => s + inv.total),
        profit: inDay.fold(0, (s, inv) => s + inv.totalProfit),
      ));
    }
    return result;
  }

  /// مجموع فروش، سود و هزینه در N ماه شمسی اخیر (ماه جاری + ماه‌های قبل)
  List<({String label, int sales, int profit, int expenses})>
      monthlyTotals(int months) {
    final today = Jalali.now();
    final result =
        <({String label, int sales, int profit, int expenses})>[];
    for (var i = months - 1; i >= 0; i--) {
      var y = today.year;
      var m = today.month - i;
      while (m < 1) {
        m += 12;
        y -= 1;
      }
      final jMonth = Jalali(y, m, 1);
      final startG = jMonth.toDateTime();
      final endG = Jalali(y, m, jMonth.monthLength)
          .toDateTime()
          .add(const Duration(days: 1));

      final inMonth = invoices.where(
        (inv) =>
            !inv.createdDate.isBefore(startG) && inv.createdDate.isBefore(endG),
      );
      final exps = expenses.where(
        (exp) =>
            !exp.createdDate.isBefore(startG) && exp.createdDate.isBefore(endG),
      );

      result.add((
        label: jMonth.formatter.mN,
        sales: inMonth.fold(0, (s, inv) => s + inv.total),
        profit: inMonth.fold(0, (s, inv) => s + inv.totalProfit),
        expenses: exps.fold(0, (s, e) => s + e.amount),
      ));
    }
    return result;
  }

  /// پرفروش‌ترین کالاها بر اساس درآمد
  List<({String name, int qty, int revenue})> topProducts({int limit = 5}) {
    final Map<int, ({String name, int qty, int revenue})> agg = {};
    for (final inv in invoices) {
      for (final item in inv.items) {
        final cur = agg[item.productId] ??
            (name: item.displayTitle, qty: 0, revenue: 0);
        agg[item.productId] = (
          name: cur.name,
          qty: cur.qty + item.quantity,
          revenue: cur.revenue + item.lineTotal,
        );
      }
    }
    final list = agg.values.toList()
      ..sort((a, b) => b.revenue.compareTo(a.revenue));
    return list.take(limit).toList();
  }

  /// جمع فروش به تفکیک روش پرداخت
  List<({PaymentMethod method, int total})> salesByPaymentMethod() {
    return PaymentMethod.values
        .map((m) => (
              method: m,
              total: invoices
                  .where((i) => i.paymentMethod == m)
                  .fold(0, (s, i) => s + i.total),
            ))
        .where((e) => e.total > 0)
        .toList();
  }

  /// تولید متن شیک فاکتور برای ارسال سریع در واتساپ، تلگرام، ایتا یا روبیکا
  String buildShareableInvoiceText(Invoice inv) {
    final c = settings.currency;
    final buf = StringBuffer();
    buf.writeln('🧾 فاکتور فروش ${settings.shopName}');
    buf.writeln('شماره فاکتور: ${PersianFormatters.toPersianDigits(inv.invoiceNumber)}');
    buf.writeln('تاریخ: ${JalaliUtils.formatDateTime(inv.createdDate)}');
    buf.writeln('مشتری: ${inv.customerName}');
    buf.writeln('──────────────────');
    for (final item in inv.items) {
      buf.writeln(
        '• ${item.displayTitle} × ${PersianFormatters.formatNumber(item.quantity)} = ${PersianFormatters.formatMoney(item.lineTotal, currency: c)}',
      );
    }
    buf.writeln('──────────────────');
    if (inv.discount > 0) {
      buf.writeln('تخفیف: ${PersianFormatters.formatMoney(inv.discount, currency: c)}');
    }
    if (inv.shippingCost > 0) {
      buf.writeln('هزینه ارسال: ${PersianFormatters.formatMoney(inv.shippingCost, currency: c)}');
    }
    buf.writeln('💰 جمع کل: ${PersianFormatters.formatMoney(inv.total, currency: c)}');
    buf.writeln('روش پرداخت: ${inv.paymentMethod.label}');
    if (inv.remainingDebt > 0) {
      buf.writeln(
        'مانده بدهی: ${PersianFormatters.formatMoney(inv.remainingDebt, currency: c)}',
      );
    }
    if (inv.trackingCode.trim().isNotEmpty) {
      buf.writeln('کد رهگیری ارسال: ${inv.trackingCode}');
    }
    if (settings.cardNumber.trim().isNotEmpty) {
      buf.writeln('شماره کارت: ${settings.cardNumber}');
    }
    if (settings.phone.trim().isNotEmpty) {
      buf.writeln('تماس: ${settings.phone}');
    }
    buf.writeln('با سپاس از خرید شما 🌹');
    return buf.toString();
  }
}
