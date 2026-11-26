import 'package:flutter/foundation.dart';

import '../data/models.dart';
import '../data/repo.dart';

/// App-wide state: session, active outlet, products, cart, kasbon.
class AppState extends ChangeNotifier {
  AppState(this.repo);

  final Repo repo;

  bool needsSetup = false;
  late String deviceId;
  Outlet? outlet;
  AppUser? user;
  List<AppUser> users = [];
  List<Product> products = [];
  List<KasbonBalance> kasbon = [];
  List<Outlet> outlets = [];
  String? lastBackup;

  /// Set by the cloud layer; called after every local data change.
  VoidCallback? onLocalChange;

  /// Bumped whenever stored data changes; screens that load their own
  /// data (reports) watch it to know when to reload.
  int revision = 0;

  final Map<String, int> _cart = {};

  // ------------------------------------------------------------ session

  Future<void> init() async {
    deviceId = await repo.deviceId();
    needsSetup = !await repo.hasUsers();
    if (!needsSetup) await _loadBase();
  }

  Future<void> _loadBase() async {
    outlet = await repo.activeOutlet();
    users = await repo.users();
    lastBackup = await repo.getMeta('last_backup');
  }

  Future<void> completeSetup({
    required String shopName,
    required String ownerName,
    required String pin,
    required bool sampleData,
  }) async {
    await repo.initialSetup(
      shopName: shopName,
      ownerName: ownerName,
      pin: pin,
      deviceId: deviceId,
      sampleData: sampleData,
    );
    needsSetup = false;
    await _loadBase();
    notifyListeners();
  }

  Future<bool> login(AppUser u, String pin) async {
    if (!await repo.verifyPin(u.id, pin)) return false;
    user = u;
    _cart.clear();
    await refresh();
    return true;
  }

  void logout() {
    user = null;
    _cart.clear();
    notifyListeners();
  }

  bool get isOwner => user?.isOwner ?? false;

  /// [local] false = data came from the cloud (don't upload it back).
  Future<void> refresh({bool local = true}) async {
    final o = outlet;
    if (o == null) return;
    products = await repo.products(o.id);
    kasbon = await repo.kasbonBalances(o.id);
    users = await repo.users();
    outlets = await repo.outlets();
    lastBackup = await repo.getMeta('last_backup');
    // Drop cart lines for products that were deactivated.
    _cart.removeWhere((id, _) => !products.any((p) => p.id == id && p.active));
    revision++;
    notifyListeners();
    if (local && user != null) onLocalChange?.call();
  }

  // ----------------------------------------------------------- products

  List<Product> get sellable => products.where((p) => p.active).toList();

  List<String> get categories {
    final set = <String>{for (final p in products) p.category};
    return set.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  }

  Future<void> saveProduct({
    String? id,
    required String name,
    required String category,
    required int price,
    required int cost,
    required bool trackStock,
    required bool active,
    required int stockChange,
  }) async {
    await repo.saveProduct(
      id: id,
      name: name,
      category: category,
      price: price,
      cost: cost,
      trackStock: trackStock,
      active: active,
      stockChange: stockChange,
      outletId: outlet!.id,
      userId: user!.id,
      deviceId: deviceId,
    );
    await refresh();
  }

  Future<void> adjustStock(Product p, int delta) async {
    await repo.adjustStock(p.id, outlet!.id, delta, user!.id, deviceId);
    await refresh();
  }

  // --------------------------------------------------------------- cart

  int qtyInCart(String productId) => _cart[productId] ?? 0;

  List<CartLine> get cartLines => [
        for (final e in _cart.entries) CartLine(products.firstWhere((p) => p.id == e.key), e.value),
      ];

  int get cartCount => _cart.values.fold(0, (a, b) => a + b);
  int get cartTotal => cartLines.fold(0, (a, l) => a + l.subtotal);

  /// Returns an error message when the item can't be added.
  String? addToCart(Product p) {
    final q = qtyInCart(p.id);
    if (p.trackStock && q >= p.stock) return 'Stok ${p.name} tidak cukup';
    _cart[p.id] = q + 1;
    notifyListeners();
    return null;
  }

  void decFromCart(String productId) {
    final q = qtyInCart(productId) - 1;
    if (q <= 0) {
      _cart.remove(productId);
    } else {
      _cart[productId] = q;
    }
    notifyListeners();
  }

  void clearCart() {
    _cart.clear();
    notifyListeners();
  }

  Future<Sale> checkout({required PayMethod method, required int paid, String? customerName}) async {
    final sale = await repo.checkout(
      outlet: outlet!,
      user: user!,
      deviceId: deviceId,
      lines: cartLines,
      method: method,
      paid: paid,
      customerName: customerName,
    );
    _cart.clear();
    await refresh();
    return sale;
  }

  Future<void> voidSale(Sale sale) async {
    await repo.voidSale(sale, user!, deviceId);
    await refresh();
  }

  // ------------------------------------------------------------- kasbon

  int get kasbonTotal => kasbon.fold(0, (a, k) => a + k.balance);

  Future<void> payKasbon(KasbonBalance k, int amount) async {
    await repo.payKasbon(outlet!.id, k.name, amount, user!.id, deviceId);
    await refresh();
  }

  // ---------------------------------------------------- outlet & users

  Future<void> updateOutlet({required String name, required String address, required String footer}) async {
    await repo.updateOutlet(outlet!.id, name: name, address: address, footer: footer);
    outlet = await repo.activeOutlet();
    await refresh();
  }

  Future<void> addUser(String name, Role role, String pin) async {
    await repo.addUser(name, role, pin);
    await refresh();
  }

  Future<void> setUserActive(AppUser u, bool active) async {
    await repo.setUserActive(u.id, active);
    await refresh();
  }

  Future<bool> changeMyPin(String oldPin, String newPin) async {
    if (!await repo.verifyPin(user!.id, oldPin)) return false;
    await repo.changePin(user!.id, newPin);
    return true;
  }

  // ------------------------------------------------------------- backup

  Future<Map<String, Object?>> exportBackup() async {
    final data = await repo.exportAll();
    final stamp = DateTime.now().toIso8601String();
    await repo.setMeta('last_backup', stamp);
    lastBackup = stamp;
    notifyListeners();
    return data;
  }

  /// Replaces everything with the backup and signs out.
  Future<void> restoreBackup(Map<String, Object?> data) async {
    await repo.importAll(data);
    user = null;
    _cart.clear();
    needsSetup = !await repo.hasUsers();
    if (!needsSetup) await _loadBase();
    revision++;
    notifyListeners();
  }
}
