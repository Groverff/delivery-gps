import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import 'api.dart';
import 'communes.dart';
import 'ctx.dart' show errText;
import 'disk.dart';
import 'omodels.dart';
import 'owner_api.dart';
import 'util.dart';

/// حالة تطبيق المالك. تُحمَّل أولًا من ذاكرة الهاتف (يعمل دون إنترنت للقراءة)، ثم تُحدَّث من السحابة.
class AppState extends ChangeNotifier with WidgetsBindingObserver {
  final Disk disk = Disk();
  final Communes communes = Communes();
  late OwnerApi api;

  bool ready = false;
  bool signedIn = false;
  bool syncing = false;
  bool online = true;
  bool balancesMissing = false;
  bool vansMissing = false;
  String? lastError;
  DateTime? lastSync;
  String email = '';
  String _uid = '';

  List<OWorker> workers = <OWorker>[];
  List<OShop> shops = <OShop>[];
  List<OProduct> products = <OProduct>[];
  List<OSale> sales = <OSale>[];
  List<OPay> pays = <OPay>[];
  Map<String, OLive> live = <String, OLive>{};
  Map<String, double> balances = <String, double>{};
  /// ما في سيارة كل عامل الآن: {معرّف العامل: {معرّف المنتج: الكمية}}
  Map<String, Map<String, double>> vans = <String, Map<String, double>>{};
  Map<String, dynamic> settings = <String, dynamic>{};
  /// طلبات المحلات عن بُعد (الأحدث أولًا) والعروض
  List<OOrder> orders = <OOrder>[];
  List<OOffer> offers = <OOffer>[];
  /// صحيح لو لم يُشغَّل ملف الترحيل 009 بعد
  bool ordersMissing = false;
  Set<String>? _knownNew;

  /// بطاقة الشريك (ترحيل 010): محلات حان وقت تذكيرها + ملاحظات المحلات المفتوحة
  List<DueShop> dueShops = <DueShop>[];
  List<ShopIssue> issues = <ShopIssue>[];
  bool clubMissing = false;
  DateTime? _clubAt;
  DateTime? _weekAt;
  /// مبيعات آخر 7 أيام (الأقدم أولًا، واليوم أخيرًا) لرسوم الرئيسية
  List<double> week = List<double>.filled(7, 0);

  final Map<String, Map<String, Map<String, dynamic>>> _rows = <String, Map<String, Map<String, dynamic>>>{
    'workers': <String, Map<String, dynamic>>{},
    'shops': <String, Map<String, dynamic>>{},
    'products': <String, Map<String, dynamic>>{},
  };
  Map<String, String> _cursor = <String, String>{};
  List<Map<String, dynamic>> _saleRows = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _payRows = <Map<String, dynamic>>[];
  Set<String> _knownSales = <String>{};
  bool _firstActivity = true;

  /// عمليات حذفها العامل بنفسه ولم يطّلع عليها المالك بعد (تظهر تنبيهًا في الرئيسية)
  List<OOp> workerDeleted = <OOp>[];
  final Map<String, Map<String, dynamic>> _wdelData = <String, Map<String, dynamic>>{};
  Set<String> _wdelSeen = <String>{};

  /// يزيد عند وصول عملية بيع جديدة — لتحريك نبضة الواجهة
  final ValueNotifier<int> pulseKick = ValueNotifier<int>(0);

  Timer? _timer;
  int _liveBusy = 0;

  // ───────── تشغيل ─────────
  Future<void> init() async {
    await disk.init();
    final p = await disk.read('oprefs');
    if (p is Map) {
      email = toS(p['email']);
      _uid = toS(p['uid']);
    }
    final ws = await disk.read('owdel');
    if (ws is Map && ws['seen'] is List) _wdelSeen = (ws['seen'] as List).map((e) => toS(e)).toSet();
    Session? s;
    final sj = await disk.read('osession');
    if (sj is Map) s = Session.fromJson(Map<String, dynamic>.from(sj));
    api = OwnerApi(
      session: s,
      onSession: (x) async {
        if (x == null) {
          await disk.delete('osession');
        } else {
          await disk.write('osession', x.toJson());
        }
      },
    );
    signedIn = s != null;
    if (signedIn) {
      final c = await disk.read('ocache');
      if (c is Map) _applyCache(Map<String, dynamic>.from(c));
      _rebuild();
    }
    WidgetsBinding.instance.addObserver(this);
    ready = true;
    notifyListeners();
    unawaited(communes.load(disk).then((_) => notifyListeners()));
    _timer = Timer.periodic(const Duration(seconds: 8), (_) => _tick());
    if (signedIn) unawaited(sync());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  bool _fg = true;

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    _fg = s == AppLifecycleState.resumed;
    if (_fg && signedIn) unawaited(sync());
  }

