// Plain data classes. Every record uses a UUID id plus outlet/device/user
// stamps so data from several devices or outlets can be merged later
// without id clashes.

enum Role {
  owner('owner', 'Pemilik'),
  kasir('kasir', 'Kasir');

  const Role(this.code, this.label);
  final String code;
  final String label;

  static Role from(String code) => Role.values.firstWhere((r) => r.code == code, orElse: () => Role.kasir);
}

enum PayMethod {
  tunai('tunai', 'Tunai'),
  qris('qris', 'QRIS'),
  kasbon('kasbon', 'Kasbon');

  const PayMethod(this.code, this.label);
  final String code;
  final String label;

  static PayMethod from(String code) =>
      PayMethod.values.firstWhere((m) => m.code == code, orElse: () => PayMethod.tunai);
}

class Outlet {
  const Outlet({required this.id, required this.name, this.address = '', this.receiptFooter = ''});

  final String id;
  final String name;
  final String address;
  final String receiptFooter;

  factory Outlet.fromMap(Map<String, Object?> m) => Outlet(
        id: m['id'] as String,
        name: m['name'] as String,
        address: (m['address'] as String?) ?? '',
        receiptFooter: (m['receipt_footer'] as String?) ?? '',
      );
}

class AppUser {
  const AppUser({required this.id, required this.name, required this.role, this.active = true});

  final String id;
  final String name;
  final Role role;
  final bool active;

  bool get isOwner => role == Role.owner;

  factory AppUser.fromMap(Map<String, Object?> m) => AppUser(
        id: m['id'] as String,
        name: m['name'] as String,
        role: Role.from(m['role'] as String),
        active: (m['active'] as int? ?? 1) == 1,
      );
}

class Product {
  const Product({
    required this.id,
    required this.name,
    required this.category,
    required this.price,
    required this.cost,
    required this.trackStock,
    required this.active,
    required this.stock,
  });

  final String id;
  final String name;
  final String category;
  final int price;
  final int cost;
  final bool trackStock;
  final bool active;

  /// Stock in the active outlet.
  final int stock;

  bool get isLow => trackStock && stock <= 5;

  factory Product.fromMap(Map<String, Object?> m) => Product(
        id: m['id'] as String,
        name: m['name'] as String,
        category: m['category'] as String,
        price: m['price'] as int,
        cost: (m['cost'] as int?) ?? 0,
        trackStock: (m['track_stock'] as int? ?? 1) == 1,
        active: (m['active'] as int? ?? 1) == 1,
        stock: (m['stock'] as int?) ?? 0,
      );
}

class CartLine {
  const CartLine(this.product, this.qty);
  final Product product;
  final int qty;
  int get subtotal => product.price * qty;
}

class SaleItem {
  const SaleItem({
    required this.productId,
    required this.name,
    required this.qty,
    required this.price,
    required this.cost,
  });

  final String productId;
  final String name;
  final int qty;
  final int price;
  final int cost;

  int get subtotal => price * qty;

  factory SaleItem.fromMap(Map<String, Object?> m) => SaleItem(
        productId: m['product_id'] as String,
        name: m['name'] as String,
        qty: m['qty'] as int,
        price: m['price'] as int,
        cost: m['cost'] as int,
      );
}

class Sale {
  const Sale({
    required this.id,
    required this.no,
    required this.outletId,
    required this.userId,
    required this.method,
    required this.total,
    required this.paid,
    required this.change,
    required this.profit,
    required this.createdAt,
    required this.items,
    this.customerName,
    this.userName,
    this.voided = false,
  });

  final String id;
  final String no;
  final String outletId;
  final String userId;
  final String? userName;
  final PayMethod method;
  final String? customerName;
  final int total;
  final int paid;
  final int change;
  final int profit;
  final DateTime createdAt;
  final List<SaleItem> items;

  /// True when a later "void" record cancels this sale.
  final bool voided;

  String get itemsSummary => items.map((i) => '${i.qty}× ${i.name}').join(', ');
}

class KasbonBalance {
  const KasbonBalance({required this.key, required this.name, required this.balance, required this.lastAt});
  final String key;
  final String name;
  final int balance;
  final DateTime lastAt;
}

class KasbonEntry {
  const KasbonEntry({required this.amount, required this.note, required this.createdAt});
  final int amount;
  final String note;
  final DateTime createdAt;
}

class ReportSummary {
  const ReportSummary({
    required this.omzet,
    required this.count,
    required this.profit,
    required this.topProducts,
    required this.byMethod,
  });

  final int omzet;
  final int count;
  final int profit;
  final List<({String name, int qty})> topProducts;
  final Map<PayMethod, int> byMethod;

  int get average => count == 0 ? 0 : omzet ~/ count;
}
