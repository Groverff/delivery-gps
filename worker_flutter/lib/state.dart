import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/widgets.dart';

import 'api.dart';
import 'config.dart';
import 'disk.dart';
import 'models.dart';
import 'offers.dart';
import 'util.dart';

class Fix {
  final int ts;
  final double lat;
  final double lng;
  final double speed; // م/ث
  final double heading;
  final double acc;
  const Fix(this.ts, this.lat, this.lng, this.speed, this.heading, this.acc);

  Map<String, dynamic> toJson() => <String, dynamic>{'ts': ts, 'lat': lat, 'lng': lng, 'speed': speed, 'heading': heading, 'acc': acc};
}

/// حالة التطبيق كلها. تعمل دون إنترنت: كل عملية تُحفظ محليًا في «صندوق الصادر» ثم تُرفع عند توفر الاتصال.
class AppState extends ChangeNotifier with WidgetsBindingObserver {
  final Disk disk = Disk();
  late Api api;

  bool ready = false;
  bool linked = false;
  bool online = true;
  bool syncing = false;
  bool locked = false;
  DateTime? lastSync;
  String? lastError;

  Map<String, dynamic> prefs = <String, dynamic>{};
  Map<String, dynamic> worker = <String, dynamic>{};
  Map<String, dynamic> settings = <String, dynamic>{};
  String today = ymd(DateTime.now());
  List<Shop> shops = <Shop>[];
  List<Product> products = <Product>[];
  List<SaleRec> sales = <SaleRec>[];
  List<PayRec> payments = <PayRec>[];
  List<Map<String, dynamic>> tasks = <Map<String, dynamic>>[];
  /// عروض المالك (كمية مجانية، سعر الكمية، باقات) والأكثر مبيعًا (معرّفات)
  List<Offer> offers = <Offer>[];
  List<String> best = <String>[];
  Map<String, double> _van = <String, double>{};
  Map<String, double> _bal = <String, double>{};
  List<Map<String, dynamic>> outbox = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> fixQueue = <Map<String, dynamic>>[];

  /// عمليات حذفها المالك (نص جاهز للعرض). تُعرض في شريط أعلى الشاشة حتى يضغط العامل «حسنًا».
  List<String> removedNotes = <String>[];

  /// يزيد عند كل تسليم جديد — لتحريك نبضة الواجهة
  final ValueNotifier<int> pulseKick = ValueNotifier<int>(0);
  final ValueNotifier<Fix?> lastFix = ValueNotifier<Fix?>(null);

  Timer? _timer;
  int _pausedAt = 0;

  // ───────── تشغيل ─────────
  Future<void> init() async {
    await disk.init();
    final p = await disk.read('prefs');
    if (p is Map) prefs = Map<String, dynamic>.from(p);
    Session? s;
    final sj = await disk.read('session');
    if (sj is Map) s = Session.fromJson(Map<String, dynamic>.from(sj));
    api = Api(
      session: s,
      onSession: (x) async {
        if (x == null) {
          await disk.delete('session');
        } else {
          await disk.write('session', x.toJson());
        }
      },
    );
    final c = await disk.read('cache');
    if (c is Map) _applySnapshot(Map<String, dynamic>.from(c), fromCache: true);
    final o = await disk.read('outbox');
    if (o is List) outbox = o.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    final f = await disk.read('fixes');
    if (f is List) fixQueue = f.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    linked = s != null && worker.isNotEmpty;
    locked = pinSet && linked;
    WidgetsBinding.instance.addObserver(this);
    ready = true;
    notifyListeners();
    _timer = Timer.periodic(const Duration(seconds: 45), (_) => sync());
    if (linked) unawaited(sync());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (s == AppLifecycleState.paused) {
      _pausedAt = now;
    } else if (s == AppLifecycleState.resumed) {
      if (pinSet && linked && _pausedAt > 0 && now - _pausedAt > 45000) {
        locked = true;
        notifyListeners();
      }
      if (linked) unawaited(sync());
    }
  }

  // ───────── تفضيلات ─────────
  T pref<T>(String k, T def) {
    final v = prefs[k];
    return v is T ? v : def;
  }

