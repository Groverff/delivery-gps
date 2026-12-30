import 'package:flutter/material.dart';

import 'theme.dart';
import 'util.dart';

// ───────────────────────── الوقت (توقيت الجزائر ثابت UTC+1) ─────────────────────────
const Duration kTz = Duration(hours: 1);

/// خريطة فارغة ثابتة (قيمة افتراضية لحقل raw)
const Map<String, dynamic> kNoRaw = <String, dynamic>{};

DateTime _alg(int ms) => DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true).add(kTz);
String dayKeyOf(int ms) {
  final d = _alg(ms);
  return '${d.year}-${two(d.month)}-${two(d.day)}';
}

String todayKey() => dayKeyOf(DateTime.now().millisecondsSinceEpoch);

int dayStartMs(String day) {
  final p = day.split('-');
  final d = DateTime.utc(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
  return d.millisecondsSinceEpoch - kTz.inMilliseconds;
}

String addDays(String day, int n) {
  final p = day.split('-');
  final d = DateTime.utc(int.parse(p[0]), int.parse(p[1]), int.parse(p[2])).add(Duration(days: n));
  return '${d.year}-${two(d.month)}-${two(d.day)}';
}

String clockOf(int ms) {
  final d = _alg(ms);
  return '${two(d.hour)}:${two(d.minute)}';
}

String isoMs(int ms) => DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true).toIso8601String();

String agoOf(int ms) {
  final s = (DateTime.now().millisecondsSinceEpoch - ms) / 1000;
  if (s < 45) return 'الآن';
  if (s < 3600) return 'قبل ${(s / 60).round()} د';
  if (s < 86400) return 'قبل ${(s / 3600).round()} س';
  return 'قبل ${(s / 86400).round()} يوم';
}

Color colorOf(String hex, [Color fallback = C.violet]) {
  var h = hex.trim().replaceAll('#', '');
  if (h.length == 6) h = 'FF$h';
  if (h.length != 8) return fallback;
  final v = int.tryParse(h, radix: 16);
  return v == null ? fallback : Color(v);
}

String hexOf(Color c) {
  String p(double x) => (x * 255).round().toRadixString(16).padLeft(2, '0');
  return '#${p(c.r)}${p(c.g)}${p(c.b)}'.toUpperCase();
}

int _ms(dynamic v) => v is num ? v.toInt() : (int.tryParse(toS(v)) ?? 0);

// ───────────────────────── العامل ─────────────────────────
class OWorker {
  OWorker({
    required this.id,
    required this.name,
    this.phone = '',
    this.color = '#8B5CF6',
    this.vehicle = '',
    this.notes = '',
    this.target = 0,
    this.active = true,
    this.communes = const <String>[],
    this.code = '',
    this.linked = false,
    this.photo = '',
    this.products = const <String>[],
    this.raw = kNoRaw,
  });
  final String id;
  final String name;
  final String phone;
  final String color;
  final String vehicle;
  final String notes;
  final double target;
  final bool active;
  final List<String> communes;
  final String code;
  final bool linked; // ربط جهازه تمّ
  final String photo;
  final List<String> products; // منتجات يراها العامل (فارغ = كلها)
  final Map<String, dynamic> raw;

  Color get col => colorOf(color);

  factory OWorker.fromRow(Map<String, dynamic> r) {
    final d = r['data'] is Map ? Map<String, dynamic>.from(r['data'] as Map) : <String, dynamic>{};
    return OWorker(
      id: toS(r['id']),
      name: toS(d['name']).isEmpty ? 'عامل' : toS(d['name']),
      phone: toS(d['phone']),
      color: toS(d['color']).isEmpty ? '#8B5CF6' : toS(d['color']),
      vehicle: toS(d['vehicle']),
      notes: toS(d['notes']),
      target: toD(d['target']),
      active: d['active'] != false,
      communes: d['communes'] is List ? (d['communes'] as List).map((e) => toS(e)).toList() : <String>[],
      code: toS(r['code']),
      linked: r['user_id'] != null,
      photo: toS(d['photo']),
      products: d['products'] is List ? (d['products'] as List).map((e) => toS(e)).toList() : <String>[],
      raw: d,
    );
  }

