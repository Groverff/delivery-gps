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
  final Map<String, dynamic> raw;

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
      raw: d,
    );
  }

  OShop copy({String? name, String? owner, String? phone, String? address, String? notes, String? commune, String? workerId, double? lat, double? lng, String? kind, String? parentId, String? unit, double? opening, String? photo}) {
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
  final Map<String, dynamic> raw;

  bool get hasBox => perBox >= 2;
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
      raw: d,
    );
  }

  Map<String, dynamic> toRow() => <String, dynamic>{
        'id': id,
        'data': <String, dynamic>{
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
        },
        'deleted': false,
      };
}

// ───────────────────────── مبيعات وتحصيل وموقع حي ─────────────────────────
class OSale {
  OSale({required this.id, required this.ts, required this.workerId, required this.shopId, required this.total, required this.paid, required this.lines, this.receiptNo = ''});
  final String id;
  final int ts;
  final String workerId;
  final String shopId;
  final double total;
  final double paid;
  final List<Map<String, dynamic>> lines;
  final String receiptNo;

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
    );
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