  Future<void> setPref(String k, dynamic v) async {
    if (v == null) {
      prefs.remove(k);
    } else {
      prefs[k] = v;
    }
    await disk.write('prefs', prefs);
    notifyListeners();
  }

  bool get consented => pref<int>('consent', 0) > 0;
  bool get shiftOn => pref<bool>('shiftOn', false);
  int get paperMm => pref<int>('paper', 58);
  bool get pinSet => pref<String>('pin', '').isNotEmpty;

  String _hash(String pin) => sha256.convert(utf8.encode('djx:$pin')).toString();
  Future<void> setPin(String pin) => setPref('pin', pin.isEmpty ? null : _hash(pin));
  bool checkPin(String pin) => pref<String>('pin', '') == _hash(pin);
  void unlock() {
    locked = false;
    notifyListeners();
  }

  // ───────── ربط الجهاز بالرمز ─────────
  Future<void> claim(String code) async {
    await api.ensureSession();
    final r = await api.rpc('claim_worker', <String, dynamic>{'p_code': code});
    if (r is! Map || r['ok'] != true) {
      throw ApiError(r is Map ? (r['error'] ?? 'invalid_code').toString() : 'invalid_code');
    }
    await bootstrap();
    linked = true;
    notifyListeners();
  }

  Future<void> unlink() async {
    linked = false;
    worker = <String, dynamic>{};
    shops = <Shop>[];
    products = <Product>[];
    sales = <SaleRec>[];
    payments = <PayRec>[];
    tasks = <Map<String, dynamic>>[];
    _van = <String, double>{};
    _bal = <String, double>{};
    outbox = <Map<String, dynamic>>[];
    fixQueue = <Map<String, dynamic>>[];
    removedNotes = <String>[];
    prefs.remove('shiftOn');
    await disk.delete('cache');
    await disk.delete('outbox');
    await disk.delete('fixes');
    await disk.delete('session');
    await disk.write('prefs', prefs);
    api.session = null;
    notifyListeners();
  }

  // ───────── مزامنة ─────────
  Future<void> sync() async {
    if (!linked || syncing) return;
    syncing = true;
    notifyListeners();
    try {
      await _flush();
      await bootstrap();
      online = true;
      lastError = null;
      lastSync = DateTime.now();
    } on OfflineError {
      online = false;
    } on ApiError catch (e) {
      if (e.message == 'not_a_worker' || e.message == 'session_lost') {
        await unlink();
        lastError = e.message;
      } else {
        lastError = e.message;
      }
    } catch (e) {
      lastError = e.toString();
    } finally {
      syncing = false;
      notifyListeners();
    }
  }

  Future<void> _saveOutbox() => disk.write('outbox', outbox);

  Future<void> _flush() async {
    // 1) محلات جديدة (قبل المبيعات لأنها تشير إليها)
    for (final op in outbox.where((o) => o['k'] == 'shop').toList()) {
      try {
        await api.rpc('w_upsert_shop', <String, dynamic>{'p': op['d']});
      } on ApiError catch (e) {
        if (e.message == 'bad_parent') {
          // المول لم يعد موجودًا أو غير ظاهر لك: نحفظ المحل مستقلًّا بدل أن يضيع
          final d = Map<String, dynamic>.from(op['d'] as Map)..remove('parentId');
          try {
            await api.rpc('w_upsert_shop', <String, dynamic>{'p': d});
          } on ApiError catch (e2) {
            if (e2.message != 'no_location' && e2.message != 'bad_id') rethrow;
          }
        } else if (e.message != 'no_location' && e.message != 'bad_id') {
          // بيانات مرفوضة نهائيًا (لا موقع / معرّف سيئ) نُسقطها كي لا تعلق المزامنة؛ غير ذلك نُعيد المحاولة لاحقًا
          rethrow;
        }
      }
      outbox.remove(op);
      await _saveOutbox();
    }
    // 2) مبيعات
    await _flushBatch('sale', 'w_push_sales', 40, (ok, bad) {
      for (final s in sales) {
        if (ok.contains(s.id) && s.pending) {
          s.pending = false;
          for (final l in s.lines) {
            _van[l.pid] = (_van[l.pid] ?? 0) - l.qty;
          }
          _bal[s.shopId] = (_bal[s.shopId] ?? 0) + (s.total - s.paid);
        }
      }
    });
    // 3) تحصيلات
    await _flushBatch('pay', 'w_push_payments', 40, (ok, bad) {
      for (final p in payments) {
        if (ok.contains(p.id) && p.pending) {
          p.pending = false;
          _bal[p.shopId] = (_bal[p.shopId] ?? 0) - p.amount;
        }
      }
    });
    // 4) حالات المهام والدوام بالترتيب
    for (final op in outbox.where((o) => o['k'] == 'task' || o['k'] == 'shift').toList()) {
      final d = Map<String, dynamic>.from(op['d'] as Map);
      try {
        if (op['k'] == 'task') {
          await api.rpc('w_set_task', <String, dynamic>{'p_day': d['day'], 'p_task': d['id'], 'p_status': d['status']});
        } else {
          await api.rpc('w_shift', <String, dynamic>{'p_on': d['on'], 'p_ts': d['ts']});
        }
      } on ApiError catch (e) {
        if (e.message != 'bad_status') rethrow;
      }
      outbox.remove(op);
      await _saveOutbox();
    }
    // 5) المواقع
    while (fixQueue.isNotEmpty) {
      final chunk = fixQueue.take(200).toList();
      await api.rpc('w_push_fixes', <String, dynamic>{'p': chunk});
      fixQueue.removeRange(0, chunk.length);
      await disk.write('fixes', fixQueue);
    }
    await _persistCache();
  }

