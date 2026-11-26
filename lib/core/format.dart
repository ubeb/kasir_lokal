import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

final NumberFormat _thousands = NumberFormat.decimalPattern('id_ID');

/// "Rp 18.000"
String rupiah(num value) {
  final v = value.round();
  return v < 0 ? '-Rp ${_thousands.format(-v)}' : 'Rp ${_thousands.format(v)}';
}

/// "18.000"
String thousands(num value) => _thousands.format(value.round());

/// Reads "18.000" / "Rp 18.000" back to 18000.
int parseAmount(String text) => int.tryParse(text.replaceAll(RegExp(r'\D'), '')) ?? 0;

String hhmm(DateTime d) => DateFormat('HH:mm').format(d);
String dateShort(DateTime d) => DateFormat('d MMM yyyy', 'id_ID').format(d);
String dateTime(DateTime d) => DateFormat('d MMM yyyy, HH:mm', 'id_ID').format(d);

/// Formats typing into "1.250.000" while keeping only digits.
class ThousandsFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    var digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return const TextEditingValue();
    if (digits.length > 12) digits = digits.substring(0, 12);
    final text = thousands(int.parse(digits));
    return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
  }
}

/// Initials for product tiles: "Nasi Goreng" -> "NG".
String initials(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  return parts.take(2).map((w) => String.fromCharCode(w.runes.first).toUpperCase()).join();
}
