import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/layout.dart';
import '../state/app_state.dart';
import 'kasbon_screen.dart';
import 'kasir/kasir_screen.dart';
import 'laporan_screen.dart';
import 'setelan_screen.dart';
import 'stok_screen.dart';
import 'widgets/common.dart';

class _Page {
  const _Page(this.label, this.title, this.icon, this.selectedIcon, this.builder);
  final String label;
  final String title;
  final IconData icon;
  final IconData selectedIcon;
  final WidgetBuilder builder;
}

/// Responsive frame:
/// - phone: bottom navigation bar
/// - tablet: navigation rail
/// - desktop / wide tablet: extended rail with labels
class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _index = 0;

  List<_Page> _pages(bool owner) => [
        _Page('Kasir', 'Kasir', Icons.point_of_sale_outlined, Icons.point_of_sale, (_) => const KasirScreen()),
        _Page('Stok', 'Stok produk', Icons.inventory_2_outlined, Icons.inventory_2, (_) => const StokScreen()),
        _Page('Kasbon', 'Kasbon pelanggan', Icons.receipt_long_outlined, Icons.receipt_long,
            (_) => const KasbonScreen()),
        if (owner)
          _Page('Laporan', 'Laporan penjualan', Icons.bar_chart_outlined, Icons.bar_chart,
              (_) => const LaporanScreen()),
        _Page('Setelan', 'Setelan', Icons.settings_outlined, Icons.settings, (_) => const SetelanScreen()),
      ];

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    final pages = _pages(st.isOwner);
    if (_index >= pages.length) _index = 0;
    final page = pages[_index];
    final size = context.sizeClass;
    final body = KeyedSubtree(key: ValueKey(page.label), child: page.builder(context));

    final appBar = AppBar(
      title: Text(page.title, style: const TextStyle(fontWeight: FontWeight.w700)),
      actions: [
        OfflineChip(compact: size == SizeClass.compact),
        const SizedBox(width: 8),
        _UserMenu(compact: size == SizeClass.compact),
        const SizedBox(width: 8),
      ],
    );

    if (size == SizeClass.compact) {
      return Scaffold(
        appBar: appBar,
        body: body,
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: (i) => setState(() => _index = i),
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          destinations: [
            for (final p in pages)
              NavigationDestination(icon: Icon(p.icon), selectedIcon: Icon(p.selectedIcon), label: p.label),
          ],
        ),
      );
    }

    final extended = size == SizeClass.expanded;
    return Scaffold(
      appBar: appBar,
      body: SafeArea(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            NavigationRail(
              selectedIndex: _index,
              onDestinationSelected: (i) => setState(() => _index = i),
              extended: extended,
              minExtendedWidth: 200,
              labelType: extended ? NavigationRailLabelType.none : NavigationRailLabelType.all,
              destinations: [
                for (final p in pages)
                  NavigationRailDestination(
                      icon: Icon(p.icon), selectedIcon: Icon(p.selectedIcon), label: Text(p.label)),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }
}

class _UserMenu extends StatelessWidget {
  const _UserMenu({required this.compact});
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    final u = st.user!;
    return PopupMenuButton<String>(
      tooltip: 'Akun',
      onSelected: (v) async {
        if (v == 'logout') {
          if (st.cartCount > 0 &&
              !await confirmDialog(context,
                  title: 'Keluar?', message: 'Pesanan yang belum dibayar akan dihapus.', ok: 'Keluar')) {
            return;
          }
          st.logout();
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem(enabled: false, child: Text('${u.name} · ${u.role.label}')),
        const PopupMenuItem(value: 'logout', child: Text('Keluar / ganti kasir')),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          CircleAvatar(radius: 16, child: Text(u.name.isEmpty ? '?' : u.name[0].toUpperCase())),
          if (!compact) ...[
            const SizedBox(width: 8),
            Text(u.name, style: const TextStyle(fontWeight: FontWeight.w600)),
          ],
          const Icon(Icons.arrow_drop_down),
        ]),
      ),
    );
  }
}