  /// صف للرفع (نحافظ على بقية الحقول التي أضافتها النسخة القديمة)
  Map<String, dynamic> toRow() => <String, dynamic>{
        'id': id,
        'data': <String, dynamic>{
          ...raw,
          'name': name,
          'phone': phone,
          'color': color,
          'vehicle': vehicle,
          'notes': notes,
          'target': target,
          'active': active,
          'communes': communes,
          'products': products,
          'photo': photo,
        },
        'deleted': false,
      };
}

// ───────────────────────── المحل / المول ─────────────────────────
class OShop {
  OShop({
    required this.id,
    required this.name,
    this.owner = '',
    this.phone = '',
    this.address = '',
    this.notes = '',
    this.commune = '',
    this.workerId = '',
    this.lat = 0,
    this.lng = 0,
    this.kind = 'shop',
    this.parentId = '',
    this.unit = '',
    this.opening = 0,
    this.photo = '',
    this.rc = '',
    this.nif = '',
    this.nis = '',
    this.ai = '',
    this.qcode = '',
    this.raw = kNoRaw,
  });
  final String id;
  final String name;
  final String owner;
  final String phone;
  final String address;
  final String notes;
  final String commune;
  final String workerId;
  final double lat;
  final double lng;
  final String kind;
  final String parentId;
  final String unit;
  final double opening;
  final String photo;
  final String rc; // بيانات جبائية للعميل (تظهر على الفاتورة)
  final String nif;
  final String nis;
  final String ai;
  final String qcode; // رمز QR الخاص بالمحل (عمود مستقل في الجدول)
  final Map<String, dynamic> raw;

  /// محل سجّل نفسه عبر QR العام وينتظر موافقتك (تقبل أول طلب له فيصبح عميلًا)
  bool get pending => raw['pending'] == true || toS(raw['pending']) == 'true';
  bool get hasFiscal => rc.isNotEmpty || nif.isNotEmpty || nis.isNotEmpty || ai.isNotEmpty;
  bool get hasLocation => lat != 0 || lng != 0;
  bool get isMall => kind == 'mall';
  bool get inMall => parentId.isNotEmpty;

  factory OShop.fromRow(Map<String, dynamic> r) {
    final d = r['data'] is Map ? Map<String, dynamic>.from(r['data'] as Map) : <String, dynamic>{};
    return OShop(
      id: toS(r['id']),
      name: toS(d['name']).isEmpty ? 'محل' : toS(d['name']),
      owner: toS(d['owner']),
      phone: toS(d['phone']),
      address: toS(d['address']),
      notes: toS(d['notes']),
      commune: toS(r['commune']),
      workerId: toS(r['worker_id']),
      lat: toD(d['lat']),
      lng: toD(d['lng']),
      kind: toS(d['kind']).isEmpty ? 'shop' : toS(d['kind']),
      parentId: toS(d['parentId']),
      unit: toS(d['unit']),
      opening: toD(d['opening']),
      photo: toS(d['photo']),
      rc: toS(d['rc']),
      nif: toS(d['nif']),
      nis: toS(d['nis']),
      ai: toS(d['ai']),
      qcode: toS(r['qcode']),
      raw: d,
    );
  }

  OShop copy({String? name, String? owner, String? phone, String? address, String? notes, String? commune, String? workerId, double? lat, double? lng, String? kind, String? parentId, String? unit, double? opening, String? photo, String? rc, String? nif, String? nis, String? ai}) {
    return OShop(
      id: id,
      name: name ?? this.name,
      owner: owner ?? this.owner,
      phone: phone ?? this.phone,
      address: address ?? this.address,
      notes: notes ?? this.notes,
      commune: commune ?? this.commune,
      workerId: workerId ?? this.workerId,
      lat: lat ?? this.lat,
      lng: lng ?? this.lng,
      kind: kind ?? this.kind,
      parentId: parentId ?? this.parentId,
      unit: unit ?? this.unit,
      opening: opening ?? this.opening,
      photo: photo ?? this.photo,
      rc: rc ?? this.rc,
      nif: nif ?? this.nif,
      nis: nis ?? this.nis,
      ai: ai ?? this.ai,
      qcode: qcode,
      raw: raw,
    );
  }