  int _n = 0;
  void _tick() {
    if (!_fg || !signedIn) return;
    _n++;
    if (_n % 4 == 0) {
      unawaited(sync()); // كل ~32 ثانية مزامنة كاملة
    } else {
      unawaited(_pullLiveOnly()); // وإلا تحديث مواقع العمال فقط
    }
  }

  // ───────── الدخول والخروج ─────────
  Future<void> signIn(String mail, String pass, {bool create = false}) async {
    final e = mail.trim().toLowerCase();
    if (create) {
      final ok = await api.signUp(e, pass);
      if (!ok) throw ApiError('confirm_email');
    } else {
      await api.signIn(e, pass);
    }
    try {
      await api.rpc('claim_owner');
    } catch (_) {
      await api.signOut();
      rethrow;
    }
    final uid = api.session?.userId ?? '';
    if (_uid.isNotEmpty && uid.isNotEmpty && uid != _uid) _wipe();
    _uid = uid;
    email = e;
    signedIn = true;
    await disk.write('oprefs', <String, dynamic>{'email': email, 'uid': _uid});
    notifyListeners();
    unawaited(sync());
  }

  Future<void> signOut() async {
    await api.signOut();
    signedIn = false;
    _wipe();
    await disk.delete('ocache');
    notifyListeners();
  }

  void _wipe() {
    for (final m in _rows.values) {
      m.clear();
    }
    _cursor = <String, String>{};
    _saleRows = <Map<String, dynamic>>[];
    _payRows = <Map<String, dynamic>>[];
    live = <String, OLive>{};
    balances = <String, double>{};
    vans = <String, Map<String, double>>{};
    settings = <String, dynamic>{};
    _firstActivity = true;
    _knownSales = <String>{};
    workerDeleted = <OOp>[];
    _wdelData.clear();
    _wdelSeen = <String>{};
    _rebuild();
  }

  // ───────── الذاكرة المحلية ─────────
  void _applyCache(Map<String, dynamic> c) {
    for (final t in _rows.keys) {
      final l = c[t];
      if (l is List) {
        for (final r in l) {
          if (r is Map) _rows[t]![toS(r['id'])] = Map<String, dynamic>.from(r);
        }
      }
    }
    final cu = c['cursor'];
    if (cu is Map) _cursor = cu.map((k, v) => MapEntry(k.toString(), v.toString()));
    _saleRows = _listOf(c['sales']);
    _payRows = _listOf(c['pays']);
    _knownSales = _saleRows.map((e) => toS(e['id'])).toSet();
    final lv = c['live'];
    if (lv is List) {
      for (final r in lv) {
        if (r is Map) {
          final o = OLive.fromRow(Map<String, dynamic>.from(r));
          if (o != null) live[o.workerId] = o;
        }
      }
    }
    final b = c['balances'];
    if (b is Map) balances = b.map((k, v) => MapEntry(k.toString(), toD(v)));
    vans = _parseVans(c['vans']);
    final st = c['settings'];
    if (st is Map) settings = Map<String, dynamic>.from(st);
    final ts = toS(c['lastSync']);
    if (ts.isNotEmpty) lastSync = DateTime.tryParse(ts);
  }

  List<Map<String, dynamic>> _listOf(dynamic v) => v is List ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : <Map<String, dynamic>>[];

  Future<void> _saveCache() async {
    final liveRows = <Map<String, dynamic>>[];
    live.forEach((k, v) => liveRows.add(<String, dynamic>{
          'worker_id': k,
          'ts': v.ts,
          'data': <String, dynamic>{'lat': v.lat, 'lng': v.lng, 'speed': v.speed, 'heading': v.heading, 'shift': v.shift, 'ts': v.ts},
        }));
    await disk.write('ocache', <String, dynamic>{
      for (final t in _rows.keys) t: _rows[t]!.values.toList(),
      'cursor': _cursor,
      'sales': _saleRows,
      'pays': _payRows,
      'live': liveRows,
      'balances': balances,
      'vans': vans,
      'settings': settings,
      'lastSync': DateTime.now().toIso8601String(),
    });
  }

