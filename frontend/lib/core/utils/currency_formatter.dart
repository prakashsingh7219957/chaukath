import 'package:intl/intl.dart';

/// Indian Rupee (INR) formatting helpers for prices and project budgets.
abstract final class CurrencyFormatter {
  static final NumberFormat _inr = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 0,
  );

  static String format(num amount) => _inr.format(amount.round());

  static String formatCompactRange(num minAmount, num maxAmount) {
    return '${_toIndianShort(minAmount)} – ${_toIndianShort(maxAmount)} est.';
  }

  static String _toIndianShort(num value) {
    if (value >= 100000) {
      final lakhs = value / 100000;
      final formatted = lakhs % 1 == 0
          ? lakhs.toStringAsFixed(0)
          : lakhs.toStringAsFixed(1);
      return '₹${formatted}L';
    }
    if (value >= 1000) {
      final k = value / 1000;
      return '₹${k.toStringAsFixed(0)}K';
    }
    return format(value);
  }
}
