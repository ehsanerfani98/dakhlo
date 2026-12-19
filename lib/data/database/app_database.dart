import 'dart:convert';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../core/utils/cost_utils.dart';
import '../models/customer.dart';
import '../models/expense.dart';
import '../models/invoice.dart';
import '../models/product.dart';
import '../models/purchase.dart';
import '../models/sales_return.dart';

class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    final dbPath = await getDatabasesPath();
    final path = p.join(dbPath, 'dakhlo_v1.db');
    _db = await openDatabase(
      path,
      version: 2,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
    return _db!;
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE products (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        sku TEXT NOT NULL DEFAULT '',
        variant TEXT NOT NULL DEFAULT '',
        category TEXT NOT NULL DEFAULT 'عمومی',
        buy_price INTEGER NOT NULL DEFAULT 0,
        sell_price INTEGER NOT NULL DEFAULT 0,
        stock INTEGER NOT NULL DEFAULT 0,
        min_stock INTEGER NOT NULL DEFAULT 3,
        image_path TEXT NOT NULL DEFAULT '',
        created_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE customers (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        phone TEXT NOT NULL DEFAULT '',
        note TEXT NOT NULL DEFAULT '',
        debt INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE invoices (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        invoice_number TEXT NOT NULL,
        customer_id INTEGER,
        customer_name TEXT NOT NULL,
        subtotal INTEGER NOT NULL DEFAULT 0,
        discount INTEGER NOT NULL DEFAULT 0,
        shipping_cost INTEGER NOT NULL DEFAULT 0,
        total INTEGER NOT NULL DEFAULT 0,
        total_profit INTEGER NOT NULL DEFAULT 0,
        payment_method TEXT NOT NULL DEFAULT 'pos',
        paid_amount INTEGER NOT NULL DEFAULT 0,
        shipping_status TEXT NOT NULL DEFAULT 'none',
        tracking_code TEXT NOT NULL DEFAULT '',
        note TEXT NOT NULL DEFAULT '',
        created_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE invoice_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        invoice_id INTEGER NOT NULL,
        product_id INTEGER NOT NULL,
        product_name TEXT NOT NULL,
        variant TEXT NOT NULL DEFAULT '',
        quantity INTEGER NOT NULL DEFAULT 1,
        unit_buy_price INTEGER NOT NULL DEFAULT 0,
        unit_sell_price INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE expenses (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        category TEXT NOT NULL DEFAULT 'other',
        amount INTEGER NOT NULL DEFAULT 0,
        note TEXT NOT NULL DEFAULT '',
        created_at INTEGER NOT NULL
      )
    ''');

    await db.execute('CREATE INDEX idx_products_sku ON products(sku)');
    await db.execute('CREATE INDEX idx_invoices_created ON invoices(created_at)');
    await db.execute('CREATE INDEX idx_items_invoice ON invoice_items(invoice_id)');

    await _createV2Tables(db);
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      // ستون تصویر محصول
      final cols = await db.rawQuery('PRAGMA table_info(products)');
      final names = cols.map((c) => c['name'] as String).toList();
      if (!names.contains('image_path')) {
        await db.execute(
          "ALTER TABLE products ADD COLUMN image_path TEXT NOT NULL DEFAULT ''",
        );
      }
      await _createV2Tables(db);
    }
  }

  Future<void> _createV2Tables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS purchases (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        supplier_name TEXT NOT NULL DEFAULT '',
        total INTEGER NOT NULL DEFAULT 0,
        note TEXT NOT NULL DEFAULT '',
        date INTEGER NOT NULL,
        created_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS purchase_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        purchase_id INTEGER NOT NULL,
        product_id INTEGER NOT NULL,
        product_name TEXT NOT NULL,
        variant TEXT NOT NULL DEFAULT '',
        quantity INTEGER NOT NULL DEFAULT 1,
        unit_cost INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS sales_returns (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        invoice_id INTEGER NOT NULL,
        invoice_number TEXT NOT NULL DEFAULT '',
        customer_id INTEGER,
        customer_name TEXT NOT NULL DEFAULT '',
        refund_total INTEGER NOT NULL DEFAULT 0,
        reason TEXT NOT NULL DEFAULT '',
        date INTEGER NOT NULL,
        created_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS sales_return_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        return_id INTEGER NOT NULL,
        invoice_item_id INTEGER NOT NULL,
        product_id INTEGER NOT NULL,
        product_name TEXT NOT NULL,
        variant TEXT NOT NULL DEFAULT '',
        quantity INTEGER NOT NULL DEFAULT 1,
        unit_sell_price INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('CREATE INDEX IF NOT EXISTS idx_purchases_date ON purchases(date)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_pitems_purchase ON purchase_items(purchase_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_returns_invoice ON sales_returns(invoice_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_ritems_return ON sales_return_items(return_id)');
  }

  // ---------------- Products ----------------
  Future<List<Product>> getProducts() async {
    final db = await database;
    final rows = await db.query('products', orderBy: 'created_at DESC');
    return rows.map(Product.fromMap).toList();
  }

  Future<int> insertProduct(Product product) async {
    final db = await database;
    return db.insert('products', product.toMap());
  }

  Future<void> updateProduct(Product product) async {
    final db = await database;
    await db.update(
      'products',
      product.toMap(),
      where: 'id = ?',
      whereArgs: [product.id],
    );
  }

  Future<void> deleteProduct(int id) async {
    final db = await database;
    await db.delete('products', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> adjustStock(int productId, int delta) async {
    final db = await database;
    await db.rawUpdate(
      'UPDATE products SET stock = MAX(0, stock + ?) WHERE id = ?',
      [delta, productId],
    );
  }

  // ---------------- Customers ----------------
  Future<List<Customer>> getCustomers() async {
    final db = await database;
    final rows = await db.query('customers', orderBy: 'debt DESC, name ASC');
    return rows.map(Customer.fromMap).toList();
  }

  Future<int> insertCustomer(Customer customer) async {
    final db = await database;
    return db.insert('customers', customer.toMap());
  }

  Future<void> updateCustomer(Customer customer) async {
    final db = await database;
    await db.update(
      'customers',
      customer.toMap(),
      where: 'id = ?',
      whereArgs: [customer.id],
    );
  }

  Future<void> deleteCustomer(int id) async {
    final db = await database;
    await db.delete('customers', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> settleCustomerDebt(int customerId, int amountPaid) async {
    final db = await database;
    await db.rawUpdate(
      'UPDATE customers SET debt = MAX(0, debt - ?) WHERE id = ?',
      [amountPaid, customerId],
    );
  }

  // ---------------- Invoices (Atomic Transactions) ----------------
  Future<List<Invoice>> getInvoices() async {
    final db = await database;
    final invoiceRows = await db.query('invoices', orderBy: 'created_at DESC');
    final itemRows = await db.query('invoice_items');

    final Map<int, List<InvoiceItem>> itemsByInvoice = {};
    for (final row in itemRows) {
      final item = InvoiceItem.fromMap(row);
      final invId = item.invoiceId;
      if (invId != null) {
        itemsByInvoice.putIfAbsent(invId, () => []).add(item);
      }
    }

    return invoiceRows.map((row) {
      final id = row['id'] as int;
      return Invoice.fromMap(row, items: itemsByInvoice[id] ?? const []);
    }).toList();
  }

  Future<int> createInvoice(Invoice invoice) async {
    final db = await database;
    return db.transaction((txn) async {
      final invoiceId = await txn.insert('invoices', invoice.toMap());

      for (final item in invoice.items) {
        await txn.insert(
          'invoice_items',
          item.copyWith(invoiceId: invoiceId).toMap(),
        );
        await txn.rawUpdate(
          'UPDATE products SET stock = MAX(0, stock - ?) WHERE id = ?',
          [item.quantity, item.productId],
        );
      }

      final unpaid = invoice.remainingDebt;
      if (unpaid > 0 && invoice.customerId != null) {
        await txn.rawUpdate(
          'UPDATE customers SET debt = debt + ? WHERE id = ?',
          [unpaid, invoice.customerId],
        );
      }

      return invoiceId;
    });
  }

  Future<void> updateInvoiceShipping({
    required int invoiceId,
    required ShippingStatus status,
    required String trackingCode,
  }) async {
    final db = await database;
    await db.update(
      'invoices',
      {
        'shipping_status': status.name,
        'tracking_code': trackingCode,
      },
      where: 'id = ?',
      whereArgs: [invoiceId],
    );
  }

  Future<void> deleteInvoice(Invoice invoice) async {
    final db = await database;
    await db.transaction((txn) async {
      // بازگرداندن موجودی انبار
      for (final item in invoice.items) {
        await txn.rawUpdate(
          'UPDATE products SET stock = stock + ? WHERE id = ?',
          [item.quantity, item.productId],
        );
      }
      // کاهش بدهی مشتری در صورت نسیه بودن
      if (invoice.remainingDebt > 0 && invoice.customerId != null) {
        await txn.rawUpdate(
          'UPDATE customers SET debt = MAX(0, debt - ?) WHERE id = ?',
          [invoice.remainingDebt, invoice.customerId],
        );
      }
      await txn.delete(
        'invoice_items',
        where: 'invoice_id = ?',
        whereArgs: [invoice.id],
      );
      await txn.delete(
        'invoices',
        where: 'id = ?',
        whereArgs: [invoice.id],
      );
    });
  }

  // ---------------- Purchases (Atomic Transactions) ----------------
  Future<List<Purchase>> getPurchases() async {
    final db = await database;
    final purchaseRows = await db.query('purchases', orderBy: 'date DESC, id DESC');
    final itemRows = await db.query('purchase_items');

    final Map<int, List<PurchaseItem>> itemsByPurchase = {};
    for (final row in itemRows) {
      final item = PurchaseItem.fromMap(row);
      final pid = item.purchaseId;
      if (pid != null) {
        itemsByPurchase.putIfAbsent(pid, () => []).add(item);
      }
    }

    return purchaseRows.map((row) {
      final id = row['id'] as int;
      return Purchase.fromMap(row, items: itemsByPurchase[id] ?? const []);
    }).toList();
  }

  Future<int> createPurchase(Purchase purchase) async {
    final db = await database;
    return db.transaction((txn) async {
      final purchaseId = await txn.insert('purchases', purchase.toMap());

      for (final item in purchase.items) {
        await txn.insert(
          'purchase_items',
          item.copyWith(purchaseId: purchaseId).toMap(),
        );

        // افزایش موجودی + بهای تمام‌شده میانگین موزون
        final rows = await txn.query(
          'products',
          where: 'id = ?',
          whereArgs: [item.productId],
          limit: 1,
        );
        if (rows.isNotEmpty) {
          final row = rows.first;
          final currentStock = (row['stock'] ?? 0) as int;
          final currentCost = (row['buy_price'] ?? 0) as int;
          final newCost = CostUtils.weightedAverageCost(
            currentStock: currentStock,
            currentUnitCost: currentCost,
            incomingQty: item.quantity,
            incomingUnitCost: item.unitCost,
          );
          await txn.rawUpdate(
            'UPDATE products SET stock = stock + ?, buy_price = ? WHERE id = ?',
            [item.quantity, newCost, item.productId],
          );
        }
      }

      return purchaseId;
    });
  }

  Future<void> deletePurchase(Purchase purchase) async {
    final db = await database;
    await db.transaction((txn) async {
      // کسر مجدد موجودی
      for (final item in purchase.items) {
        await txn.rawUpdate(
          'UPDATE products SET stock = MAX(0, stock - ?) WHERE id = ?',
          [item.quantity, item.productId],
        );
      }
      await txn.delete(
        'purchase_items',
        where: 'purchase_id = ?',
        whereArgs: [purchase.id],
      );
      await txn.delete(
        'purchases',
        where: 'id = ?',
        whereArgs: [purchase.id],
      );
    });
  }

  // ---------------- Sales Returns (Atomic Transactions) ----------------
  Future<List<SalesReturn>> getSalesReturns() async {
    final db = await database;
    final returnRows =
        await db.query('sales_returns', orderBy: 'date DESC, id DESC');
    final itemRows = await db.query('sales_return_items');

    final Map<int, List<SalesReturnItem>> itemsByReturn = {};
    for (final row in itemRows) {
      final item = SalesReturnItem.fromMap(row);
      final rid = item.returnId;
      if (rid != null) {
        itemsByReturn.putIfAbsent(rid, () => []).add(item);
      }
    }

    return returnRows.map((row) {
      final id = row['id'] as int;
      return SalesReturn.fromMap(row, items: itemsByReturn[id] ?? const []);
    }).toList();
  }

  Future<int> registerSalesReturn(SalesReturn salesReturn) async {
    final db = await database;
    return db.transaction((txn) async {
      final returnId = await txn.insert('sales_returns', salesReturn.toMap());

      for (final item in salesReturn.items) {
        await txn.insert(
          'sales_return_items',
          item.copyWith(returnId: returnId).toMap(),
        );
        // بازگشت کالا به انبار
        await txn.rawUpdate(
          'UPDATE products SET stock = stock + ? WHERE id = ?',
          [item.quantity, item.productId],
        );
      }

      // کاهش بدهی مشتری به اندازه مبلغ مرجوعی
      if (salesReturn.customerId != null && salesReturn.refundTotal > 0) {
        await txn.rawUpdate(
          'UPDATE customers SET debt = MAX(0, debt - ?) WHERE id = ?',
          [salesReturn.refundTotal, salesReturn.customerId],
        );
      }

      return returnId;
    });
  }

  // ---------------- Expenses ----------------
  Future<List<Expense>> getExpenses() async {
    final db = await database;
    final rows = await db.query('expenses', orderBy: 'created_at DESC');
    return rows.map(Expense.fromMap).toList();
  }

  Future<int> insertExpense(Expense expense) async {
    final db = await database;
    return db.insert('expenses', expense.toMap());
  }

  Future<void> deleteExpense(int id) async {
    final db = await database;
    await db.delete('expenses', where: 'id = ?', whereArgs: [id]);
  }

  // ---------------- JSON Backup & Restore ----------------
  Future<String> exportBackupJson() async {
    final db = await database;
    final backup = {
      'version': 2,
      'exported_at': DateTime.now().toIso8601String(),
      'products': await db.query('products'),
      'customers': await db.query('customers'),
      'invoices': await db.query('invoices'),
      'invoice_items': await db.query('invoice_items'),
      'expenses': await db.query('expenses'),
      'purchases': await db.query('purchases'),
      'purchase_items': await db.query('purchase_items'),
      'sales_returns': await db.query('sales_returns'),
      'sales_return_items': await db.query('sales_return_items'),
    };
    return const JsonEncoder.withIndent('  ').convert(backup);
  }

  Future<void> importBackupJson(String jsonString) async {
    final decoded = jsonDecode(jsonString) as Map<String, dynamic>;
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('sales_return_items');
      await txn.delete('sales_returns');
      await txn.delete('purchase_items');
      await txn.delete('purchases');
      await txn.delete('invoice_items');
      await txn.delete('invoices');
      await txn.delete('expenses');
      await txn.delete('customers');
      await txn.delete('products');

      for (final table in [
        'products',
        'customers',
        'invoices',
        'invoice_items',
        'expenses',
        'purchases',
        'purchase_items',
        'sales_returns',
        'sales_return_items',
      ]) {
        final list = (decoded[table] as List<dynamic>?) ?? [];
        for (final row in list) {
          await txn.insert(table, Map<String, dynamic>.from(row as Map));
        }
      }
    });
  }
}
