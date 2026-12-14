import 'package:intl/intl.dart';

/// Formats ISO 4217 amounts using the currency's CLDR minor-unit precision.
/// The ISO code is retained in the output so users can distinguish currencies
/// that share a display symbol (for example USD, CAD and AUD).
String formatCurrencyAmount(
  num amount,
  String currency, {
  String? locale,
}) {
  final code = currency.trim().toUpperCase();
  if (!RegExp(r'^[A-Z]{3}$').hasMatch(code)) {
    return '$currency $amount'.trim();
  }

  try {
    return NumberFormat.currency(
      locale: locale,
      name: code,
      symbol: '$code ',
    ).format(amount);
  } on ArgumentError {
    // Unknown / newly introduced codes remain readable without silently
    // rounding them to an assumed two-decimal currency.
    return '$code $amount';
  }
}
