import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app.dart';
import '../core/format.dart';
import '../core/layout.dart';
import '../data/models.dart';
import '../state/app_state.dart';
import 'widgets/common.dart';

class KasbonScreen extends StatelessWidget {
  const KasbonScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ResponsiveGrid(minItemWidth: 260, maxColumns: 2, children: [
          StatCard(label: 'Total kasbon belum lunas', value: rupiah(st.kasbonTotal), icon: Icons.receipt_long_outlined),
          StatCard(label: 'Pelanggan', value: '${st.kasbon.length}', icon: Icons.people_outline),
        ]),
        const SizedBox(height: 16),
        if (st.kasbon.isEmpty)
          const EmptyState(
            icon: Icons.verified_outlined,
            text: 'Belum ada kasbon. Pilih metode Kasbon saat pembayaran untuk mencatat.',
          )
        else
          ResponsiveGrid(minItemWidth: 340, maxColumns: 3, children: [
            for (final k in st.kasbon) _KasbonCard(k: k),
          ]),
      ],
    );
  }
}

class _KasbonCard extends StatelessWidget {
  const _KasbonCard({required this.k});
  final KasbonBalance k;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showAdaptiveSheet<void>(context, builder: (_) => _KasbonDetail(k: k)),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            CircleAvatar(
              backgroundColor: const Color(0xFFFCEBD9),
              foregroundColor: const Color(0xFF8A4B12),
              child: Text(k.name.isEmpty ? '?' : k.name[0].toUpperCase()),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(k.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                Text('Terakhir ${dateShort(k.lastAt)}', style: const TextStyle(color: Colors.black54, fontSize: 13)),
              ]),
            ),
            Text(rupiah(k.balance), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const Icon(Icons.chevron_right, color: Colors.black38),
          ]),
        ),
      ),
    );
  }
}

class _KasbonDetail extends StatefulWidget {
  const _KasbonDetail({required this.k});
  final KasbonBalance k;

  @override
  State<_KasbonDetail> createState() => _KasbonDetailState();
}

class _KasbonDetailState extends State<_KasbonDetail> {
  late final _amount = TextEditingController(text: thousands(widget.k.balance));
  late final Future<List<KasbonEntry>> _history;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final st = context.read<AppState>();
    _history = st.repo.kasbonHistory(st.outlet!.id, widget.k.key);
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _pay() async {
    final amount = parseAmount(_amount.text);
    if (amount <= 0) return;
    setState(() => _busy = true);
    final ok = await runGuarded(
      context,
      () => context.read<AppState>().payKasbon(widget.k, amount),
      success: 'Pembayaran ${rupiah(amount)} dari ${widget.k.name} dicatat',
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
    final t = Theme.of(context).textTheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(widget.k.name,
              trailing: Text(rupiah(widget.k.balance), style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800))),
          const SizedBox(height: 16),
          TextField(
            controller: _amount,
            keyboardType: TextInputType.number,
            inputFormatters: [ThousandsFormatter()],
            decoration: const InputDecoration(labelText: 'Jumlah dibayar', prefixText: 'Rp '),
          ),
          const SizedBox(height: 12),
          FilledButton(onPressed: _busy ? null : _pay, child: const Text('Catat pembayaran')),
          const SizedBox(height: 20),
          Text('Riwayat', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          FutureBuilder<List<KasbonEntry>>(
            future: _history,
            builder: (_, snap) {
              if (!snap.hasData) {
                return const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()));
              }
              return Column(children: [
                for (final e in snap.data!)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(e.note.isEmpty ? (e.amount > 0 ? 'Kasbon' : 'Pembayaran') : e.note),
                    subtitle: Text(dateTime(e.createdAt)),
                    trailing: Text(
                      e.amount > 0 ? '+${rupiah(e.amount)}' : rupiah(e.amount),
                      style: TextStyle(fontWeight: FontWeight.w700, color: e.amount > 0 ? warnColor : brandGreen),
                    ),
                  ),
              ]);
            },
          ),
        ],
      ),
    );
  }
}
