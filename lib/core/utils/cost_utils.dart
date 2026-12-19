/// محاسبات بهای تمام‌شده (خالص از UI، قابل تست)
class CostUtils {
  /// میانگین موزون بهای تمام‌شده پس از رسیدن خرید جدید
  ///
  /// اگر موجودی فعلی صفر یا منفی باشد، بهای تمام‌شده برابر قیمت خرید جدید است.
  static int weightedAverageCost({
    required int currentStock,
    required int currentUnitCost,
    required int incomingQty,
    required int incomingUnitCost,
  }) {
    if (incomingQty <= 0) return currentUnitCost;
    if (currentStock <= 0) return incomingUnitCost;
    final totalQty = currentStock + incomingQty;
    if (totalQty <= 0) return incomingUnitCost;
    final totalValue =
        currentStock * currentUnitCost + incomingQty * incomingUnitCost;
    return (totalValue / totalQty).round();
  }
}
