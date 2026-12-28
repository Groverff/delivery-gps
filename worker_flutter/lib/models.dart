import 'util.dart';

class Shop {
  final String id;
  final String name;
  final String owner;
  final String phone;
  final String address;
  final String notes;
  final String commune;
  final double lat;
  final double lng;
  final Map<String, double> overrides;
  final bool mine;
  final String kind; // shop | supermarket | hyper | mall | wholesale | pharmacy | horeca | institution | other
  final String parentId; // معرّف المول إن كان هذا محلًّا داخل مول
  final String unit; // الطابق / رقم المحل داخل المول
  final String photo; // مسار صورة المحل في مخزن الصور

  const Shop({
    required this.id,
    required this.name,
    this.owner = '',
    this.phone = '',
    this.address = '',
    this.notes = '',
    this.commune = '',
    required this.lat,
    required this.lng,
    this.overrides = const <String, double>{},
    this.mine = false,
    this.kind = 'shop',
    this.parentId = '',
    this.unit = '',
    this.photo = '',
  });

  bool get hasLocation => lat != 0 || lng != 0;
  bool get isMall => kind == 'mall';
  bool get inMall => parentId.isNotEmpty;

  factory Shop.fromJson(Map<String, dynamic> j) {
    final ov = <String, double>{};
    final o = j['priceOverrides'];
    if (o is Map) {
      o.forEach((k, v) {
        if (v != null && v.toString().isNotEmpty) ov[k.toString()] = toD(v);
      });
    }
    return Shop(
      id: toS(j['id']),
      name: toS(j['name']),
      owner: toS(j['owner']),
      phone: toS(j['phone']),
      address: toS(j['address']),
      notes: toS(j['notes']),
      commune: toS(j['commune']),
      lat: toD(j['lat']),
      lng: toD(j['lng']),
      overrides: ov,
      mine: j['mine'] == true,
      kind: toS(j['kind']).isEmpty ? 'shop' : toS(j['kind']),
      parentId: toS(j['parentId']),
      unit: toS(j['unit']),
      photo: toS(j['photo']),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'owner': owner,
        'phone': phone,
        'address': address,
        'notes': notes,
        'commune': commune,
        'lat': lat,
        'lng': lng,
        'priceOverrides': overrides,
        'mine': mine,
        'kind': kind,
        'parentId': parentId,
        'unit': unit,
        'photo': photo,
      };
}

class Product {
  final String id;
  final String name;
  final String unit;
  final String company;
  final String cat;
  final double price;
  final String photo; // مسار صورة المنتج في مخزن الصور
  final double perBox; // عدد القطع في الصندوق (0 = بلا صندوق)
  final String badge; // شارة يحددها المالك: new | hot | limited

  const Product({required this.id, required this.name, this.unit = '', this.company = '', this.cat = '', this.price = 0, this.photo = '', this.perBox = 0, this.badge = ''});

  bool get hasBox => perBox >= 2;

  factory Product.fromJson(Map<String, dynamic> j) => Product(
        id: toS(j['id']),
        name: toS(j['name']),
        unit: toS(j['unit']),
        company: toS(j['company']),
        cat: toS(j['cat']),
        price: toD(j['price']),
        photo: toS(j['photo']),
        perBox: toD(j['perBox']),
        badge: toS(j['badge']),
      );

  Map<String, dynamic> toJson() => <String, dynamic>{'id': id, 'name': name, 'unit': unit, 'company': company, 'cat': cat, 'price': price, 'photo': photo, 'perBox': perBox, 'badge': badge};
}

class Line {
  final String pid;
  final String name;
  final String company;
  final String unit;
  final double qty;
  final double price;

  const Line({required this.pid, required this.name, this.company = '', this.unit = '', required this.qty, required this.price});

  double get total => qty * price;

  factory Line.fromJson(Map<String, dynamic> j) => Line(
        pid: toS(j['pid']),
        name: toS(j['name']),
        company: toS(j['company']),
        unit: toS(j['unit']),
        qty: toD(j['qty']),
        price: toD(j['price']),
      );

