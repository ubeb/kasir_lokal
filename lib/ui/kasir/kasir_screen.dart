import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app.dart';
import '../../core/format.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../widgets/common.dart';
import 'cart_panel.dart';
import 'payment.dart';

/// Wide screens: products + cart side by side.
/// Narrow screens: products full width, cart in a bottom bar + sheet.
class KasirScreen extends StatelessWidget {
  const KasirScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      if (box.maxWidth >= 860) {
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Expanded(child: ProductBrowser()),
            const VerticalDivider(width: 1),
            SizedBox(
              width: box.maxWidth >= 1200 ? 400 : 340,
              child: ColoredBox(
                color: Colors.white,
                child: CartPanel(onPay: () => startPayment(context)),
              ),
            ),
          ],
        );
      }
      return const Column(children: [Expanded(child: ProductBrowser()), CartBar()]);
    });
  }
}

class ProductBrowser extends StatefulWidget {
  const ProductBrowser({super.key});

  @override
  State<ProductBrowser> createState() => _ProductBrowserState();
}

class _ProductBrowserState extends State<ProductBrowser> {
  String _category = 'Semua';
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    final cats = ['Semua', ...st.sellable.map((p) => p.category).toSet()];
    if (!cats.contains(_category)) _category = 'Semua';
    final q = _query.trim().toLowerCase();
    final list = st.sellable
        .where((p) => _category == 'Semua' || p.category == _category)
        .where((p) => q.isEmpty || p.name.toLowerCase().contains(q))
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: TextField(
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Cari produk',
              isDense: true,
            ),
            onChanged: (v) => setState(() => _query = v),
          ),
        ),
        SizedBox(
          height: 52,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            itemCount: cats.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (_, i) => ChoiceChip(
              label: Text(cats[i]),
              selected: cats[i] == _category,
              onSelected: (_) => setState(() => _category = cats[i]),
            ),
          ),
        ),
        Expanded(
          child: list.isEmpty
              ? EmptyState(
                  icon: Icons.inventory_2_outlined,
                  text: st.sellable.isEmpty ? 'Belum ada produk. Tambah di menu Stok.' : 'Produk tidak ditemukan.',
                )
              : GridView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 200,
                    mainAxisExtent: 188,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                  ),
                  itemCount: list.length,
                  itemBuilder: (_, i) => ProductCard(product: list[i]),
                ),
        ),
      ],
    );
  }
}

class ProductCard extends StatelessWidget {
  const ProductCard({super.key, required this.product});
  final Product product;

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    final p = product;
    final q = st.qtyInCart(p.id);
    final soldOut = p.trackStock && p.stock <= 0;
    final left = p.stock - q;
    final (bg, fg) = tintFor(p.category);
    final stockLabel = !p.trackStock ? '' : (soldOut ? 'Habis' : 'Stok $left');

    return Opacity(
      opacity: soldOut ? 0.5 : 1,
      child: Card(
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: q > 0 ? brandGreen : lineColor, width: q > 0 ? 2 : 1),
        ),
        child: InkWell(
          onTap: soldOut
              ? null
              : () {
                  final err = st.addToCart(p);
                  if (err != null) showSnack(context, err);
                },
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Stack(children: [
                    Positioned.fill(
                      child: Container(
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
                        child: Text(initials(p.name),
                            style: TextStyle(color: fg, fontSize: 26, fontWeight: FontWeight.w800)),
                      ),
                    ),
                    if (q > 0)
                      Positioned(
                        top: 6,
                        right: 6,
                        child: Container(
                          constraints: const BoxConstraints(minWidth: 28),
                          height: 28,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: brandGreen, borderRadius: BorderRadius.circular(999)),
                          child: Text('$q',
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                        ),
                      ),
                  ]),
                ),
                const SizedBox(height: 8),
                Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                const SizedBox(height: 2),
                Row(children: [
                  Expanded(
                    child: Text(rupiah(p.price),
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                  if (stockLabel.isNotEmpty)
                    Text(stockLabel,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: left <= 5 ? warnColor : Colors.black54,
                        )),
                ]),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Phone-size summary bar. Tap to see the cart, or pay straight away.
class CartBar extends StatelessWidget {
  const CartBar({super.key});

  void _openCart(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheet) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.75,
        minChildSize: 0.4,
        maxChildSize: 0.95,
        builder: (_, controller) => CartPanel(
          scrollController: controller,
          onPay: () {
            Navigator.pop(sheet);
            startPayment(context);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    if (st.cartCount == 0) return const SizedBox.shrink();
    return Material(
      color: Colors.white,
      elevation: 8,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        child: Row(children: [
          Expanded(
            child: InkWell(
              onTap: () => _openCart(context),
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('${st.cartCount} item · lihat pesanan',
                        style: const TextStyle(color: Colors.black54, fontSize: 13)),
                    Text(rupiah(st.cartTotal), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                  ],
                ),
              ),
            ),
          ),
          FilledButton(onPressed: () => startPayment(context), child: const Text('Bayar')),
        ]),
      ),
    );
  }
}