  Future<void> _flushBatch(String kind, String fn, int size, void Function(Set<String> ok, Set<String> bad) onDone) async {
    while (true) {
      final ops = outbox.where((o) => o['k'] == kind).take(size).toList();
      if (ops.isEmpty) return;
      final r = await api.rpc(fn, <String, dynamic>{'p': ops.map((o) => o['d']).toList()});
      final ok = <String>{};
      final bad = <String>{};
      if (r is Map) {
        for (final x in (r['ok'] as List? ?? const <dynamic>[])) {
          ok.add(x.toString());
        }
        for (final x in (r['bad'] as List? ?? const <dynamic>[])) {
          bad.add(x.toString());
        }
      }
      onDone(ok, bad);
      final done = ok.union(bad);
      if (done.isEmpty) return; // لم يُقبل شيء؛ نتوقف كي لا ندور بلا نهاية
      outbox.removeWhere((o) => o['k'] == kind && done.contains((o['d'] as Map)['id'].toString()));
      await _saveOutbox();
      notifyListeners();
    }
  }

  Future<void> bootstrap() async {
    final r = await api.rpc('w_bootstrap');
    if (r is! Map) throw ApiError('bad_bootstrap');
    _applySnapshot(Map<String, dynamic>.from(r));
    await _persistCache();
  }

