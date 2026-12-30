import 'models.dart';
import 'util.dart';

// ─────────────────────────────────────────────────────────────────────────
// العروض (كمية مجانية · سعر الكمية · باقات) — يطابق دالة price_cart في الخادم بالضبط
// حتى يخرج سعر العامل دون اتصال مطابقًا لما سيعيد الخادم حسابه.
// ─────────────────────────────────────────────────────────────────────────

class OfferItem {
  const OfferItem(this.pid, this.qty);
  final String pid;
  final double qty;
}

class Offer {
  const Offer({
    required this.id,
    required this.kind,
    this.active = true,
    this.from = 0,
    this.to = 0,
    this.pid = '',
    this.buy = 0,
    this.free = 0,
    this.minQty = 0,
    this.price = 0,
    this.name = '',
    this.items = const <OfferItem>[],
  });
  final String id;
  final String kind; // free | tier | bundle
  final bool active;
  final int from; // ms · 0 = فورًا
  final int to; // ms · 0 = بلا نهاية
  final String pid;
  final double buy;
  final double free;
  final double minQty;
  final double price;
  final String name;
  final List<OfferItem> items;

  bool liveAt(int ms) => active && (from == 0 || from <= ms) && (to == 0 || to >= ms);

  factory Offer.fromJson(Map<String, dynamic> j) {
    final its = <OfferItem>[];
    final raw = j['items'];
    if (raw is List) {
      for (final e in raw) {
        if (e is Map) its.add(OfferItem(toS(e['pid']), toD(e['qty'])));
      }
    }
    return Offer(
      id: toS(j['id']),
      kind: toS(j['kind']),
      active: j['active'] != false && toS(j['active']) != 'false',
      from: _ms(j['from']),
      to: _ms(j['to']),
      pid: toS(j['pid']),
      buy: toD(j['buy']),
      free: toD(j['free']),
      minQty: toD(j['minQty']),
      price: toD(j['price']),
      name: toS(j['name']),
      items: its,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'kind': kind,
        'active': active,
        'from': from,
        'to': to,
        'pid': pid,
        'buy': buy,
        'free': free,
        'minQty': minQty,
        'price': price,
        'name': name,
        'items': items.map((i) => <String, dynamic>{'pid': i.pid, 'qty': i.qty}).toList(),
      };
}

int _ms(dynamic v) {
  if (v is num) return v.toInt();
  return int.tryParse(toS(v)) ?? 0;
}

/// يقرّب إلى منزلتين كما يفعل round(numeric, 2) في الخادم (نصف بعيدًا عن الصفر)
double r2(double x) {
  final r = (x.abs() * 100 + 1e-9).roundToDouble() / 100;
  return x < 0 ? -r : r;
}

double _r4(double x) {
  final r = (x.abs() * 10000 + 1e-7).roundToDouble() / 10000;
  return x < 0 ? -r : r;
}

/// سطر في السلة بعد تطبيق العروض (سطر المجاني سعره 0)
class QLine {
  const QLine({required this.pid, required this.name, required this.company, required this.unit, required this.qty, required this.price, required this.list, this.free = false, this.bundleId = '', this.bundleName = '', this.offer = '', this.manual = false, this.vpct = 0});
  final String pid;
  final String name;
  final String company;
  final String unit;
  final double qty;
  final double price;
  final double list;
  final bool free;
  final String bundleId;
  final String bundleName;
  final String offer; // '' | tier | free | bundle
  final bool manual; // سعر عدّله العامل بيده (لا تُطبَّق عليه القسيمة)
  final double vpct; // نسبة قسيمة المحل المطبّقة على هذا السطر
  double get total => qty * price;
  QLine withVoucher(double pct) => QLine(pid: pid, name: name, company: company, unit: unit, qty: qty, price: r2(price * (1 - pct / 100)), list: list, free: free, bundleId: bundleId, bundleName: bundleName, offer: offer, manual: manual, vpct: pct);
}

class Quote {
  const Quote(this.lines, this.total, this.listTotal);
  final List<QLine> lines;
  final double total;
  final double listTotal;
  double get savings => (listTotal - total) > 0 ? r2(listTotal - total) : 0;