  void _rebuild() {
    workers = _rows['workers']!.values.map(OWorker.fromRow).toList()..sort((a, b) => a.name.compareTo(b.name));
    shops = _rows['shops']!.values.map(OShop.fromRow).toList()..sort((a, b) => a.name.compareTo(b.name));
    products = _rows['products']!.values.map(OProduct.fromRow).toList()..sort((a, b) => a.name.compareTo(b.name));
    sales = _saleRows.map(OSale.fromRow).toList()..sort((a, b) => b.ts.compareTo(a.ts));
    pays = _payRows.map(OPay.fromRow).toList()..sort((a, b) => b.ts.compareTo(a.ts));
  }

  // ───────── المزامنة ─────────
  Future<void> sync() async {
    if (syncing || !signedIn) return;
    syncing = true;
    notifyListeners();
    try {
      await _pullTable('workers');
      await _pullTable('products');
      await _pullTable('shops');
      await _pullActivity();
      await _pullLive();
      await _pullBalances();
      await _pullVans();
      await _pullSettings();
      await _pullOrdersOffers();
      await _pullClub();
      await _pullWeek();
      online = true;
      lastError = null;
      lastSync = DateTime.now();
      _rebuild();
      await _saveCache();
    } on OfflineError {
      online = false;
    } on ApiError catch (e) {
      lastError = errText(e);
      if (e.message == 'session_lost') {
        signedIn = false;
      }
    } catch (_) {
      lastError = 'خطأ غير متوقع';
    } finally {
      syncing = false;
      notifyListeners();
    }
  }

  Future<void> _pullTable(String t) async {
    final rows = _rows[t]!;
    final cur = _cursor[t];
    var since = '';
    if (cur != null) {
      final d = DateTime.tryParse(cur);
      if (d != null) since = d.subtract(const Duration(seconds: 3)).toUtc().toIso8601String();
    }
    DateTime? maxU = cur == null ? null : DateTime.tryParse(cur);
    var offset = 0;
    while (true) {
      final q = StringBuffer('select=*&order=updated_at.asc&limit=1000&offset=$offset');
      if (since.isNotEmpty) q.write('&updated_at=gt.${Uri.encodeQueryComponent(since)}');
      final got = await api.select(t, q.toString());
      for (final r in got) {
        final id = toS(r['id']);
        if (id.isEmpty) continue;
        if (r['deleted'] == true) {
          rows.remove(id);
        } else {
          rows[id] = r;
        }
        final u = DateTime.tryParse(toS(r['updated_at']));
        if (u != null && (maxU == null || u.isAfter(maxU))) maxU = u;
      }
      if (got.length < 1000) break;
      offset += 1000;
    }
    if (maxU != null) _cursor[t] = maxU.toUtc().toIso8601String();
  }

  Future<void> _pullActivity() async {
    final from = dayStartMs(addDays(todayKey(), -1));
    final s = await api.select('sales', 'select=id,ts,worker_id,shop_id,total,paid,data&deleted=eq.false&ts=gte.$from&order=ts.desc&limit=3000');
    final p = await api.select('payments', 'select=id,ts,worker_id,shop_id,amount,data&deleted=eq.false&ts=gte.$from&order=ts.desc&limit=3000');
    final ids = s.map((e) => toS(e['id'])).toSet();
    if (!_firstActivity) {
      final fresh = ids.difference(_knownSales);
      if (fresh.isNotEmpty) pulseKick.value++;
    }
    _firstActivity = false;
    _knownSales = ids;
    _saleRows = s;
    _payRows = p;
    await _pullWorkerDeleted(from);
  }