  Map<String, dynamic> toRow() {
    final d = <String, dynamic>{
      ...raw,
      'name': name,
      'owner': owner,
      'phone': phone,
      'address': address,
      'notes': notes,
      'lat': lat,
      'lng': lng,
      'kind': kind,
      'unit': unit,
      'opening': opening,
      'photo': photo,
      'rc': rc,
      'nif': nif,
      'nis': nis,
      'ai': ai,
      if (!raw.containsKey('priceOverrides')) 'priceOverrides': <String, dynamic>{},
    };
    if (parentId.isEmpty) {
      d.remove('parentId');
    } else {
      d['parentId'] = parentId;
    }
    d.remove('id');
    d.remove('commune');
    d.remove('workerId');
    return <String, dynamic>{
      'id': id,
      'data': d,
      'commune': commune.isEmpty ? null : commune,
      'worker_id': workerId.isEmpty ? null : workerId,
      'deleted': false,
    };
  }
}

// ───────────────────────── المنتج ─────────────────────────
class OProduct {
  OProduct({
    required this.id,
    required this.name,
    this.unit = 'قطعة',
    this.cat = '',
    this.company = '',
    this.price = 0,
    this.cost = 0,
    this.stock = 0,
    this.min = 0,
    this.perBox = 0,
    this.photo = '',
    this.tva = -1,
    this.raw = kNoRaw,
  });
  final String id;
  final String name;
  final String unit;
  final String cat;
  final String company;
  final double price;
  final double cost;
  final double stock;
  final double min;
  final double perBox; // عدد القطع في الصندوق (0 = بلا صندوق)
  final String photo;
  final double tva; // نسبة TVA % (سالب = النسبة الافتراضية من الإعدادات)
  final Map<String, dynamic> raw;

  bool get hasBox => perBox >= 2;
  /// شارة تظهر للمشتري: new | hot | limited (فارغ = لا شارة)
  String get badge => toS(raw['badge']);
  /// هل يظهر في صفحة الطلب عن بُعد؟ (يُخفى بقيمة false)
  bool get webOn => toS(raw['web']) != 'false';
  bool get lowStock => min > 0 && stock <= min;
  double get margin => price > 0 ? (price - cost) / price * 100 : 0;

  factory OProduct.fromRow(Map<String, dynamic> r) {
    final d = r['data'] is Map ? Map<String, dynamic>.from(r['data'] as Map) : <String, dynamic>{};
    return OProduct(
      id: toS(r['id']),
      name: toS(d['name']).isEmpty ? 'منتج' : toS(d['name']),
      unit: toS(d['unit']).isEmpty ? 'قطعة' : toS(d['unit']),
      cat: toS(d['cat']),
      company: toS(d['company']),
      price: toD(d['price']),
      cost: toD(d['cost']),
      stock: toD(d['stock']),
      min: toD(d['min']),
      perBox: toD(d['perBox']),
      photo: toS(d['photo']),
      tva: toS(d['tva']).isEmpty ? -1 : toD(d['tva']),
      raw: d,
    );
  }

  Map<String, dynamic> toRow() {
    final d = <String, dynamic>{
      ...raw,
      'name': name,
      'unit': unit,
      'cat': cat,
      'company': company,
      'price': price,
      'cost': cost,
      'stock': stock,
      'min': min,
      'perBox': perBox,
      'photo': photo,
    };
    if (tva >= 0) {
      d['tva'] = tva;
    } else {
      d.remove('tva');
    }
    return <String, dynamic>{'id': id, 'data': d, 'deleted': false};
  }
}

