import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app.dart';
import '../../core/format.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../widgets/common.dart';

/// Order list + total + pay button. Used as side panel and as sheet.
class CartPanel extends StatelessWidget {
  const CartPanel({super.key, required this.onPay, this.scrollController});
  final VoidCallback onPay;
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    final lines = st.cartLines;
    final t = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
          child: Row(children: [
            Expanded(
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: 'Pesanan', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                  TextSpan(text: ' · ${st.cartCount} item', style: t.bodyMedium?.copyWith(color: Colors.black54)),
                ]),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            TextButton(
              onPressed: lines.isEmpty ? null : st.clearCart,
              style: TextButton.styleFrom(foregroundColor: warnColor, minimumSize: const Size(48, 48)),
              child: const Text('Kosongkan'),
            ),
          ]),
        ),
        const Divider(),
        Expanded(
          child: lines.isEmpty
              ? ListView(controller: scrollController, children: const [
                  EmptyState(icon: Icons.shopping_bag_outlined, text: 'Belum ada pesanan.\nKetuk produk untuk menambah.'),
                ])
              : ListView.separated(
                  controller: scrollController,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  itemCount: lines.length,
                  separatorBuilder: (_, _) => const Divider(),
                  itemBuilder: (_, i) => _CartLineTile(line: lines[i]),
                ),
        ),
        const Divider(),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [
                  Text('Total', style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(rupiah(st.cartTotal), style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                    ),
                  ),
                ]),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: lines.isEmpty ? null : onPay,
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                  child: Text('Bayar ${rupiah(st.cartTotal)}', style: const TextStyle(fontSize: 16)),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _CartLineTile extends StatelessWidget {
  const _CartLineTile({required this.line});
  final CartLine line;

  @override
  Widget build(BuildContext context) {
    final st = context.read<AppState>();
    final p = line.product;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(p.name, maxLines: 2, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600)),
            Text(rupiah(p.price), style: const TextStyle(color: Colors.black54, fontSize: 12)),
          ]),
        ),
        IconButton.outlined(
          tooltip: 'Kurangi',
          onPressed: () => st.decFromCart(p.id),
          icon: const Icon(Icons.remove, size: 18),
        ),
        SizedBox(
          width: 32,
          child: Text('${line.qty}', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
        IconButton.outlined(
          tooltip: 'Tambah',
          onPressed: () {
            final err = st.addToCart(p);
            if (err != null) showSnack(context, err);
          },
          icon: const Icon(Icons.add, size: 18),
        ),
        const SizedBox(width: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 72),
          child: Text(rupiah(line.subtotal), textAlign: TextAlign.right,
              style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
      ]),
    );
  }
}