  /// عمليات حذفها العامل بنفسه (علامتها data.deletedBy = worker). فشل هذا الجلب لا يوقف المزامنة.
  Future<void> _pullWorkerDeleted(int from) async {
    try {
      final ds = await api.select('sales', 'select=id,ts,worker_id,shop_id,total,paid,data&deleted=eq.true&ts=gte.$from&order=ts.desc&limit=80');
      final dp = await api.select('payments', 'select=id,ts,worker_id,shop_id,amount,data&deleted=eq.true&ts=gte.$from&order=ts.desc&limit=80');
      final out = <OOp>[];
      final raw = <String, Map<String, dynamic>>{};
      for (final r in ds) {
        final d = r['data'] is Map ? Map<String, dynamic>.from(r['data'] as Map) : <String, dynamic>{};
        final id = toS(r['id']);
        if (toS(d['deletedBy']) != 'worker' || _wdelSeen.contains(id)) continue;
        raw[id] = d;
        out.add(OOp.sale(OSale.fromRow(r)));
      }
      for (final r in dp) {
        final d = r['data'] is Map ? Map<String, dynamic>.from(r['data'] as Map) : <String, dynamic>{};
        final id = toS(r['id']);
        if (toS(d['deletedBy']) != 'worker' || _wdelSeen.contains(id)) continue;
        raw[id] = d;
        out.add(OOp.pay(OPay.fromRow(r)));
      }
      out.sort((a, b) => b.ts.compareTo(a.ts));
      workerDeleted = out;
      _wdelData
        ..clear()
        ..addAll(raw);
    } catch (_) {
      // نُبقي ما عرفناه سابقًا
    }
  }

  Future<void> _pullLive() async {
    final rows = await api.select('live', 'select=*');
    final m = <String, OLive>{};
    for (final r in rows) {
      final o = OLive.fromRow(r);
      if (o != null) m[o.workerId] = o;
    }
    live = m;
  }

  Future<void> _pullLiveOnly() async {
    if (syncing || _liveBusy > 0) return;
    _liveBusy++;
    try {
      await _pullLive();
      online = true;
      notifyListeners();
    } catch (_) {
      // المزامنة الكاملة التالية ستعيد المحاولة
    } finally {
      _liveBusy--;
    }
  }

  Future<void> _pullBalances() async {
    try {
      final d = await api.rpc('o_balances');
      if (d is Map) {
        balances = d.map((k, v) => MapEntry(k.toString(), toD(v)));
        balancesMissing = false;
      }
    } on ApiError catch (e) {
      final l = e.message.toLowerCase();
      if (l.contains('o_balances') || l.contains('could not find') || l.contains('schema cache')) {
        balancesMissing = true;
      } else {
        rethrow;
      }
    }
  }

  Map<String, Map<String, double>> _parseVans(dynamic d) {
    final m = <String, Map<String, double>>{};
    if (d is Map) {
      d.forEach((k, v) {
        final inner = <String, double>{};
        if (v is Map) {
          v.forEach((pk, pv) {
            final q = toD(pv);
            if (q > 0) inner[pk.toString()] = q;
          });
        }
        m[k.toString()] = inner;
      });
    }
    return m;
  }

  Future<void> _pullVans() async {
    try {
      final d = await api.rpc('o_vans');
      if (d is Map) {
        vans = _parseVans(d);
        vansMissing = false;
      }
    } on ApiError catch (e) {
      final l = e.message.toLowerCase();
      if (l.contains('o_vans') || l.contains('could not find') || l.contains('schema cache')) {
        vansMissing = true;
      } else {
        rethrow;
      }
    }
  }

  Future<void> _pullSettings() async {
    final rows = await api.select('settings', 'select=*&k=eq.shared');
    if (rows.isNotEmpty && rows.first['v'] is Map) settings = Map<String, dynamic>.from(rows.first['v'] as Map);
  }

  Future<void> _pullOrdersOffers() async {
    try {
      final o = await api.select('orders', 'select=*&order=ts.desc&limit=400');
      final f = await api.select('offers', 'select=*&deleted=eq.false&order=updated_at.desc&limit=300');
      final fresh = o.where((r) => toS(r['status']) == 'new').map((r) => toS(r['id'])).toSet();
      final known = _knownNew;
      _knownNew = fresh;
      if (known != null && fresh.difference(known).isNotEmpty) pulseKick.value++;
      orders = o.map(OOrder.fromRow).toList();
      offers = f.map(OOffer.fromRow).toList();
      ordersMissing = false;
    } on ApiError catch (e) {
      if (e.message == 'session_lost' || e.status == 401) rethrow;
      ordersMissing = true;
    }
  }