// ───────────────────────── مبيعات وتحصيل وموقع حي ─────────────────────────
class OSale {
  OSale({required this.id, required this.ts, required this.workerId, required this.shopId, required this.total, required this.paid, required this.lines, this.receiptNo = '', this.invoiceNo = '', this.ackKind = '', this.ackNote = '', this.ackAt = 0, this.ackResolved = false});
  final String id;
  final int ts;
  final String workerId;
  final String shopId;
  final double total;
  final double paid;
  final List<Map<String, dynamic>> lines;
  final String receiptNo;
  final String invoiceNo; // رقم الفاتورة إن كان الوصل مفوترًا
  final String ackKind; // ردّ المحل على الوصل: '' | ok (أكّد الاستلام) | issue (ملاحظة)
  final String ackNote;
  final int ackAt;
  final bool ackResolved;
  bool get hasOpenIssue => ackKind == 'issue' && !ackResolved;

  DateTime get time => DateTime.fromMillisecondsSinceEpoch(ts);

  factory OSale.fromRow(Map<String, dynamic> r) {
    final d = r['data'] is Map ? Map<String, dynamic>.from(r['data'] as Map) : <String, dynamic>{};
    final ls = <Map<String, dynamic>>[];
    if (d['lines'] is List) {
      for (final l in d['lines'] as List) {
        if (l is Map) ls.add(Map<String, dynamic>.from(l));
      }
    }
    return OSale(
      id: toS(r['id']),
      ts: _ms(r['ts']),
      workerId: toS(r['worker_id']),
      shopId: toS(r['shop_id']),
      total: toD(r['total']),
      paid: toD(r['paid']),
      lines: ls,
      receiptNo: toS(d['receiptNo']),
      invoiceNo: toS(d['invoiceNo']),
      ackKind: d['shopAck'] is Map ? toS((d['shopAck'] as Map)['kind']) : '',
      ackNote: d['shopAck'] is Map ? toS((d['shopAck'] as Map)['note']) : '',
      ackAt: d['shopAck'] is Map ? _ms((d['shopAck'] as Map)['at']) : 0,
      ackResolved: d['shopAck'] is Map && (d['shopAck'] as Map)['resolved'] == true,
    );
  }
}

/// محل حان وقت تذكيره: مرّ على آخر شراء له أكثر من وتيرته المعتادة
class DueShop {
  const DueShop({required this.shopId, required this.n, required this.gap, required this.since});
  final String shopId;
  final int n;
  final double gap;
  final int since;

  static DueShop? fromJson(dynamic j) {
    if (j is! Map) return null;
    final id = toS(j['shopId']);
    if (id.isEmpty) return null;
    return DueShop(shopId: id, n: _ms(j['n']), gap: toD(j['gap']), since: _ms(j['since']));
  }
}

/// ملاحظة كتبها محل على وصل (نقص، تلف، سعر…) وما زالت بلا حل
class ShopIssue {
  const ShopIssue({required this.id, required this.shopId, required this.ts, required this.total, required this.receiptNo, required this.note, required this.at});
  final String id;
  final String shopId;
  final int ts;
  final double total;
  final String receiptNo;
  final String note;
  final int at;

  static ShopIssue? fromRow(Map<String, dynamic> r) {
    final d = r['data'] is Map ? Map<String, dynamic>.from(r['data'] as Map) : <String, dynamic>{};
    final a = d['shopAck'] is Map ? Map<String, dynamic>.from(d['shopAck'] as Map) : <String, dynamic>{};
    if (toS(a['kind']) != 'issue' || a['resolved'] == true) return null;
    return ShopIssue(id: toS(r['id']), shopId: toS(r['shop_id']), ts: _ms(r['ts']), total: toD(r['total']), receiptNo: toS(d['receiptNo']), note: toS(a['note']), at: _ms(a['at']));
  }
}

class OPay {
  OPay({required this.id, required this.ts, required this.workerId, required this.shopId, required this.amount, this.note = '', this.receiptNo = ''});
  final String id;
  final int ts;
  final String workerId;
  final String shopId;
  final double amount;
  final String note;
  final String receiptNo;