  Map<String, dynamic> toJson() => <String, dynamic>{'pid': pid, 'name': name, 'company': company, 'unit': unit, 'qty': qty, 'price': price};
}

class SaleRec {
  final String id;
  final int ts;
  final String shopId;
  final List<Line> lines;
  final double paid;
  final String receiptNo;
  final double? balBefore;
  final double lat;
  final double lng;
  final String orderId; // طلب عن بُعد يُسلَّم بهذا الوصل (يُغلقه الخادم تلقائيًا)
  bool pending;

  SaleRec({
    required this.id,
    required this.ts,
    required this.shopId,
    required this.lines,
    required this.paid,
    this.receiptNo = '',
    this.balBefore,
    this.lat = 0,
    this.lng = 0,
    this.orderId = '',
    this.pending = false,
  });

  double get total {
    var t = 0.0;
    for (final l in lines) {
      t += l.total;
    }
    return (t * 100).roundToDouble() / 100;
  }

  DateTime get time => DateTime.fromMillisecondsSinceEpoch(ts);

  factory SaleRec.fromJson(Map<String, dynamic> j) {
    final ls = <Line>[];
    final raw = j['lines'];
    if (raw is List) {
      for (final e in raw) {
        if (e is Map) ls.add(Line.fromJson(Map<String, dynamic>.from(e)));
      }
    }
    return SaleRec(
      id: toS(j['id']),
      ts: (j['ts'] is num) ? (j['ts'] as num).toInt() : 0,
      shopId: toS(j['shopId']),
      lines: ls,
      paid: toD(j['paid']),
      receiptNo: toS(j['receiptNo']),
      balBefore: j['balBefore'] == null ? null : toD(j['balBefore']),
      lat: toD(j['lat']),
      lng: toD(j['lng']),
      orderId: toS(j['orderId']),
      pending: j['pending'] == true,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'ts': ts,
        'shopId': shopId,
        'orderId': orderId,
        'lines': lines.map((l) => l.toJson()).toList(),
        'paid': paid,
        'receiptNo': receiptNo,
        'balBefore': balBefore,
        'lat': lat,
        'lng': lng,
        'pending': pending,
      };

  /// الشكل المرسل إلى الخادم (الخادم يعيد حساب المجموع والتكلفة وسعر القائمة بنفسه)
  Map<String, dynamic> toPush() => <String, dynamic>{
        'id': id,
        'ts': ts,
        'shopId': shopId,
        'paid': paid,
        'receiptNo': receiptNo,
        'balBefore': balBefore,
        'lat': lat,
        'lng': lng,
        if (orderId.isNotEmpty) 'orderId': orderId,
        'lines': lines.map((l) => <String, dynamic>{'pid': l.pid, 'qty': l.qty, 'price': l.price}).toList(),
      };
}

class PayRec {
  final String id;
  final int ts;
  final String shopId;
  final double amount;
  final String receiptNo;
  final double? balBefore;
  final double lat;
  final double lng;
  bool pending;

  PayRec({
    required this.id,
    required this.ts,
    required this.shopId,
    required this.amount,
    this.receiptNo = '',
    this.balBefore,
    this.lat = 0,
    this.lng = 0,
    this.pending = false,
  });

  DateTime get time => DateTime.fromMillisecondsSinceEpoch(ts);

  factory PayRec.fromJson(Map<String, dynamic> j) => PayRec(
        id: toS(j['id']),
        ts: (j['ts'] is num) ? (j['ts'] as num).toInt() : 0,
        shopId: toS(j['shopId']),
        amount: toD(j['amount']),
        receiptNo: toS(j['receiptNo']),
        balBefore: j['balBefore'] == null ? null : toD(j['balBefore']),
        lat: toD(j['lat']),
        lng: toD(j['lng']),
        pending: j['pending'] == true,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'ts': ts,
        'shopId': shopId,
        'amount': amount,
        'receiptNo': receiptNo,
        'balBefore': balBefore,
        'lat': lat,
        'lng': lng,
        'pending': pending,
      };

  Map<String, dynamic> toPush() => <String, dynamic>{
        'id': id,
        'ts': ts,
        'shopId': shopId,
        'amount': amount,
        'receiptNo': receiptNo,
        'balBefore': balBefore,
        'lat': lat,
        'lng': lng,
      };
}
