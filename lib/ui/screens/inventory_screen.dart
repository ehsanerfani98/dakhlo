import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/persian_formatters.dart';
import '../../data/models/product.dart';
import '../../providers/shop_provider.dart';
import '../widgets/product_form_sheet.dart';
import 'barcode_scanner_screen.dart';

class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  String _query = '';
  bool _onlyLowStock = false;

  /// اسکن بارکد: اگر کالا بود → جستجو، اگر نبود → پیشنهاد ثبت کالای جدید
  Future<void> _scanAndSearch() async {
    final code = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const BarcodeScannerScreen()),
    );
    if (code == null || !mounted) return;
    final shop = context.read<ShopProvider>();
    final found = shop.findProductBySku(code);
    if (found != null) {
      setState(() => _query = code);
      return;
    }
    final create = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('کالا یافت نشد'),
        content: Text(
          'کالایی با بارکد $code در انبار نیست.\nمی‌خواهید همین حالا با این بارکد ثبتش کنید؟',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('نه'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('ثبت کالای جدید'),
          ),
        ],
      ),
    );
    if (create == true && mounted) {
      await showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        builder: (_) => ProductFormSheet(initialSku: code),
      );
    }
  }

  void _openProductForm([Product? product]) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => ProductFormSheet(existing: product),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shop = context.watch<ShopProvider>();
    final c = shop.settings.currency;

    final filtered = shop.products.where((p) {
      if (_onlyLowStock && !p.isLowStock) return false;
      if (_query.trim().isEmpty) return true;
      final q = _query.trim().toLowerCase();
      return p.name.toLowerCase().contains(q) ||
          p.sku.toLowerCase().contains(q) ||
          p.variant.toLowerCase().contains(q) ||
          p.category.toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('انبار کالاها'),
        actions: [
          IconButton(
            tooltip: 'اسکن بارکد (جستجو / افزودن)',
            icon: const Icon(Icons.qr_code_scanner),
            onPressed: _scanAndSearch,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openProductForm(),
        icon: const Icon(Icons.add),
        label: const Text('کالای جدید'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: Column(
              children: [
                TextField(
                  decoration: InputDecoration(
                    hintText: 'جستجو بر اساس نام، کد فنی، سایز یا رنگ...',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _query.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () => setState(() => _query = ''),
                          )
                        : null,
                  ),
                  onChanged: (v) => setState(() => _query = v),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    FilterChip(
                      label: const Text('فقط کم‌موجودها'),
                      selected: _onlyLowStock,
                      onSelected: (v) => setState(() => _onlyLowStock = v),
                    ),
                    const Spacer(),
                    Text(
                      '${PersianFormatters.formatNumber(filtered.length)} کالا',
                      style: const TextStyle(
                        color: AppTheme.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: filtered.isEmpty
                ? const Center(
                    child: Text(
                      'کالایی یافت نشد. با دکمه «کالای جدید» شروع کنید.',
                      style: TextStyle(color: AppTheme.textSecondary),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 90),
                    itemCount: filtered.length,
                    itemBuilder: (_, i) {
                      final p = filtered[i];
                      final badgeColor = p.isOutOfStock
                          ? AppTheme.danger
                          : (p.isLowStock ? AppTheme.warning : AppTheme.success);

                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: Container(
                                      width: 52,
                                      height: 52,
                                      color: AppTheme.background,
                                      child: p.imagePath.isNotEmpty
                                          ? Image.file(
                                              File(p.imagePath),
                                              fit: BoxFit.cover,
                                              errorBuilder: (_, __, ___) =>
                                                  const Icon(
                                                Icons.storefront_outlined,
                                                color: AppTheme.textSecondary,
                                              ),
                                            )
                                          : const Icon(
                                              Icons.storefront_outlined,
                                              color: AppTheme.textSecondary,
                                            ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          p.displayTitle,
                                          style: const TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        if (p.sku.isNotEmpty ||
                                            p.category.isNotEmpty)
                                          Text(
                                            [
                                              if (p.category.isNotEmpty)
                                                p.category,
                                              if (p.sku.isNotEmpty)
                                                'کد: ${p.sku}',
                                            ].join(' • '),
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: AppTheme.textSecondary,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  PopupMenuButton<String>(
                                    onSelected: (action) async {
                                      if (action == 'edit') {
                                        _openProductForm(p);
                                      } else if (action == 'delete' &&
                                          p.id != null) {
                                        await shop.deleteProduct(p.id!);
                                      }
                                    },
                                    itemBuilder: (_) => const [
                                      PopupMenuItem(
                                        value: 'edit',
                                        child: Text('ویرایش'),
                                      ),
                                      PopupMenuItem(
                                        value: 'delete',
                                        child: Text(
                                          'حذف',
                                          style: TextStyle(
                                              color: AppTheme.danger),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'فروش: ${PersianFormatters.formatMoney(p.sellPrice, currency: c)}',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            color: AppTheme.primary,
                                          ),
                                        ),
                                        Text(
                                          'سود هر عدد: ${PersianFormatters.formatMoney(p.unitProfit, currency: c)}',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: AppTheme.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  // کنترل سریع موجودی
                                  Container(
                                    decoration: BoxDecoration(
                                      color: badgeColor.withAlpha(22),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        IconButton(
                                          visualDensity: VisualDensity.compact,
                                          icon:
                                              const Icon(Icons.remove, size: 18),
                                          onPressed: p.id != null && p.stock > 0
                                              ? () => shop.adjustStock(p.id!, -1)
                                              : null,
                                        ),
                                        Text(
                                          PersianFormatters.formatNumber(
                                              p.stock),
                                          style: TextStyle(
                                            fontWeight: FontWeight.w800,
                                            color: badgeColor,
                                          ),
                                        ),
                                        IconButton(
                                          visualDensity: VisualDensity.compact,
                                          icon: const Icon(Icons.add, size: 18),
                                          onPressed: p.id != null
                                              ? () => shop.adjustStock(p.id!, 1)
                                              : null,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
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
    );
  }
}