  void _applySnapshot(Map<String, dynamic> r, {bool fromCache = false}) {
    worker = r['worker'] is Map ? Map<String, dynamic>.from(r['worker'] as Map) : <String, dynamic>{};
    settings = r['settings'] is Map ? Map<String, dynamic>.from(r['settings'] as Map) : <String, dynamic>{};
    today = (r['today'] ?? ymd(DateTime.now())).toString();
    shops = (r['shops'] as List? ?? const <dynamic>[]).whereType<Map>().map((e) => Shop.fromJson(Map<String, dynamic>.from(e))).toList();
    products = (r['products'] as List? ?? const <dynamic>[]).whereType<Map>().map((e) => Product.fromJson(Map<String, dynamic>.from(e))).toList();
    tasks = (r['tasks'] as List? ?? const <dynamic>[]).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    offers = (r['offers'] as List? ?? const <dynamic>[]).whereType<Map>().map((e) => Offer.fromJson(Map<String, dynamic>.from(e))).toList();
    best = (r['best'] as List? ?? const <dynamic>[]).map((e) => e.toString()).toList();
    _van = <String, double>{};
    final v = r['van'];
    if (v is Map) v.forEach((k, x) => _van[k.toString()] = toD(x));
    _bal = <String, double>{};
    final b = r['balances'];
    if (b is Map) b.forEach((k, x) => _bal[k.toString()] = toD(x));

    final pendingS = sales.where((s) => s.pending).toList();
    final pendingP = payments.where((p) => p.pending).toList();
    final srv = (r['sales'] as List? ?? const <dynamic>[]).whereType<Map>().map((e) => SaleRec.fromJson(Map<String, dynamic>.from(e))).toList();
    final srvP = (r['payments'] as List? ?? const <dynamic>[]).whereType<Map>().map((e) => PayRec.fromJson(Map<String, dynamic>.from(e))).toList();
    if (!fromCache) {
      // لقطة قديمة قد تعيد عملية حذفها العامل قبل لحظات؛ نتجاهلها (دقيقتان فقط حتى لا نخفي ما يستعيده المالك)
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      _selfDeleted.removeWhere((k, t) => nowMs - t > 120000);
      srv.removeWhere((x) => _selfDeleted.containsKey(x.id));
      srvP.removeWhere((x) => _selfDeleted.containsKey(x.id));
    }
    if (fromCache) {
      sales = srv;
      payments = srvP;
    } else {
      final ids = srv.map((s) => s.id).toSet();
      final pids = srvP.map((s) => s.id).toSet();
      // عملية وصلت للخادم سابقًا ثم اختفت من لقطته = حذفها المالك. نُعلم العامل بذلك (آخر 40 يومًا فقط لأن الخادم يرسل 45).
      final horizon = DateTime.now().millisecondsSinceEpoch - 40 * 86400000;
      for (final s in sales) {
        if (!s.pending && s.ts > horizon && !ids.contains(s.id)) {
          final t = 'وصل ${s.receiptNo.isEmpty ? 'تسليم' : s.receiptNo} — ${money(s.total)} $currency';
          if (!removedNotes.contains(t)) removedNotes.add(t);
        }
      }
      for (final p in payments) {
        if (!p.pending && p.ts > horizon && !pids.contains(p.id)) {
          final t = 'سند ${p.receiptNo.isEmpty ? 'قبض' : p.receiptNo} — ${money(p.amount)} $currency';
          if (!removedNotes.contains(t)) removedNotes.add(t);
        }
      }
      sales = <SaleRec>[...srv, ...pendingS.where((s) => !ids.contains(s.id))];
      payments = <PayRec>[...srvP, ...pendingP.where((s) => !pids.contains(s.id))];
    }
    sales.sort((a, b2) => b2.ts.compareTo(a.ts));
    payments.sort((a, b2) => b2.ts.compareTo(a.ts));
  }

  Future<void> _persistCache() {
    return disk.write('cache', <String, dynamic>{
      'worker': worker,
      'settings': settings,
      'today': today,
      'shops': shops.map((s) => s.toJson()).toList(),
      'products': products.map((p) => p.toJson()).toList(),
      'tasks': tasks,
      'offers': offers.map((o) => o.toJson()).toList(),
      'best': best,
      'van': _van,
      'balances': _bal,
      'sales': sales.map((s) => s.toJson()).toList(),
      'payments': payments.map((p) => p.toJson()).toList(),
    });
  }

  // ───────── قراءات مشتقة ─────────
  String get workerName => toS(worker['name']);
  String get workerId => toS(worker['id']);
  String get currency => toS(settings['currency']).isEmpty ? 'دج' : toS(settings['currency']);
  Map<String, dynamic> get business => settings['business'] is Map ? Map<String, dynamic>.from(settings['business'] as Map) : <String, dynamic>{};
  bool get priceEditable => settings['workerPriceEdit'] != false;

  Shop? shopById(String id) {
    for (final s in shops) {
      if (s.id == id) return s;
    }
    return null;
  }

  /// محلات هذا المول
  List<Shop> storesOf(String mallId) => shops.where((s) => s.parentId == mallId).toList();

  /// دين المول = مجموع ديون محلاته (+ دينه هو إن وُجد)
  double mallBalance(String mallId) {
    var b = balanceOf(mallId);
    for (final s in shops) {
      if (s.parentId == mallId) b += balanceOf(s.id);
    }
    return b;
  }

  /// اسم المكان كما يظهر في الوصل: «المحل — داخل المول (الطابق/الرقم)»
  String placeName(Shop? s) {
    if (s == null) return '—';
    if (s.parentId.isEmpty) return s.name;
    final mall = shopById(s.parentId);
    if (mall == null) return s.name;
    final u = s.unit.isEmpty ? '' : ' · ${s.unit}';
    return '${s.name} (داخل ${mall.name}$u)';
  }