  /// يجلب قائمة التذكير وملاحظات المحلات. نادرًا (كل 4 دقائق) كي لا يثقل كل مزامنة.
  Future<void> _pullClub({bool force = false}) async {
    final now = DateTime.now();
    if (!force && _clubAt != null && now.difference(_clubAt!) < const Duration(minutes: 4)) return;
    _clubAt = now;
    try {
      final d = await api.rpc('o_due_shops');
      dueShops = d is List ? d.map(DueShop.fromJson).whereType<DueShop>().toList() : <DueShop>[];
      clubMissing = false;
    } on ApiError catch (e) {
      if (e.message == 'session_lost' || e.status == 401) rethrow;
      clubMissing = true;
      dueShops = <DueShop>[];
    }
    try {
      final key = Uri.encodeQueryComponent('data->shopAck->>kind');
      final rows = await api.select('sales', 'select=id,ts,shop_id,total,data&deleted=eq.false&$key=eq.issue&order=ts.desc&limit=60');
      issues = rows.map(ShopIssue.fromRow).whereType<ShopIssue>().toList();
    } on ApiError catch (e) {
      if (e.message == 'session_lost' || e.status == 401) rethrow;
    }
  }

  Future<void> _pullWeek({bool force = false}) async {
    final now = DateTime.now();
    if (!force && _weekAt != null && now.difference(_weekAt!) < const Duration(minutes: 5)) return;
    _weekAt = now;
    try {
      final from = dayStartMs(addDays(todayKey(), -6));
      final rows = await api.select('sales', 'select=ts,total&deleted=eq.false&ts=gte.$from&order=ts.desc&limit=5000');
      final out = List<double>.filled(7, 0);
      for (final r in rows) {
        final i = ((toD(r['ts']) - from) / 86400000).floor();
        if (i >= 0 && i < 7) out[i] += toD(r['total']);
      }
      week = out;
    } on ApiError catch (e) {
      if (e.message == 'session_lost' || e.status == 401) rethrow;
    }
  }

  Future<Map<String, dynamic>> shopClub(String shopId) async {
    final d = await api.rpc('o_shop_club', <String, dynamic>{'p_shop': shopId});
    return d is Map ? Map<String, dynamic>.from(d) : <String, dynamic>{};
  }

  Future<void> grantVoucher(String shopId, String kind, double value, String label, int days) async {
    await api.rpc('o_grant_voucher', <String, dynamic>{'p_shop': shopId, 'p_kind': kind, 'p_value': value, 'p_label': label, 'p_days': days});
  }

  Future<void> voidVoucher(String id) async {
    await api.rpc('o_void_voucher', <String, dynamic>{'p_id': id});
  }

  /// pin = null يحذف الرقم السري وينهي جلسات المحل
  Future<void> setShopPin(String shopId, String? pin) async {
    await api.rpc('o_set_shop_pin', <String, dynamic>{'p_shop': shopId, 'p_pin': pin});
  }

  Future<void> resolveIssue(String saleId, String reply) async {
    await api.rpc('o_ack_resolve', <String, dynamic>{'p_sale': saleId, 'p_reply': reply});
    issues = issues.where((e) => e.id != saleId).toList();
    notifyListeners();
    await _after();
  }