  factory OPay.fromRow(Map<String, dynamic> r) {
    final d = r['data'] is Map ? Map<String, dynamic>.from(r['data'] as Map) : <String, dynamic>{};
    return OPay(id: toS(r['id']), ts: _ms(r['ts']), workerId: toS(r['worker_id']), shopId: toS(r['shop_id']), amount: toD(r['amount']), note: toS(d['note']), receiptNo: toS(d['receiptNo']));
  }
}

/// عملية واحدة كما تظهر في «آخر العمليات»: بيع (وصل تسليم) أو تحصيل (سند قبض)
class OOp {
  OOp.sale(OSale s)
      : isSale = true,
        sale = s,
        pay = null;
  OOp.pay(OPay p)
      : isSale = false,
        sale = null,
        pay = p;
  final bool isSale;
  final OSale? sale;
  final OPay? pay;

  String get id => isSale ? sale!.id : pay!.id;
  int get ts => isSale ? sale!.ts : pay!.ts;
  String get workerId => isSale ? sale!.workerId : pay!.workerId;
  String get shopId => isSale ? sale!.shopId : pay!.shopId;
  double get amount => isSale ? sale!.total : pay!.amount;
  String get receiptNo => isSale ? sale!.receiptNo : pay!.receiptNo;
}

class OLive {
  OLive({required this.workerId, required this.ts, required this.lat, required this.lng, this.speed = 0, this.heading, this.shift = false});
  final String workerId;
  final int ts;
  final double lat;
  final double lng;
  final double speed;
  final double? heading;
  final bool shift;

  static OLive? fromRow(Map<String, dynamic> r) {
    final d = r['data'] is Map ? Map<String, dynamic>.from(r['data'] as Map) : <String, dynamic>{};
    if (d['lat'] is! num || d['lng'] is! num) return null;
    final t = _ms(d['ts']) > 0 ? _ms(d['ts']) : _ms(r['ts']);
    return OLive(workerId: toS(r['worker_id']), ts: t, lat: toD(d['lat']), lng: toD(d['lng']), speed: toD(d['speed']), heading: d['heading'] is num ? toD(d['heading']) : null, shift: d['shift'] == true);
  }
}

/// حالة العامل الآن
class WStatus {
  const WStatus(this.kind, this.label, this.color, this.icon);
  final String kind; // moving | live | late | lost | off | none
  final String label;
  final Color color;
  final IconData icon;
}

WStatus statusOfLive(OLive? l) {
  if (l == null) return const WStatus('none', 'لم يبدأ', C.faint, Icons.bedtime_rounded);
  if (!l.shift) return const WStatus('off', 'أنهى الدوام', C.dim, Icons.bedtime_rounded);
  final age = (DateTime.now().millisecondsSinceEpoch - l.ts) / 1000;
  if (age < 180) {
    return l.speed > 1.5 ? const WStatus('moving', 'يتحرك', C.glow, Icons.directions_car_rounded) : const WStatus('live', 'على الخط', C.ok, Icons.circle);
  }
  if (age < 900) return const WStatus('late', 'إشارة قديمة', C.warn, Icons.signal_cellular_alt_2_bar_rounded);
  return const WStatus('lost', 'انقطعت الإشارة', C.bad, Icons.signal_cellular_connected_no_internet_0_bar_rounded);
}

// ───────────────────────── الفاتورة ─────────────────────────
List<Map<String, dynamic>> _maps(dynamic v) {
  final out = <Map<String, dynamic>>[];
  if (v is List) {
    for (final e in v) {
      if (e is Map) out.add(Map<String, dynamic>.from(e));
    }
  }
  return out;
}

class OInvoice {
  OInvoice({required this.id, required this.no, required this.shopId, required this.ts, required this.dueTs, required this.status, required this.ht, required this.tva, required this.ttc, required this.data});
  final String id;
  final String no;
  final String shopId;
  final int ts;
  final int dueTs; // 0 = بلا استحقاق
  final String status; // unpaid | paid | void
  final double ht;
  final double tva;
  final double ttc;
  final Map<String, dynamic> data;

