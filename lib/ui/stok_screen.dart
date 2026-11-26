import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app.dart';
import '../core/format.dart';
import '../core/layout.dart';
import '../data/models.dart';
import '../state/app_state.dart';
import 'widgets/common.dart';

class StokScreen extends StatefulWidget {
  const StokScreen({super.key});

  @override
  State<StokScreen> createState() => _StokScreenState();
}

class _StokScreenState extends State<StokScreen> {
  String _query = '';
  bool _lowOnly = false;

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    final owner = st.isOwner;
    final q = _query.trim().toLowerCase();
    final list = st.products
        .where((p) => owner || p.active)
        .where((p) => q.isEmpty || p.name.toLowerCase().contains(q) || p.category.toLowerCase().contains(q))
        .where((p) => !_lowOnly || p.isLow)
        .toList();
    final low = st.products.where((p) => p.active && p.isLow).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Row(children: [
            Expanded(
              child: TextField(
                decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Cari produk', isDense: true),
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
            if (owner) ...[
              const SizedBox(width: 12),
              context.isCompact
                  ? IconButton.filled(
                      tooltip: 'Tambah produk',
                      onPressed: () => editProduct(context, null),
                      icon: const Icon(Icons.add),
                    )
                  : FilledButton.icon(
                      onPressed: () => editProduct(context, null),
                      icon: const Icon(Icons.add),
                      label: const Text('Tambah produk'),
                    ),
            ],
          ]),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            FilterChip(
              label: Text('Stok menipis ($low)'),
              selected: _lowOnly,
              onSelected: (v) => setState(() => _lowOnly = v),
            ),
            if (!owner) const Text('Hanya pemilik yang bisa mengubah stok.', style: TextStyle(color: Colors.black54)),
          ]),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: list.isEmpty
              ? const EmptyState(icon: Icons.inventory_2_outlined, text: 'Tidak ada produk.')
              : LayoutBuilder(
                  builder: (context, box) => box.maxWidth >= 720 ? _Table(list: list) : _List(list: list),
                ),
        ),
      ],
    );
  }
}

class _StockStepper extends StatelessWidget {
  const _StockStepper({required this.product});
  final Product product;

  @override
  Widget build(BuildContext context) {
    final st = context.read<AppState>();
    if (!st.isOwner || !product.trackStock) return const SizedBox.shrink();
    return Row(mainAxisSize: MainAxisSize.min, children: [
      IconButton.outlined(
        tooltip: 'Kurangi stok',
        onPressed: product.stock <= 0 ? null : () => runGuarded(context, () => st.adjustStock(product, -1)),
        icon: const Icon(Icons.remove, size: 18),
      ),
      IconButton.outlined(
        tooltip: 'Tambah stok',
        onPressed: () => runGuarded(context, () => st.adjustStock(product, 1)),
        icon: const Icon(Icons.add, size: 18),
      ),
    ]);
  }
}

Widget _stockText(Product p) {
  if (!p.trackStock) return const Text('Tanpa stok', style: TextStyle(color: Colors.black54));
  return Text(
    p.isLow ? '${p.stock} · menipis' : '${p.stock}',
    style: TextStyle(fontWeight: FontWeight.w700, color: p.isLow ? warnColor : inkColor),
  );
}

class _Table extends StatelessWidget {
  const _Table({required this.list});
  final List<Product> list;

  @override
  Widget build(BuildContext context) {
    final owner = context.read<AppState>().isOwner;
    const head = TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.black54);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      children: [
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(children: [
            Container(
              color: const Color(0xFFFAF9F6),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(children: [
                const Expanded(flex: 3, child: Text('PRODUK', style: head)),
                const Expanded(flex: 2, child: Text('KATEGORI', style: head)),
                const Expanded(flex: 2, child: Text('HARGA', style: head)),
                if (owner) const Expanded(flex: 2, child: Text('MODAL', style: head)),
                const Expanded(flex: 2, child: Text('STOK', style: head)),
                if (owner) const SizedBox(width: 112),
              ]),
            ),
            for (final p in list) ...[
              const Divider(),
              InkWell(
                onTap: owner ? () => editProduct(context, p) : null,
                child: Opacity(
                  opacity: p.active ? 1 : 0.5,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    child: Row(children: [
                      Expanded(
                        flex: 3,
                        child: Text(p.active ? p.name : '${p.name} (nonaktif)',
                            style: const TextStyle(fontWeight: FontWeight.w600)),
                      ),
                      Expanded(flex: 2, child: Text(p.category, style: const TextStyle(color: Colors.black54))),
                      Expanded(flex: 2, child: Text(rupiah(p.price))),
                      if (owner) Expanded(flex: 2, child: Text(rupiah(p.cost))),
                      Expanded(flex: 2, child: _stockText(p)),
                      if (owner)
                        SizedBox(
                          width: 112,
                          height: 52,
                          child: Align(alignment: Alignment.centerRight, child: _StockStepper(product: p)),
                        ),
                    ]),
                  ),
                ),
              ),
            ],
          ]),
        ),
      ],
    );
  }
}

