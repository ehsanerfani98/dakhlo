import 'package:hesabinoo/core/utils/persian_formatters.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Formats numbers with Persian digits and 3-digit separators', () {
    expect(PersianFormatters.formatNumber(1250000), '۱,۲۵۰,۰۰۰');
    expect(PersianFormatters.formatMoney(50000), '۵۰,۰۰۰ تومان');
  });

  test('Parses Persian and formatted numbers back to int', () {
    expect(PersianFormatters.parseInt('۱,۲۵۰,۰۰۰'), 1250000);
    expect(PersianFormatters.parseInt('45,000'), 45000);
  });
}