  bool get isVoid => status == 'void';
  bool get isPaid => status == 'paid';
  bool get overdue => status == 'unpaid' && dueTs > 0 && DateTime.now().millisecondsSinceEpoch > dueTs;
  List<Map<String, dynamic>> get lines => _maps(data['lines']);
  List<Map<String, dynamic>> get tvaRows => _maps(data['tva']);
  Map<String, dynamic> get buyer => data['buyer'] is Map ? Map<String, dynamic>.from(data['buyer'] as Map) : <String, dynamic>{};
  Map<String, dynamic> get seller => data['seller'] is Map ? Map<String, dynamic>.from(data['seller'] as Map) : <String, dynamic>{};
  String get note => toS(data['note']);
  String get terms => toS(data['terms']);
  String get rib => toS(data['rib']);
  String get currency => toS(data['currency']).isEmpty ? 'دج' : toS(data['currency']);
  List<String> get receipts => data['receipts'] is List ? (data['receipts'] as List).map((e) => toS(e)).toList() : <String>[];

  factory OInvoice.fromRow(Map<String, dynamic> r) {
    final d = r['data'] is Map ? Map<String, dynamic>.from(r['data'] as Map) : <String, dynamic>{};
    return OInvoice(
      id: toS(r['id']),
      no: toS(r['no']),
      shopId: toS(r['shop_id']),
      ts: _ms(r['ts']),
      dueTs: _ms(r['due_ts']),
      status: toS(r['status']).isEmpty ? 'unpaid' : toS(r['status']),
      ht: toD(r['ht']),
      tva: toD(r['tva']),
      ttc: toD(r['ttc']),
      data: d,
    );
  }
}


// ───────────────────────── العروض والطلبات عن بُعد ─────────────────────────
/// مكوّن في باقة: منتج وكميته
class OfferItem {
  const OfferItem(this.pid, this.qty);
  final String pid;
  final double qty;
}

/// عرض: free = اشترِ X والمجاني Y · tier = سعر أرخص من كمية معيّنة · bundle = باقة بسعر خاص
class OOffer {
  OOffer({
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
    this.raw = kNoRaw,
  });
  final String id;
  final String kind;
  final bool active;
  final int from; // بداية الصلاحية (ms) · 0 = فورًا
  final int to; // نهاية الصلاحية (ms) · 0 = بلا نهاية
  final String pid;
  final double buy;
  final double free;
  final double minQty;
  final double price;
  final String name;
  final List<OfferItem> items;
  final Map<String, dynamic> raw;

  bool liveAt(int ms) => active && (from == 0 || from <= ms) && (to == 0 || to >= ms);
  bool get expired => to != 0 && to < DateTime.now().millisecondsSinceEpoch;

  factory OOffer.fromRow(Map<String, dynamic> r) {
    final d = r['data'] is Map ? Map<String, dynamic>.from(r['data'] as Map) : <String, dynamic>{};
    final its = <OfferItem>[];
    if (d['items'] is List) {
      for (final e in d['items'] as List) {
        if (e is Map) its.add(OfferItem(toS(e['pid']), toD(e['qty'])));
      }
    }
    return OOffer(
      id: toS(r['id']),
      kind: toS(d['kind']),
      active: d['active'] != false && toS(d['active']) != 'false',
      from: _ms(d['from']),
      to: _ms(d['to']),
      pid: toS(d['pid']),
      buy: toD(d['buy']),
      free: toD(d['free']),
      minQty: toD(d['minQty']),
      price: toD(d['price']),
      name: toS(d['name']),
      items: its,
      raw: d,
    );
  }

