import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/utils/jalali_utils.dart';
import '../core/utils/persian_formatters.dart';
import '../data/database/app_database.dart';
import '../data/models/customer.dart';
import '../data/models/expense.dart';
import '../data/models/invoice.dart';
import '../data/models/product.dart';
import '../data/models/shop_settings.dart';

class ShopProvider extends ChangeNotifier {
  final AppDatabase _db = AppDatabase.instance;

  bool isLoading = true;
  List<Product> products = [];
  List<Customer> customers = [];
  List<Invoice> invoices = [];
  List<Expense> expenses = [];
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
