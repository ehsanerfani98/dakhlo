import 'package:flutter_test/flutter_test.dart';
import 'package:hesabinoo/core/utils/cost_utils.dart';

void main() {
  group('CostUtils.weightedAverageCost', () {
    test('انبار خالی: بهای تمام‌شده برابر قیمت خرید جدید است', () {
      expect(
        CostUtils.weightedAverageCost(
          currentStock: 0,
          currentUnitCost: 0,
          incomingQty: 5,
          incomingUnitCost: 120000,
        ),
        120000,
      );
    });

    test('میانگین موزون ساده', () {
      // 10 عدد × 200 + 10 عدد × 100 = 3000 / 20 = 150
      expect(
        CostUtils.weightedAverageCost(
          currentStock: 10,
          currentUnitCost: 200,
          incomingQty: 10,
          incomingUnitCost: 100,
        ),
        150,
      );
    });

    test('موجودی کم، وزن بیشتر خرید جدید', () {
      // 1 عدد × 300 + 9 عدد × 100 = 1200 / 10 = 120
      expect(
        CostUtils.weightedAverageCost(
          currentStock: 1,
          currentUnitCost: 300,
          incomingQty: 9,
          incomingUnitCost: 100,
        ),
        120,
      );
    });

    test('موجودی منفی مثل صفر رفتار می‌شود', () {
      expect(
        CostUtils.weightedAverageCost(
          currentStock: -3,
          currentUnitCost: 500,
          incomingQty: 4,
          incomingUnitCost: 250,
        ),
        250,
      );
    });

    test('تعداد خرید صفر: بهای قبلی حفظ می‌شود', () {
      expect(
        CostUtils.weightedAverageCost(
          currentStock: 7,
          currentUnitCost: 330,
          incomingQty: 0,
          incomingUnitCost: 999,
        ),
        330,
      );
    });

    test('رند کردن به عدد صحیح', () {
      // (3*100 + 1*51) / 4 = 351 / 4 = 87.75 → 88
      expect(
        CostUtils.weightedAverageCost(
          currentStock: 3,
          currentUnitCost: 100,
          incomingQty: 1,
          incomingUnitCost: 51,
        ),
        88,
      );
    });
  });
}
