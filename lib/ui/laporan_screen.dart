import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../app.dart';
import '../core/format.dart';
import '../core/layout.dart';
import '../data/models.dart';
import '../data/repo.dart';
import '../state/app_state.dart';
import 'widgets/common.dart';

enum _Range {
  today('Hari ini'),
  week('7 hari'),
  month('30 hari'),
  all('Semua');

  const _Range(this.label);
  final String label;

  DateTime? get from {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day);
    return switch (this) {
      _Range.today => start,
      _Range.week => start.subtract(const Duration(days: 6)),
      _Range.month => start.subtract(const Duration(days: 29)),
      _Range.all => null,
    };
  }
}

class LaporanScreen extends StatefulWidget {
  const LaporanScreen({super.key});

  @override
  State<LaporanScreen> createState() => _LaporanScreenState();
}

class _LaporanScreenState extends State<LaporanScreen> {
  _Range _range = _Range.today;

  /// Outlet id, or null for all outlets. Starts at this device's outlet.
  String? _outletId;
  bool _outletPicked = false;
  String? _loadedKey;
  late Future<(ReportSummary, List<Sale>)> _data;

  Future<(ReportSummary, List<Sale>)> _load(AppState st) async {
    final id = _outletId;
    final from = _range.from;
    return (await st.repo.report(id, from: from), await st.repo.sales(id, from: from));
  }

  Future<void> _export(List<Sale> sales) async {
    await runGuarded(context, () async {
      final dir = await getTemporaryDirectory();
      final stamp = DateTime.now().toIso8601String().substring(0, 10);
      final file = File(p.join(dir.path, 'penjualan_${_range.name}_$stamp.csv'));
      await file.writeAsString(Repo.salesCsv(sales));
      await SharePlus.instance.share(ShareParams(files: [XFile(file.path)], subject: 'Laporan penjualan'));
    });
  }

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    if (!_outletPicked) _outletId = st.outlet!.id;
    final key = '${_range.name}-$_outletId-${st.revision}';
    if (_loadedKey != key) {
      _loadedKey = key;
      _data = _load(st);
    }

