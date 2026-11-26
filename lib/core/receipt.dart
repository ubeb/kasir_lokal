import '../data/models.dart';
import 'format.dart';

/// Plain-text receipt, 32 characters wide (58 mm thermal paper).
/// The same text can be sent to an ESC/POS printer later.
String buildReceiptText(Sale sale, Outlet outlet, {String? cashierName, int width = 32}) {
  final b = StringBuffer();
  final line = '-' * width;

  String center(String s) {
    if (s.length >= width) return s;
    final pad = (width - s.length) ~/ 2;
    return '${' ' * pad}$s';
  }

  String lr(String left, String right) {
    final space = width - left.length - right.length;
    if (space < 1) return '$left\n${right.padLeft(width)}';
    return '$left${' ' * space}$right';
  }

  b.writeln(center(outlet.name.toUpperCase()));
  if (outlet.address.isNotEmpty) b.writeln(center(outlet.address));
  b.writeln(line);
  b.writeln(sale.no);
  b.writeln(lr(dateTime(sale.createdAt), cashierName ?? ''));
  b.writeln(line);
  for (final i in sale.items) {
    b.writeln(i.name);
    b.writeln(lr('  ${i.qty} x ${thousands(i.price)}', thousands(i.subtotal)));
  }
  b.writeln(line);
  b.writeln(lr('TOTAL', rupiah(sale.total)));
  b.writeln(lr(sale.method == PayMethod.kasbon ? 'KASBON' : 'BAYAR (${sale.method.label})', rupiah(sale.paid)));
  if (sale.method == PayMethod.tunai) b.writeln(lr('KEMBALI', rupiah(sale.change)));
  if (sale.customerName != null && sale.customerName!.isNotEmpty) {
    b.writeln(lr('Pelanggan', sale.customerName!));
  }
  b.writeln(line);
  if (outlet.receiptFooter.isNotEmpty) b.writeln(center(outlet.receiptFooter));
  return b.toString().trimRight();
}