  // ───────── الحفظ (يتطلب إنترنت) ─────────
  Future<void> _after() async {
    // ننتظر أي مزامنة جارية ثم نحدّث ليظهر ما حُفظ
    var guard = 0;
    while (syncing && guard < 100) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      guard++;
    }
    await sync();
  }

  Future<void> saveWorker(OWorker w) async {
    await api.upsert('workers', <Map<String, dynamic>>[w.toRow()]);
    await _after();
  }

  Future<void> deleteWorker(String id) async {
    await api.patch('workers', 'id=eq.${Uri.encodeQueryComponent(id)}', <String, dynamic>{'deleted': true});
    await _after();
  }

  Future<String> rotateCode(String id) async {
    final c = await api.rpc('rotate_worker_code', <String, dynamic>{'p_id': id});
    await _after();
    return toS(c);
  }

  Future<void> saveShop(OShop s) async {
    await api.upsert('shops', <Map<String, dynamic>>[s.toRow()]);
    await _after();
  }

  Future<void> deleteShop(String id) async {
    await api.patch('shops', 'id=eq.${Uri.encodeQueryComponent(id)}', <String, dynamic>{'deleted': true});
    await _after();
  }

  Future<void> saveProduct(OProduct p) async {
    await api.upsert('products', <Map<String, dynamic>>[p.toRow()]);
    await _after();
  }

  Future<void> deleteProduct(String id) async {
    await api.patch('products', 'id=eq.${Uri.encodeQueryComponent(id)}', <String, dynamic>{'deleted': true});
    await _after();
  }

  /// يضبط الكمية الموجودة فعلًا في سيارة عامل (عدة أصناف في طلب واحد). لا علاقة له بالمستودع.
  /// [op] معرّف العملية: لو انقطع الاتصال بعد وصول الطلب وأُعيد الإرسال بنفس المعرّف فلا يتكرر الضبط.
  Future<void> setVan(String workerId, Map<String, double> want, String op) async {
    final items = <Map<String, dynamic>>[
      for (final e in want.entries) <String, dynamic>{'pid': e.key, 'qty': e.value < 0 ? 0 : e.value},
    ];
    final r = await api.rpc('o_set_van', <String, dynamic>{'p_worker': workerId, 'p_items': items, 'p_op': op});
    if (r is Map && r['van'] is Map) {
      final one = _parseVans(<String, dynamic>{workerId: r['van']});
      vans = <String, Map<String, double>>{...vans, ...one};
      notifyListeners();
    }
    await _after();
  }

  /// المبيعات والتحصيلات معًا، الأحدث أولًا
  List<OOp> get ops {
    final out = <OOp>[
      for (final s in sales) OOp.sale(s),
      for (final p in pays) OOp.pay(p),
    ];
    out.sort((a, b) => b.ts.compareTo(a.ts));
    return out;
  }

  /// يحذف عملية (بيعًا أو تحصيلًا). تختفي من تطبيق العامل عند مزامنته التالية،
  /// وترجع كمياتها إلى سيارته ويُعاد حساب دين العميل. يمكن التراجع عنها بـ [restoreOp].
  Future<void> deleteOp(OOp op) async {
    final n = await api.patchCount(op.isSale ? 'sales' : 'payments', 'id=eq.${Uri.encodeQueryComponent(op.id)}', <String, dynamic>{'deleted': true});
    if (n == 0) {
      await _after();
      throw ApiError('op_not_found');
    }
    // نُخفيها فورًا من الشاشة ثم نحدّث الأرصدة والسيارات من الخادم
    _saleRows = _saleRows.where((e) => toS(e['id']) != op.id).toList();
    _payRows = _payRows.where((e) => toS(e['id']) != op.id).toList();
    _knownSales.remove(op.id);
    _rebuild();
    notifyListeners();
    await _after();
  }

  Future<void> restoreOp(OOp op) async {
    final n = await api.patchCount(op.isSale ? 'sales' : 'payments', 'id=eq.${Uri.encodeQueryComponent(op.id)}', <String, dynamic>{'deleted': false});
    if (n == 0) throw ApiError('op_not_found');
    await _after();
  }

  // ───────── الفواتير ─────────
  List<OInvoice> invoices = <OInvoice>[];
  bool invoicesLoaded = false;

  Future<void> loadInvoices() async {
    final rows = await api.select('invoices', 'select=*&order=ts.desc&limit=300');
    invoices = rows.map(OInvoice.fromRow).toList();
    invoicesLoaded = true;
    notifyListeners();
  }

  /// وصولات عميل لم تُفوتَر بعد (الأحدث أولًا)
  Future<List<OSale>> unbilledSales(String shopId) async {
    final rows = await api.select('sales', 'select=id,ts,worker_id,shop_id,total,paid,data&shop_id=eq.${Uri.encodeQueryComponent(shopId)}&deleted=eq.false&order=ts.desc&limit=400');
    return rows.map(OSale.fromRow).where((s) => s.invoiceNo.isEmpty).toList();
  }

  /// يُصدر فاتورة من وصولات عميل واحد؛ الخادم يعطيها رقمها التسلسلي
  Future<OInvoice?> createInvoice(String shopId, List<String> saleIds, {int dueDays = 0, String note = ''}) async {
    final r = await api.rpc('o_create_invoice', <String, dynamic>{'p_shop': shopId, 'p_sale_ids': saleIds, 'p_due_days': dueDays, 'p_note': note});
    final id = r is Map ? toS(r['id']) : '';
    await loadInvoices();
    for (final i in invoices) {
      if (i.id == id) return i;
    }
    return null;
  }

  Future<void> voidInvoice(OInvoice inv) async {
    await api.rpc('o_void_invoice', <String, dynamic>{'p_id': inv.id});
    await loadInvoices();
  }

  Future<void> setInvoicePaid(OInvoice inv, bool paid) async {
    final n = await api.patchCount('invoices', 'id=eq.${Uri.encodeQueryComponent(inv.id)}', <String, dynamic>{'status': paid ? 'paid' : 'unpaid'});
    if (n == 0) throw ApiError('op_not_found');
    await loadInvoices();
  }

  /// المالك اطّلع على حذف العامل لهذه العملية: يختفي التنبيه ولا يعود
  Future<void> ackWorkerDeleted(OOp op) async {
    _wdelSeen.add(op.id);
    workerDeleted = workerDeleted.where((e) => e.id != op.id).toList();
    await disk.write('owdel', <String, dynamic>{'seen': _wdelSeen.toList()});
    notifyListeners();
  }

  /// يُعيد عملية حذفها العامل ويمسح علامة «حذفها العامل». تعود للعامل عند مزامنته.
  Future<void> restoreWorkerDeleted(OOp op) async {
    final d = Map<String, dynamic>.from(_wdelData[op.id] ?? <String, dynamic>{});
    d.remove('deletedBy');
    d.remove('deletedAt');
    final n = await api.patchCount(op.isSale ? 'sales' : 'payments', 'id=eq.${Uri.encodeQueryComponent(op.id)}', <String, dynamic>{'deleted': false, 'data': d});
    if (n == 0) throw ApiError('op_not_found');
    workerDeleted = workerDeleted.where((e) => e.id != op.id).toList();
    _wdelData.remove(op.id);
    notifyListeners();
    await _after();
  }

  // ───────── الطلبات عن بُعد والعروض ─────────
  int get newOrders => orders.where((o) => o.isNew).length;
  OOrder? orderById(String id) {
    for (final o in orders) {
      if (o.id == id) return o;
    }
    return null;
  }

  OOffer? offerById(String id) {
    for (final f in offers) {
      if (f.id == id) return f;
    }
    return null;
  }

  /// رمز QR الخاص بمحل (يُنشأ عند أول طلب). rotate = رمز جديد يُبطل القديم.
  Future<String> shopCode(String shopId, {bool rotate = false}) async {
    final c = await api.rpc('o_shop_code', <String, dynamic>{'p_shop': shopId, 'p_rotate': rotate});
    await _after();
    return toS(c);
  }

  /// يعدّل كميات طلب جديد؛ الخادم يعيد تسعيره بالعروض الحالية.
  Future<void> editOrder(OOrder o, List<Map<String, dynamic>> items, List<Map<String, dynamic>> bundles) async {
    await api.rpc('o_set_order', <String, dynamic>{'p_id': o.id, 'p_items': items, 'p_bundles': bundles});
    await _after();
  }

  /// يقبل الطلب ويُسنده لعامل في يوم معيّن فيظهر في خطته؛ ويعتمد المحل الجديد.
  Future<void> acceptOrder(OOrder o, String workerId, String day) async {
    await api.rpc('o_accept_order', <String, dynamic>{'p_id': o.id, 'p_worker': workerId, 'p_day': day});
    await _after();
  }

  Future<void> rejectOrder(OOrder o, String reason) async {
    await api.rpc('o_reject_order', <String, dynamic>{'p_id': o.id, 'p_reason': reason});
    await _after();
  }

  Future<void> saveOffer(OOffer f) async {
    await api.upsert('offers', <Map<String, dynamic>>[f.toRow()]);
    await _after();
  }

  Future<void> deleteOffer(String id) async {
    await api.patch('offers', 'id=eq.${Uri.encodeQueryComponent(id)}', <String, dynamic>{'deleted': true});
    await _after();
  }

  Future<void> saveSettings(Map<String, dynamic> v) async {
    await api.upsert('settings', <Map<String, dynamic>>[
      <String, dynamic>{'k': 'shared', 'v': v},
    ], onConflict: 'k');
    settings = v;
    notifyListeners();
  }

  /// يرفع الصورة ويعيد مسارها الجديد. الاسم يتغيّر في كل مرة فلا تعلق صورة قديمة في الذاكرة المؤقتة.
  Future<String> uploadPhoto(String folder, String id, Uint8List bytes) async {
    final path = '$folder/$id-${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}.jpg';
    await api.uploadPhoto(path, bytes);
    return path;
  }

  Future<void> removePhoto(String path) => api.deletePhoto(path);

  // ───────── استعلامات مشتقة ─────────
  OWorker? workerById(String id) {
    for (final w in workers) {
      if (w.id == id) return w;
    }
    return null;
  }

  OShop? shopById(String id) {
    for (final s in shops) {
      if (s.id == id) return s;
    }
    return null;
  }

  OProduct? productById(String id) {
    for (final p in products) {
      if (p.id == id) return p;
    }
    return null;
  }

  // ───────── سيارات العمال ─────────
  Map<String, double> vanOf(String workerId) => vans[workerId] ?? const <String, double>{};
  double vanQtyOf(String workerId, String pid) => vanOf(workerId)[pid] ?? 0;
  int vanKinds(String workerId) => vanOf(workerId).length;

  /// الكمية الموجودة في كل السيارات من منتج (خارج المستودع)
  double inVansTotal(String pid) {
    var t = 0.0;
    for (final v in vans.values) {
      t += v[pid] ?? 0;
    }
    return t;
  }

  /// قيمة بضاعة السيارة بسعر البيع
  double vanValue(String workerId) {
    var t = 0.0;
    vanOf(workerId).forEach((pid, q) {
      final p = productById(pid);
      if (p != null) t += q * p.price;
    });
    return t;
  }

  List<OShop> storesOf(String mallId) => shops.where((s) => s.parentId == mallId).toList();

  double balanceOf(String shopId) => balances[shopId] ?? 0;

  /// دين المول = دينه + ديون محلاته
  double mallBalance(String mallId) {
    var t = balanceOf(mallId);
    for (final s in storesOf(mallId)) {
      t += balanceOf(s.id);
    }
    return t;
  }

  String placeName(OShop s) {
    if (s.parentId.isEmpty) return s.name;
    final m = shopById(s.parentId);
    return m == null ? s.name : '${s.name} • ${m.name}';
  }

  String get currency => toS(settings['currency']).isEmpty ? 'دج' : toS(settings['currency']);

  OLive? liveOf(String workerId) => live[workerId];
  WStatus statusOf(OWorker w) => statusOfLive(live[w.id]);

  int get _todayStart => dayStartMs(todayKey());
  int get _yesterdayStart => dayStartMs(addDays(todayKey(), -1));
  List<OSale> get salesToday => sales.where((s) => s.ts >= _todayStart).toList();
  List<OSale> get salesYesterday => sales.where((s) => s.ts >= _yesterdayStart && s.ts < _todayStart).toList();
  List<OPay> get paysToday => pays.where((p) => p.ts >= _todayStart).toList();

  double get totalToday => salesToday.fold<double>(0, (a, s) => a + s.total);
  double get totalYesterday => salesYesterday.fold<double>(0, (a, s) => a + s.total);
  double get collectedToday => salesToday.fold<double>(0, (a, s) => a + s.paid) + paysToday.fold<double>(0, (a, p) => a + p.amount);
  double get totalDebts => balances.values.fold<double>(0, (a, b) => b > 0 ? a + b : a);
  int get debtors => balances.values.where((b) => b > 0).length;

  double workerTotalToday(String workerId) => salesToday.where((s) => s.workerId == workerId).fold<double>(0, (a, s) => a + s.total);
  int workerCountToday(String workerId) => salesToday.where((s) => s.workerId == workerId).length;

  int get activeWorkers => workers.where((w) {
        final k = statusOf(w).kind;
        return k == 'moving' || k == 'live' || k == 'late';
      }).length;

  /// نبضات الشريط: كل عملية بيع في آخر ساعة
  List<DateTime> recentEvents() {
    final cut = DateTime.now().millisecondsSinceEpoch - 3600000;
    return sales.where((s) => s.ts > cut).map((s) => s.time).toList();
  }
}