class _List extends StatelessWidget {
  const _List({required this.list});
  final List<Product> list;

  @override
  Widget build(BuildContext context) {
    final owner = context.read<AppState>().isOwner;
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      itemCount: list.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (_, i) {
        final p = list[i];
        return Opacity(
          opacity: p.active ? 1 : 0.5,
          child: Card(
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: owner ? () => editProduct(context, p) : null,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(p.active ? p.name : '${p.name} (nonaktif)',
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      Text('${p.category} · ${rupiah(p.price)}', style: const TextStyle(color: Colors.black54)),
                      const SizedBox(height: 2),
                      _stockText(p),
                    ]),
                  ),
                  _StockStepper(product: p),
                ]),
              ),
            ),
          ),
        );
      },
    );
  }
}

Future<void> editProduct(BuildContext context, Product? p) {
  return showAdaptiveSheet<void>(context, builder: (_) => ProductForm(product: p));
}

class ProductForm extends StatefulWidget {
  const ProductForm({super.key, this.product});
  final Product? product;

  @override
  State<ProductForm> createState() => _ProductFormState();
}

class _ProductFormState extends State<ProductForm> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.product?.name ?? '');
  late final _category = TextEditingController(text: widget.product?.category ?? '');
  late final _price = TextEditingController(text: widget.product == null ? '' : thousands(widget.product!.price));
  late final _cost = TextEditingController(text: widget.product == null ? '' : thousands(widget.product!.cost));
  final _stock = TextEditingController();
  late bool _track = widget.product?.trackStock ?? true;
  late bool _active = widget.product?.active ?? true;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_name, _category, _price, _cost, _stock]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final ok = await runGuarded(
      context,
      () => context.read<AppState>().saveProduct(
            id: widget.product?.id,
            name: _name.text,
            category: _category.text,
            price: parseAmount(_price.text),
            cost: parseAmount(_cost.text),
            trackStock: _track,
            active: _active,
            stockChange: int.tryParse(_stock.text) ?? 0,
          ),
    );
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context);
    } else {
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isNew = widget.product == null;
    final cats = context.read<AppState>().categories;
    final money = [ThousandsFormatter()];

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            SheetHeader(isNew ? 'Tambah produk' : 'Ubah produk'),
            const SizedBox(height: 16),
            TextFormField(
              controller: _name,
              autofocus: isNew && !context.isCompact,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Nama produk'),
              validator: (v) => (v ?? '').trim().isEmpty ? 'Isi nama produk' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _category,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Kategori'),
            ),
            if (cats.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final c in cats)
                  ActionChip(label: Text(c), onPressed: () => setState(() => _category.text = c)),
              ]),
            ],
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: TextFormField(
                  controller: _price,
                  keyboardType: TextInputType.number,
                  inputFormatters: money,
                  decoration: const InputDecoration(labelText: 'Harga jual', prefixText: 'Rp '),
                  validator: (v) => parseAmount(v ?? '') <= 0 ? 'Isi harga' : null,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _cost,
                  keyboardType: TextInputType.number,
                  inputFormatters: money,
                  decoration: const InputDecoration(labelText: 'Harga modal', prefixText: 'Rp '),
                ),
              ),
            ]),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _track,
              onChanged: (v) => setState(() => _track = v),
              title: const Text('Hitung stok'),
              subtitle: const Text('Matikan untuk menu yang dibuat saat dipesan'),
            ),
            if (_track)
              TextFormField(
                controller: _stock,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: isNew ? 'Stok awal' : 'Tambah stok (barang masuk)',
                  helperText: isNew ? null : 'Stok sekarang: ${widget.product!.stock}',
                ),
              ),
            if (!isNew)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _active,
                onChanged: (v) => setState(() => _active = v),
                title: const Text('Produk aktif'),
                subtitle: const Text('Nonaktifkan untuk menyembunyikan dari kasir. Riwayat tetap ada.'),
              ),
            const SizedBox(height: 20),
            Row(children: [
              Expanded(
                child: OutlinedButton(onPressed: _busy ? null : () => Navigator.pop(context), child: const Text('Batal')),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: FilledButton(onPressed: _busy ? null : _save, child: const Text('Simpan')),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}