    return FutureBuilder<(ReportSummary, List<Sale>)>(
      future: _data,
      builder: (context, snap) {
        final ready = snap.hasData;
        final r = snap.data?.$1;
        final sales = snap.data?.$2 ?? const <Sale>[];
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 12,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SegmentedButton<_Range>(
                    showSelectedIcon: false,
                    segments: [for (final g in _Range.values) ButtonSegment(value: g, label: Text(g.label))],
                    selected: {_range},
                    onSelectionChanged: (s) => setState(() => _range = s.first),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: ready && sales.isNotEmpty ? () => _export(sales) : null,
                  icon: const Icon(Icons.file_download_outlined),
                  label: const Text('Export CSV / Excel'),
                ),
              ],
            ),
            if (st.outlets.length > 1) ...[
              const SizedBox(height: 12),
              SizedBox(
                height: 48,
                child: ListView(scrollDirection: Axis.horizontal, children: [
                  for (final o in <Outlet?>[null, ...st.outlets])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(o == null
                            ? 'Semua outlet'
                            : (o.id == st.outlet!.id ? '${o.name} (ini)' : o.name)),
                        selected: _outletId == o?.id,
                        onSelected: (_) => setState(() {
                          _outletPicked = true;
                          _outletId = o?.id;
                        }),
                      ),
                    ),
                ]),
              ),
            ],
            const SizedBox(height: 16),
            if (!ready)
              const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator()))
            else ...[
              ResponsiveGrid(minItemWidth: 200, maxColumns: 4, children: [
                StatCard(label: 'Omzet', value: rupiah(r!.omzet), icon: Icons.payments_outlined),
                StatCard(label: 'Transaksi', value: '${r.count}', icon: Icons.receipt_outlined),
                StatCard(
                    label: 'Laba kotor', value: rupiah(r.profit), icon: Icons.trending_up, valueColor: brandGreen),
                StatCard(label: 'Rata-rata / transaksi', value: rupiah(r.average), icon: Icons.calculate_outlined),
              ]),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(color: const Color(0xFFE3F2EE), borderRadius: BorderRadius.circular(10)),
                child: const Text('Riwayat tersimpan tanpa batas waktu di perangkat ini.',
                    style: TextStyle(color: Color(0xFF0A5E4E))),
              ),
              const SizedBox(height: 16),
              ResponsiveGrid(minItemWidth: 340, maxColumns: 2, children: [
                SectionCard(
                  title: 'Produk terlaris',
                  child: r.topProducts.isEmpty
                      ? const Text('Belum ada penjualan.', style: TextStyle(color: Colors.black54))
                      : Column(children: [
                          for (final (i, t) in r.topProducts.indexed)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Row(children: [
                                SizedBox(width: 24, child: Text('${i + 1}.', style: const TextStyle(color: Colors.black54))),
                                Expanded(child: Text(t.name, style: const TextStyle(fontWeight: FontWeight.w600))),
                                Text('${t.qty} terjual'),
                              ]),
                            ),
                        ]),
                ),
                SectionCard(
                  title: 'Per metode bayar',
                  child: Column(children: [
                    for (final m in PayMethod.values)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(children: [
                          Expanded(child: Text(m.label)),
                          Text(rupiah(r.byMethod[m] ?? 0), style: const TextStyle(fontWeight: FontWeight.w700)),
                        ]),
                      ),
                  ]),
                ),
              ]),
              const SizedBox(height: 16),
              SectionCard(
                title: 'Transaksi',
                trailing: Text('${sales.length}${sales.length >= 300 ? '+' : ''}',
                    style: const TextStyle(color: Colors.black54)),
                padding: false,
                child: sales.isEmpty
                    ? const EmptyState(icon: Icons.receipt_long_outlined, text: 'Belum ada transaksi di periode ini.')
                    : Column(children: [
                        for (final s in sales) ...[
                          _SaleTile(sale: s),
                          if (s != sales.last) const Divider(),
                        ],
                      ]),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _SaleTile extends StatelessWidget {
  const _SaleTile({required this.sale});
  final Sale sale;

  @override
  Widget build(BuildContext context) {
    final wide = !context.isCompact;
    return ListTile(
      onTap: () => showAdaptiveSheet<void>(context, builder: (_) => _SaleDetail(sale: sale)),
      title: Row(children: [
        Flexible(child: Text(sale.no, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600))),
        if (sale.voided) ...[
          const SizedBox(width: 8),
          const _Tag('Dibatalkan', warnColor),
        ],
      ]),
      subtitle: Text(
        '${dateTime(sale.createdAt)} · ${sale.method.label}${wide ? ' · ${sale.userName ?? ''}' : ''}\n${sale.itemsSummary}',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      isThreeLine: true,
      trailing: Text(
        rupiah(sale.total),
        style: TextStyle(
          fontWeight: FontWeight.w700,
          decoration: sale.voided ? TextDecoration.lineThrough : null,
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, this.color);
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          border: Border.all(color: color),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(text, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700)),
      );
}

class _SaleDetail extends StatelessWidget {
  const _SaleDetail({required this.sale});
  final Sale sale;

  Future<void> _void(BuildContext context) async {
    final yes = await confirmDialog(
      context,
      title: 'Batalkan transaksi?',
      message: 'Stok dikembalikan dan omzet dikurangi. Transaksi asli tetap tercatat sebagai dibatalkan.',
      ok: 'Batalkan transaksi',
      danger: true,
    );
    if (!yes || !context.mounted) return;
    final ok = await runGuarded(context, () => context.read<AppState>().voidSale(sale),
        success: '${sale.no} dibatalkan');
    if (ok && context.mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final st = context.read<AppState>();
    final owner = st.isOwner;
    // Only the device that made a sale can cancel it (it owns that stock).
    final ownOutlet = sale.outletId == st.outlet!.id;
    final t = Theme.of(context).textTheme;
    Widget row(String a, String b, {bool bold = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            Expanded(child: Text(a, style: bold ? const TextStyle(fontWeight: FontWeight.w700) : null)),
            const SizedBox(width: 12),
            Text(b, style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w500)),
          ]),
        );

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(sale.no, trailing: sale.voided ? const _Tag('Dibatalkan', warnColor) : null),
          const SizedBox(height: 4),
          Text('${dateTime(sale.createdAt)} · ${sale.userName ?? '-'} · ${sale.method.label}'
              '${sale.customerName != null ? ' · ${sale.customerName}' : ''}',
              style: t.bodyMedium?.copyWith(color: Colors.black54)),
          const SizedBox(height: 12),
          const Divider(),
          for (final i in sale.items) row('${i.qty}× ${i.name}', rupiah(i.subtotal)),
          const Divider(),
          row('Total', rupiah(sale.total), bold: true),
          if (sale.method == PayMethod.tunai) ...[
            row('Dibayar', rupiah(sale.paid)),
            row('Kembalian', rupiah(sale.change)),
          ],
          if (owner) row('Laba kotor', rupiah(sale.profit)),
          if (owner && !sale.voided && !ownOutlet) ...[
            const SizedBox(height: 16),
            const Text('Transaksi outlet lain hanya bisa dibatalkan dari perangkat outlet itu.',
                style: TextStyle(color: Colors.black54)),
          ],
          if (owner && !sale.voided && ownOutlet) ...[
            const SizedBox(height: 20),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: warnColor),
              onPressed: () => _void(context),
              icon: const Icon(Icons.undo),
              label: const Text('Batalkan transaksi'),
            ),
          ],
        ],
      ),
    );
  }
}
