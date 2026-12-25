import 'dart:math' as math;

import 'package:intl/intl.dart';

String moneyMinor(int amount, String currency) {
  final format = NumberFormat.currency(
    locale: 'vi',
    name: currency,
    symbol: currency == 'VND' ? '₫' : currency,
  );
  return format.format(amount / math.pow(10, format.decimalDigits ?? 2));
}