  Product? productById(String id) {
    for (final p in products) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// يضبط الكمية الموجودة فعلًا في السيارة لأصناف (يحتاج إنترنت). [want] = {معرّف المنتج: الكمية الجديدة}.
  Future<void> setVan(Map<String, double> want) async {
    if (!linked || want.isEmpty) return;
    final items = <Map<String, dynamic>>[];
    want.forEach((pid, q) {
      // مبيعات لم تصل للخادم بعد تُخصم محليًا فقط؛ نضيفها للهدف كي لا تُخصم مرتين
      final pending = (_van[pid] ?? 0) - vanQty(pid);
      items.add(<String, dynamic>{'pid': pid, 'qty': (q < 0 ? 0 : q) + (pending > 0 ? pending : 0)});
    });
    final r = await api.rpc('w_set_van', <String, dynamic>{'p_items': items, 'p_op': uid('v')});
    if (r is Map && r['van'] is Map) {
      _van = <String, double>{};
      (r['van'] as Map).forEach((k, x) => _van[k.toString()] = toD(x));
      await _persistCache();
      notifyListeners();
    }
  }

  // ───────── الصندوق: عدد القطع ─────────
  /// عدد القطع في صندوق هذا المنتج: ما حدّده المالك، وإلا ما كتبه العامل على هذا الجهاز (0 = غير معروف)
  double boxOf(Product p) {
    if (p.hasBox) return p.perBox;
    final m = prefs['boxN'];
    if (m is Map) {
      final v = toD(m[p.id]);
      if (v >= 2) return v;
    }
    return 0;
  }

  Future<void> setBoxOf(String pid, double n) async {
    final m = prefs['boxN'] is Map ? Map<String, dynamic>.from(prefs['boxN'] as Map) : <String, dynamic>{};
    if (n >= 2) {
      m[pid] = n;
    } else {
      m.remove(pid);
    }
    await setPref('boxN', m);
  }

  // ───────── حذف عملية ─────────
  final Map<String, int> _selfDeleted = <String, int>{};

  /// هل يسمح المالك للعامل بحذف عملياته؟ (الافتراضي نعم)
  bool get canDelete => settings['workerDelete'] != false;

  static const int _delWindowMs = 24 * 3600 * 1000;

  /// تُحذف العملية التي لم تُرسل بعد دائمًا؛ والمرسلة خلال 24 ساعة إن سمح المالك
  bool canDeleteSale(SaleRec s) => s.pending || (canDelete && DateTime.now().millisecondsSinceEpoch - s.ts < _delWindowMs);
  bool canDeletePay(PayRec p) => p.pending || (canDelete && DateTime.now().millisecondsSinceEpoch - p.ts < _delWindowMs);

  /// يحذف وصل تسليم أو سند قبض سجّله العامل. تعود الكميات إلى سيارته ويُعاد حساب الدين.
  /// المرسل للخادم يحتاج إنترنت؛ وغير المرسل يُحذف محليًا فقط.
  Future<void> deleteOp({SaleRec? sale, PayRec? pay}) async {
    if (sale == null && pay == null) return;
    final id = sale?.id ?? pay!.id;
    // إن كانت المزامنة جارية قد تكون العملية في طريقها للخادم الآن؛ ننتظر لحظات لنعرف حالتها
    if (syncing) {
      for (var i = 0; i < 40 && syncing; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
    }
    final pending = sale != null ? sale.pending : pay!.pending;
    if (!pending) {
      await api.rpc('w_delete_op', <String, dynamic>{'p_kind': sale != null ? 'sale' : 'pay', 'p_id': id});
      // نُحدّث الكميات والدين فورًا؛ اللقطة التالية من الخادم تؤكدها
      if (sale != null) {
        for (final l in sale.lines) {
          _van[l.pid] = (_van[l.pid] ?? 0) + l.qty;
        }
        _bal[sale.shopId] = (_bal[sale.shopId] ?? 0) - (sale.total - sale.paid);
      } else {
        _bal[pay!.shopId] = (_bal[pay.shopId] ?? 0) + pay.amount;
      }
    }
    _selfDeleted[id] = DateTime.now().millisecondsSinceEpoch;
    outbox.removeWhere((o) => (o['k'] == 'sale' || o['k'] == 'pay') && (o['d'] as Map)['id'].toString() == id);
    sales.removeWhere((x) => x.id == id);
    payments.removeWhere((x) => x.id == id);
    await _saveOutbox();
    await _persistCache();
    notifyListeners();
    if (!pending) unawaited(sync());
  }

  void clearRemovedNotes() {
    if (removedNotes.isEmpty) return;
    removedNotes = <String>[];
    notifyListeners();
  }

  double vanQty(String pid) {
    var q = _van[pid] ?? 0;
    for (final s in sales) {
      if (!s.pending) continue;
      for (final l in s.lines) {
        if (l.pid == pid) q -= l.qty;
      }
    }
    return q;
  }

  double balanceOf(String shopId) {
    var b = _bal[shopId] ?? 0;
    for (final s in sales) {
      if (s.pending && s.shopId == shopId) b += s.total - s.paid;
    }
    for (final p in payments) {
      if (p.pending && p.shopId == shopId) b -= p.amount;
    }
    return (b * 100).roundToDouble() / 100;
  }

  /// سعر القائمة لهذا المحل (سعر خاص إن وُجد)
  double priceFor(Shop s, Product p) => s.overrides[p.id] ?? p.price;

  bool _isToday(int ts) => ymd(DateTime.fromMillisecondsSinceEpoch(ts)) == ymd(DateTime.now());
  List<SaleRec> get salesToday => sales.where((s) => _isToday(s.ts)).toList();
  List<PayRec> get paymentsToday => payments.where((p) => _isToday(p.ts)).toList();
  double get soldToday => salesToday.fold<double>(0, (a, s) => a + s.total);
  double get cashToday => salesToday.fold<double>(0, (a, s) => a + s.paid) + paymentsToday.fold<double>(0, (a, p) => a + p.amount);
  int get pendingCount => outbox.length + (fixQueue.isEmpty ? 0 : 1);

  /// مبيعات آخر 7 أيام (الأقدم أولًا، واليوم أخيرًا) لرسوم الرئيسية
  List<double> weekTotals() {
    final now = DateTime.now();
    final t0 = DateTime(now.year, now.month, now.day);
    final out = List<double>.filled(7, 0);
    for (final s in sales) {
      final d = DateTime.fromMillisecondsSinceEpoch(s.ts);
      final diff = t0.difference(DateTime(d.year, d.month, d.day)).inDays;
      if (diff >= 0 && diff < 7) out[6 - diff] += s.total;
    }
    return out;
  }

  /// أوقات تسليمات آخر 60 دقيقة (لرسم النبض)
  List<DateTime> recentEvents() {
    final cut = DateTime.now().subtract(const Duration(minutes: 60));
    final out = <DateTime>[];
    for (final s in sales) {
      if (s.time.isAfter(cut)) out.add(s.time);
    }
    for (final p in payments) {
      if (p.time.isAfter(cut)) out.add(p.time);
    }
    return out;
  }

  // ───────── عمليات ─────────
  String _nextReceiptNo() {
    final id = workerId;
    final tail = id.length > 3 ? id.substring(id.length - 3).toUpperCase() : id.toUpperCase();
    final now = DateTime.now();
    final day = '${two(now.month)}${two(now.day)}';
    // الرقم التالي = أكبر رقم صدر اليوم + 1، حتى لو حُذفت عملية لاحقًا؛ فلا يتكرر رقم وصل أبدًا
    var n = prefs['rcDay'] == day ? toD(prefs['rcN']).toInt() : 0;
    final all = <String>[for (final x in sales) x.receiptNo, for (final x in payments) x.receiptNo];
    for (final r in all) {
      final i = r.lastIndexOf('-');
      if (i < 0 || !r.contains('-$day-')) continue;
      final k = int.tryParse(r.substring(i + 1)) ?? 0;
      if (k > n) n = k;
    }
    n += 1;
    prefs['rcDay'] = day;
    prefs['rcN'] = n;
    unawaited(disk.write('prefs', prefs));
    return '$tail-$day-${two(n)}';
  }

  Fix? get _here => lastFix.value;

  /// العروض السارية الآن (العامل دون اتصال يطبّقها بالساعة المحلية)
  List<Offer> get liveOffers {
    final now = DateTime.now().millisecondsSinceEpoch;
    return offers.where((o) => o.liveAt(now)).toList();
  }

  SaleRec addSale(Shop shop, List<Line> lines, double paid, {String orderId = ''}) {
    final f = _here;
    final s = SaleRec(
      id: uid('t'),
      ts: DateTime.now().millisecondsSinceEpoch,
      shopId: shop.id,
      lines: lines,
      paid: paid,
      receiptNo: _nextReceiptNo(),
      balBefore: balanceOf(shop.id),
      lat: f?.lat ?? 0,
      lng: f?.lng ?? 0,
      orderId: orderId,
      pending: true,
    );
    sales.insert(0, s);
    outbox.add(<String, dynamic>{'k': 'sale', 'd': s.toPush()});
    _afterWrite();
    return s;
  }

  PayRec addPayment(Shop shop, double amount) {
    final f = _here;
    final p = PayRec(
      id: uid('c'),
      ts: DateTime.now().millisecondsSinceEpoch,
      shopId: shop.id,
      amount: amount,
      receiptNo: _nextReceiptNo(),
      balBefore: balanceOf(shop.id),
      lat: f?.lat ?? 0,
      lng: f?.lng ?? 0,
      pending: true,
    );
    payments.insert(0, p);
    outbox.add(<String, dynamic>{'k': 'pay', 'd': p.toPush()});
    _afterWrite();
    return p;
  }

  Shop addShop({
    required String name,
    String owner = '',
    String phone = '',
    String address = '',
    required double lat,
    required double lng,
    String kind = 'shop',
    String parentId = '',
    String unit = '',
  }) {
    final k = kind;
    final par = k == 'mall' ? '' : parentId;
    final s = Shop(id: uid('s'), name: name, owner: owner, phone: phone, address: address, lat: lat, lng: lng, mine: true, kind: k, parentId: par, unit: unit);
    shops.add(s);
    outbox.add(<String, dynamic>{
      'k': 'shop',
      'd': <String, dynamic>{
        'id': s.id,
        'name': name,
        'owner': owner,
        'phone': phone,
        'address': address,
        'lat': lat,
        'lng': lng,
        'kind': k,
        if (par.isNotEmpty) 'parentId': par,
        if (unit.isNotEmpty) 'unit': unit,
      }
    });
    _afterWrite();
    return s;
  }

  void setTaskStatus(String taskId, String status) {
    tasks = tasks.map((t) => t['id'] == taskId ? <String, dynamic>{...t, 'status': status} : t).toList();
    outbox.add(<String, dynamic>{'k': 'task', 'd': <String, dynamic>{'day': today, 'id': taskId, 'status': status}});
    _afterWrite();
  }

  Future<void> setShift(bool on) async {
    await setPref('shiftOn', on);
    outbox.add(<String, dynamic>{'k': 'shift', 'd': <String, dynamic>{'on': on, 'ts': DateTime.now().millisecondsSinceEpoch}});
    _afterWrite();
  }

  void _afterWrite() {
    pulseKick.value++;
    _saveOutbox();
    _persistCache();
    notifyListeners();
    unawaited(sync());
  }

  /// يُستدعى من المتتبّع: قراءة موقع جديدة
  void onFix(Fix f, {required bool record}) {
    lastFix.value = f;
    if (!record) return;
    if (fixQueue.isNotEmpty) {
      final last = fixQueue.last;
      final dt = f.ts - (last['ts'] as int);
      final dd = hav(toD(last['lat']), toD(last['lng']), f.lat, f.lng);
      if (dt < 10000 && dd < 15) return;
    }
    fixQueue.add(<String, dynamic>{...f.toJson(), 'state': 'shift'});
    if (fixQueue.length > 3000) fixQueue.removeRange(0, fixQueue.length - 3000);
    disk.write('fixes', fixQueue);
    if (fixQueue.length % 6 == 0) unawaited(sync());
  }

  bool get configured => cloudConfigured;
}
