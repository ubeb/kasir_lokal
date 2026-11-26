import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../app.dart';
import '../../core/format.dart';
import '../../core/layout.dart';
import '../../core/receipt.dart';
import '../../data/models.dart';
import '../../data/repo.dart';
import '../../state/app_state.dart';
import '../widgets/common.dart';

Future<void> startPayment(BuildContext context) async {
  if (context.read<AppState>().cartCount == 0) return;
  final sale = await showAdaptiveSheet<Sale>(context, builder: (_) => const PaymentForm());
  if (sale != null && context.mounted) {
    await showAdaptiveSheet<void>(context, maxWidth: 440, builder: (_) => ReceiptView(sale: sale));
  }
}

class PaymentForm extends StatefulWidget {
  const PaymentForm({super.key});

  @override
  State<PaymentForm> createState() => _PaymentFormState();
}

class _PaymentFormState extends State<PaymentForm> {
  PayMethod _method = PayMethod.tunai;
  final _cash = TextEditingController();
  final _name = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _cash.dispose();
    _name.dispose();
    super.dispose();
  }

  int get _cashValue => parseAmount(_cash.text);

  static int _roundUp(int v, int step) => ((v + step - 1) ~/ step) * step;

  Future<void> _confirm(int total) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final sale = await context.read<AppState>().checkout(
            method: _method,
            paid: _method == PayMethod.tunai ? _cashValue : total,
            customerName: _method == PayMethod.kasbon ? _name.text : null,
          );
      if (mounted) Navigator.pop(context, sale);
    } on UserError catch (e) {
      setState(() {
        _busy = false;
        _error = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    final total = st.cartTotal;
    final t = Theme.of(context).textTheme;
    final suggestions = <int>{
      total,
      _roundUp(total, 5000),
      _roundUp(total, 10000),
      _roundUp(total, 50000),
      _roundUp(total, 100000),
    }.toList()
      ..sort();
    final enough = _cashValue >= total;
    final valid = switch (_method) {
      PayMethod.tunai => enough,
      PayMethod.qris => true,
      PayMethod.kasbon => _name.text.trim().isNotEmpty,
    };

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader('Pembayaran',
              trailing: Text(rupiah(total), style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800))),
          const SizedBox(height: 16),
          SegmentedButton<PayMethod>(
            showSelectedIcon: false,
            segments: [
              for (final (m, icon) in const [
                (PayMethod.tunai, Icons.payments_outlined),
                (PayMethod.qris, Icons.qr_code_2),
                (PayMethod.kasbon, Icons.receipt_long_outlined),
              ])
                ButtonSegment(
                  value: m,
                  label: Text(m.label),
                  icon: context.isCompact ? null : Icon(icon),
                ),
            ],
            selected: {_method},
            onSelectionChanged: (s) => setState(() => _method = s.first),
          ),
          const SizedBox(height: 16),
          if (_method == PayMethod.tunai) ...[
            TextField(
              controller: _cash,
              autofocus: !context.isCompact,
              keyboardType: TextInputType.number,
              inputFormatters: [ThousandsFormatter()],
              style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
              decoration: const InputDecoration(labelText: 'Uang diterima', prefixText: 'Rp '),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => valid && !_busy ? _confirm(total) : null,
            ),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final v in suggestions.take(4))
                ActionChip(
                  label: Text(v == total ? 'Uang pas' : thousands(v)),
                  onPressed: () => setState(() => _cash.text = thousands(v)),
                ),
            ]),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(child: Text('Kembalian', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700))),
              Flexible(
                flex: 2,
                child: Text(
                  enough ? rupiah(_cashValue - total) : 'Kurang ${rupiah(total - _cashValue)}',
                  textAlign: TextAlign.right,
                  style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: enough ? brandGreen : warnColor),
                ),
              ),
            ]),
          ],
          if (_method == PayMethod.qris)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: groundColor, borderRadius: BorderRadius.circular(12)),
              child: const Text(
                'Minta pelanggan scan stiker QRIS toko. Konfirmasi setelah notifikasi dana masuk ke HP pemilik.',
              ),
            ),
          if (_method == PayMethod.kasbon) ...[
            TextField(
              controller: _name,
              autofocus: !context.isCompact,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Nama pelanggan'),
              onChanged: (_) => setState(() {}),
            ),
            if (st.kasbon.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final k in st.kasbon.take(8))
                  ActionChip(
                    label: Text(k.name),
                    onPressed: () => setState(() => _name.text = k.name),
                  ),
              ]),
            ],
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: warnColor, fontWeight: FontWeight.w600)),
          ],
          const SizedBox(height: 24),
          Row(children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _busy ? null : () => Navigator.pop(context),
                child: const Text('Batal'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: FilledButton(
                onPressed: valid && !_busy ? () => _confirm(total) : null,
                child: Text(_busy ? 'Menyimpan…' : 'Konfirmasi'),
              ),
            ),
          ]),
        ],
      ),
    );
  }
}

class ReceiptView extends StatelessWidget {
  const ReceiptView({super.key, required this.sale});
  final Sale sale;

  @override
  Widget build(BuildContext context) {
    final st = context.read<AppState>();
    final text = buildReceiptText(sale, st.outlet!, cashierName: st.user?.name);
    final t = Theme.of(context).textTheme;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(children: [
            const CircleAvatar(
              backgroundColor: Color(0xFFE3F2EE),
              foregroundColor: brandGreen,
              child: Icon(Icons.check),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Transaksi berhasil', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                Text('${sale.no} · ${sale.method.label}', style: const TextStyle(color: Colors.black54)),
              ]),
            ),
          ]),
          if (sale.method == PayMethod.tunai) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: const Color(0xFFE3F2EE), borderRadius: BorderRadius.circular(12)),
              child: Row(children: [
                const Expanded(child: Text('Kembalian', style: TextStyle(fontWeight: FontWeight.w600))),
                Flexible(
                  flex: 2,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(rupiah(sale.change),
                        style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800, color: brandGreen)),
                  ),
                ),
              ]),
            ),
          ],
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              border: Border.all(color: lineColor),
              borderRadius: BorderRadius.circular(12),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Text(text, style: const TextStyle(fontFamily: 'monospace', fontSize: 13, height: 1.35)),
            ),
          ),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => SharePlus.instance.share(ShareParams(text: text, subject: sale.no)),
                icon: const Icon(Icons.share_outlined),
                label: const Text('Bagikan'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Selesai')),
            ),
          ]),
        ],
      ),
    );
  }
}