  /// الكمية المطلوبة من كل منتج (القطع + المجاني + مكوّنات الباقات)
  Map<String, double> need() {
    final m = <String, double>{};
    for (final l in lines) {
      m[l.pid] = (m[l.pid] ?? 0) + l.qty;
    }
    return m;
  }
}

/// يسعّر سلة: [items] منتج→قطع، [bundles] معرّف عرض→عدد. [listPrice] سعر القائمة لهذا المحل.
/// [manual] أسعار عدّلها العامل بيده (لا يُطبَّق عليها سعر الكمية ولا القسيمة).
/// [voucherPct] نسبة قسيمة المحل (طلب عن بُعد، null = بلا قسيمة): تُخصم من كل سطر مدفوع كما يفعل apply_voucher في الخادم (من 0 إلى 50%).
Quote priceCart({
  required List<Product> products,
  required double Function(Product) listPrice,
  required Map<String, double> items,
  required Map<String, int> bundles,
  required List<Offer> offers,
  required int nowMs,
  Map<String, double> manual = const <String, double>{},
  double? voucherPct,
}) {
  final byId = <String, Product>{for (final p in products) p.id: p};
  final live = offers.where((o) => o.liveAt(nowMs)).toList();
  final lines = <QLine>[];
  var total = 0.0;
  var ltotal = 0.0;

  for (final e in items.entries) {
    final q = e.value > 100000 ? 100000.0 : e.value;
    if (q <= 0) continue;
    final p = byId[e.key];
    if (p == null) continue;
    final lp = listPrice(p);
    double? tier;
    for (final o in live) {
      if (o.kind == 'tier' && o.pid == p.id && o.minQty <= q && o.price >= 0) {
        if (tier == null || o.price < tier) tier = o.price;
      }
    }
    var pz = tier != null && tier < lp ? tier : lp;
    var offerKind = pz < lp ? 'tier' : '';
    final man = manual[p.id];
    if (man != null) {
      pz = man;
      offerKind = '';
    }
    var fq = 0.0;
    for (final o in live) {
      if (o.kind == 'free' && o.pid == p.id && o.buy > 0 && o.free > 0) {
        final x = (q / o.buy).floorToDouble() * o.free;
        if (x > fq) fq = x;
      }
    }
    lines.add(QLine(pid: p.id, name: p.name, company: p.company, unit: p.unit, qty: q, price: pz, list: lp, offer: offerKind, manual: man != null));
    total += q * pz;
    ltotal += (q + fq) * lp;
    if (fq > 0) {
      lines.add(QLine(pid: p.id, name: p.name, company: p.company, unit: p.unit, qty: fq, price: 0, list: lp, free: true, offer: 'free'));
    }
  }

  for (final b in bundles.entries) {
    final n = b.value > 99 ? 99 : b.value;
    if (n <= 0) continue;
    Offer? bo;
    for (final o in live) {
      if (o.kind == 'bundle' && o.id == b.key) bo = o;
    }
    if (bo == null) continue;
    final comps = <List<Object>>[]; // [Product, qty, list]
    var s = 0.0;
    var ok = true;
    for (final it in bo.items) {
      final p = byId[it.pid];
      final qq = it.qty * n;
      if (p == null || qq <= 0) {
        ok = false;
        break;
      }
      final lp = listPrice(p);
      comps.add(<Object>[p, qq, lp]);
      s += qq * lp;
    }
    if (!ok || comps.isEmpty) continue;
    final tt = bo.price * n;
    var acc = 0.0;
    for (var k = 0; k < comps.length; k++) {
      final p = comps[k][0] as Product;
      final qq = comps[k][1] as double;
      final lp = comps[k][2] as double;
      double pp;
      if (s <= 0) {
        pp = lp;
      } else if (k < comps.length - 1) {
        pp = r2(lp * tt / s);
      } else {
        final x = _r4((tt - acc) / qq);
        pp = x < 0 ? 0 : x;
      }
      acc += qq * pp;
      lines.add(QLine(pid: p.id, name: p.name, company: p.company, unit: p.unit, qty: qq, price: pp, list: lp, bundleId: bo.id, bundleName: bo.name.isEmpty ? 'باقة' : bo.name, offer: 'bundle'));
    }
    total += acc;
    ltotal += s;
  }
  if (voucherPct != null) {
    final vp = voucherPct > 50 ? 50.0 : (voucherPct < 0 ? 0.0 : voucherPct);
    total = 0;
    for (var i = 0; i < lines.length; i++) {
      final l = lines[i];
      if (l.price > 0 && !l.manual) lines[i] = l.withVoucher(vp);
      total += lines[i].qty * lines[i].price;
    }
  }
  return Quote(lines, r2(total), r2(ltotal));
}