  Map<String, dynamic> toRow() {
    final d = <String, dynamic>{
      ...raw,
      'kind': kind,
      'active': active,
      'from': from,
      'to': to,
      'price': price,
    };
    d.remove('pid');
    d.remove('buy');
    d.remove('free');
    d.remove('minQty');
    d.remove('name');
    d.remove('items');
    if (kind == 'free') {
      d['pid'] = pid;
      d['buy'] = buy;
      d['free'] = free;
      d.remove('price');
    } else if (kind == 'tier') {
      d['pid'] = pid;
      d['minQty'] = minQty;
    } else {
      d['name'] = name;
      d['items'] = <Map<String, dynamic>>[
        for (final i in items) <String, dynamic>{'pid': i.pid, 'qty': i.qty},
      ];
    }
    return <String, dynamic>{'id': id, 'data': d, 'deleted': false};
  }
}

/// سطر في طلب (كما سعّره الخادم): سطر مجاني سعره 0، وسطور الباقة بأسعار موزّعة
class OOrderLine {
  const OOrderLine({required this.pid, required this.name, required this.qty, required this.price, required this.list, this.free = false, this.bundleName = '', this.unit = '', this.perBox = 0});
  final String pid;
  final String name;
  final double qty;
  final double price;
  final double list;
  final bool free;
  final String bundleName;
  final String unit;
  final double perBox;
  double get total => qty * price;
}

/// طلب جاء من محل عبر QR
class OOrder {
  OOrder({
    required this.id,
    required this.no,
    required this.shopId,
    required this.ts,
    required this.status,
    required this.total,
    this.workerId = '',
    this.day = '',
    this.lines = const <OOrderLine>[],
    this.note = '',
    this.savings = 0,
    this.shopName = '',
    this.shopOwner = '',
    this.shopPhone = '',
    this.shopAddress = '',
    this.shopPending = false,
    this.rejectReason = '',
    this.raw = kNoRaw,
  });
  final String id;
  final String no;
  final String shopId;
  final int ts;
  final String status; // new | accepted | delivered | rejected
  final double total;
  final String workerId;
  final String day;
  final List<OOrderLine> lines;
  final String note;
  final double savings;
  final String shopName;
  final String shopOwner;
  final String shopPhone;
  final String shopAddress;
  final bool shopPending;
  final String rejectReason;
  final Map<String, dynamic> raw;

  bool get isNew => status == 'new';
  bool get isOpen => status == 'new' || status == 'accepted';
  DateTime get time => DateTime.fromMillisecondsSinceEpoch(ts, isUtc: true).add(kTz);
  int get itemCount => lines.where((l) => !l.free).length;
  double get piecesTotal => lines.fold<double>(0, (a, l) => a + l.qty);

  factory OOrder.fromRow(Map<String, dynamic> r) {
    final d = r['data'] is Map ? Map<String, dynamic>.from(r['data'] as Map) : <String, dynamic>{};
    final sh = d['shop'] is Map ? Map<String, dynamic>.from(d['shop'] as Map) : <String, dynamic>{};
    final ls = <OOrderLine>[];
    if (d['lines'] is List) {
      for (final e in d['lines'] as List) {
        if (e is! Map) continue;
        ls.add(OOrderLine(
          pid: toS(e['pid']),
          name: toS(e['name']),
          qty: toD(e['qty']),
          price: toD(e['price']),
          list: toD(e['list']),
          free: e['free'] == true,
          bundleName: toS(e['bundleName']),
          unit: toS(e['unit']),
          perBox: toD(e['perBox']),
        ));
      }
    }
    return OOrder(
      id: toS(r['id']),
      no: toS(r['no']),
      shopId: toS(r['shop_id']),
      ts: _ms(r['ts']),
      status: toS(r['status']).isEmpty ? 'new' : toS(r['status']),
      total: toD(r['total']),
      workerId: toS(r['worker_id']),
      day: toS(r['day']),
      lines: ls,
      note: toS(d['note']),
      savings: toD(d['savings']),
      shopName: toS(sh['name']),
      shopOwner: toS(sh['owner']),
      shopPhone: toS(sh['phone']),
      shopAddress: toS(sh['address']),
      shopPending: sh['pending'] == true,
      rejectReason: toS(d['reason']),
      raw: d,
    );
  }
}
