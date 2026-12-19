import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:maplibre_gl/maplibre_gl.dart'
    show
        AttributionButtonPosition,
        CameraPosition,
        CameraUpdate,
        CircleLayerProperties,
        FillExtrusionLayerProperties,
        LatLng,
        LatLngBounds,
        LineLayerProperties,
        MapLibreMap,
        MapLibreMapController,
        SymbolLayerProperties;

import 'ctx.dart';
import 'haptics.dart';
import 'kinds.dart';
import 'io.dart';
import 'models.dart' show Shop;
import 'pulse.dart';
import 'sell.dart';
import 'shops.dart' show showShopSheet;
import 'state.dart';
import 'theme.dart';
import 'tracker.dart';
import 'util.dart';
import 'widgets.dart';

const String _kStyle = 'https://tiles.openfreemap.org/styles/dark';
const Map<String, dynamic> _kEmpty = <String, dynamic>{'type': 'FeatureCollection', 'features': <dynamic>[]};
const int _kTrailLifeMs = 8 * 60 * 1000;

class _TP {
  final double lat;
  final double lng;
  final int ts;
  const _TP(this.lat, this.lng, this.ts);
}

class _Step {
  final String type;
  final String mod;
  final String name;
  final int? exit;
  final double lat;
  final double lng;
  final double dist;
  int ri = 0; // أقرب رأس على المسار
  _Step(this.type, this.mod, this.name, this.exit, this.lat, this.lng, this.dist);
}

/// الخريطة: شبه ثلاثية الأبعاد تميل وتدور مع حركتك، وأثر متوهج يتلاشى، وملاحة إلى المحل.
class MapScreen extends StatefulWidget {
  const MapScreen({super.key, this.destination});
  final Shop? destination;

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> with WidgetsBindingObserver {
  MapLibreMapController? _c;
  Ctx? _ctx;
  AppState get _st => _ctx!.st;

  bool _styleReady = false;
  String? _mapErr;
  bool _slowStyle = false;
  Timer? _slowTimer;

  Shop? _dest;
  bool _follow = true;
  bool _tilt = true;
  int _progUntil = 0;
  int _lastCam = 0;
  double _bearing = 0;
  bool _firstFix = false;
  Fix? _fix;

  final List<_TP> _trail = <_TP>[];
  Timer? _trailTimer;

  List<List<double>> _route = <List<double>>[];
  List<double> _cum = <double>[];
  double _routeDist = 0;
  double _routeDur = 0;
  List<_Step> _steps = <_Step>[];
  int _prog = 0;
  bool _loadingRoute = false;
  bool _straight = false;
  String? _routeErr;
  int _offCount = 0;
  int _lastRoute = 0;
  bool _arrived = false;

  Timer? _pulse;
  bool _pulseBusy = false;
  double _phase = 0;

  @override
  void initState() {
    super.initState();
    _dest = widget.destination;
    WidgetsBinding.instance.addObserver(this);
    _slowTimer = Timer(const Duration(seconds: 14), () {
      if (mounted && !_styleReady) setState(() => _slowStyle = true);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ctx != null) return;
    _ctx = Ctx.of(context);
    _fix = _st.lastFix.value;
    _st.lastFix.addListener(_onFix);
    _st.addListener(_onSt);
    _ctx!.tracker.setUi(true).then((_) {
      if (mounted) setState(() {});
    });
    if (_dest != null && _fix != null) _fetchRoute();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _slowTimer?.cancel();
    _pulse?.cancel();
    _trailTimer?.cancel();
    final c = _ctx;
    if (c != null) {
      c.st.lastFix.removeListener(_onFix);
      c.st.removeListener(_onSt);
      c.tracker.setUi(false);
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) {
      if (_styleReady) _startPulse();
    } else if (s == AppLifecycleState.paused) {
      _pulse?.cancel();
    }
  }

  // ───────────────────────── الطبقات ─────────────────────────
  Future<void> _onStyle() async {
    final c = _c;
    if (c == null || _styleReady) return;
    var fails = 0;
    Future<void> guard(Future<void> Function() f) async {
      try {
        await f();
      } catch (_) {
        fails++;
      }
    }

    await guard(() => c.addGeoJsonSource('route', _kEmpty));
    await guard(() => c.addGeoJsonSource('shops', _kEmpty));
    await guard(() => c.addGeoJsonSource('trail', _kEmpty));
    await guard(() => c.addGeoJsonSource('me', _kEmpty));

    // مبانٍ ثلاثية الأبعاد (إن توفّرت في بيانات الخريطة)
    try {
      await c.addFillExtrusionLayer(
        'openmaptiles',
        'bld3d',
        FillExtrusionLayerProperties(
          fillExtrusionColor: '#2A1B4D',
          fillExtrusionHeight: <dynamic>[
            'coalesce',
            <dynamic>['get', 'render_height'],
            8
          ],
          fillExtrusionBase: <dynamic>[
            'coalesce',
            <dynamic>['get', 'render_min_height'],
            0
          ],
          fillExtrusionOpacity: 0.7,
        ),
        sourceLayer: 'building',
        minzoom: 14.5,
      );
    } catch (_) {}

    await guard(() => c.addLineLayer('route', 'route-casing', LineLayerProperties(lineColor: '#14062E', lineWidth: 10.0, lineOpacity: 0.92, lineCap: 'round', lineJoin: 'round')));
    await guard(() => c.addLineLayer('route', 'route-line', LineLayerProperties(lineColor: '#C084FC', lineWidth: 5.5, lineCap: 'round', lineJoin: 'round')));

    await guard(() => c.addCircleLayer(
          'shops',
          'shops-c',
          CircleLayerProperties(
            circleRadius: <dynamic>[
              'case',
              <dynamic>['get', 'target'],
              10,
              <dynamic>['==', <dynamic>['get', 'kind'], 'mall'],
              9,
              6.5
            ],
            circleColor: <dynamic>[
              'case',
              <dynamic>['get', 'target'],
              '#FFFFFF',
              <dynamic>['get', 'visited'],
              '#34D399',
              kindColorExpr()
            ],
            circleStrokeColor: '#F3EEFF',
            circleStrokeWidth: 1.6,
            circleOpacity: 0.95,
          ),
        ));
    await guard(() => c.addSymbolLayer(
          'shops',
          'shops-l',
          SymbolLayerProperties(
            textField: <dynamic>['get', 'name'],
            textFont: <dynamic>['Noto Sans Regular'],
            textSize: 11.5,
            textColor: '#F3EEFF',
            textHaloColor: '#07030F',
            textHaloWidth: 1.6,
            textOffset: <dynamic>[0, 1.1],
            textAnchor: 'top',
            textOptional: true,
          ),
          minzoom: 13.5,
        ));

    // الأثر المتوهج: هالة عريضة ضبابية + قلب رفيع، والعمر يحدّد الشفافية واللون
    await guard(() => c.addLineLayer(
          'trail',
          'trail-glow',
          LineLayerProperties(
            lineColor: '#C084FC',
            lineWidth: 15.0,
            lineBlur: 9.0,
            lineCap: 'round',
            lineJoin: 'round',
            lineOpacity: <dynamic>[
              'interpolate',
              <dynamic>['linear'],
              <dynamic>['get', 'age'],
              0,
              0.55,
              1,
              0
            ],
          ),
        ));
    await guard(() => c.addLineLayer(
          'trail',
          'trail-core',
          LineLayerProperties(
            lineColor: <dynamic>[
              'interpolate',
              <dynamic>['linear'],
              <dynamic>['get', 'age'],
              0,
              '#FFFFFF',
              1,
              '#7C3AED'
            ],
            lineWidth: 3.6,
            lineCap: 'round',
            lineJoin: 'round',
            lineOpacity: <dynamic>[
              'interpolate',
              <dynamic>['linear'],
              <dynamic>['get', 'age'],
              0,
              1,
              1,
              0.04
            ],
          ),
        ));

    await guard(() => c.addCircleLayer('me', 'me-halo', CircleLayerProperties(circleRadius: 20.0, circleColor: '#C084FC', circleOpacity: 0.3, circleBlur: 0.7)));
    await guard(() => c.addCircleLayer('me', 'me-dot', CircleLayerProperties(circleRadius: 8.0, circleColor: '#FFFFFF', circleStrokeColor: '#8B5CF6', circleStrokeWidth: 3.5)));

    if (!mounted) return;
    if (fails > 6) {
      setState(() => _mapErr = 'تعذّر تجهيز طبقات الخريطة');
      return;
    }
    setState(() {
      _styleReady = true;
      _slowStyle = false;
    });
    _pushAll();
    _startPulse();
    _trailTimer?.cancel();
    _trailTimer = Timer.periodic(const Duration(seconds: 3), (_) => _pushTrail());
  }

  Future<void> _set(String id, Map<String, dynamic> data) async {
    final c = _c;
    if (c == null || !_styleReady) return;
    try {
      await c.setGeoJsonSource(id, data);
    } catch (_) {}
  }

  void _pushAll() {
    _pushShops();
    _pushRoute();
    _pushTrail();
    _pushMe();
  }

  void _pushShops() {
    final visited = _st.salesToday.map((s) => s.shopId).toSet();
    _set('shops', <String, dynamic>{
      'type': 'FeatureCollection',
      'features': <dynamic>[
        for (final s in _st.shops)
          // محلات المول لا تُرسم (المول وحده يظهر) إلا إن كانت هي الوجهة
          if (s.hasLocation && (s.parentId.isEmpty || _dest?.id == s.id))
            <String, dynamic>{
              'type': 'Feature',
              'properties': <String, dynamic>{'id': s.id, 'name': s.name, 'kind': s.kind, 'visited': visited.contains(s.id), 'target': _dest?.id == s.id},
              'geometry': <String, dynamic>{
                'type': 'Point',
                'coordinates': <double>[s.lng, s.lat]
              },
            },
      ],
    });
  }

  void _pushRoute() {
    if (_route.length < 2) {
      _set('route', _kEmpty);
      return;
    }
    _set('route', <String, dynamic>{
      'type': 'FeatureCollection',
      'features': <dynamic>[
        <String, dynamic>{
          'type': 'Feature',
          'properties': <String, dynamic>{},
          'geometry': <String, dynamic>{
            'type': 'LineString',
            'coordinates': <dynamic>[for (final p in _route) <double>[p[1], p[0]]],
          },
        },
      ],
    });
  }

  void _pushTrail() {
    _pruneTrail();
    if (_trail.length < 2) {
      _set('trail', _kEmpty);
      return;
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    final feats = <dynamic>[];
    for (var i = 1; i < _trail.length; i++) {
      final a = _trail[i - 1];
      final b = _trail[i];
      final age = ((now - (a.ts + b.ts) / 2) / _kTrailLifeMs).clamp(0.0, 1.0);
      feats.add(<String, dynamic>{
        'type': 'Feature',
        'properties': <String, dynamic>{'age': age},
        'geometry': <String, dynamic>{
          'type': 'LineString',
          'coordinates': <dynamic>[
            <double>[a.lng, a.lat],
            <double>[b.lng, b.lat]
          ],
        },
      });
    }
    _set('trail', <String, dynamic>{'type': 'FeatureCollection', 'features': feats});
  }

  void _pruneTrail() {
    final cut = DateTime.now().millisecondsSinceEpoch - _kTrailLifeMs;
    while (_trail.isNotEmpty && _trail.first.ts < cut) {
      _trail.removeAt(0);
    }
  }

  void _pushMe() {
    final f = _fix;
    if (f == null) {
      _set('me', _kEmpty);
      return;
    }
    _set('me', <String, dynamic>{
      'type': 'FeatureCollection',
      'features': <dynamic>[
        <String, dynamic>{
          'type': 'Feature',
          'properties': <String, dynamic>{},
          'geometry': <String, dynamic>{
            'type': 'Point',
            'coordinates': <double>[f.lng, f.lat]
          },
        },
      ],
    });
  }

  // نبض الهالة حول موقعك على إيقاع «لَب–دَب»
  double _beat(double p) {
    double b(double c, double w) {
      var d = (p - c).abs();
      if (d > 0.5) d = 1 - d;
      return math.exp(-(d * d) / (w * w));
    }

    return math.min(1.0, b(0.08, 0.06) + 0.65 * b(0.30, 0.06));
  }

  void _startPulse() {
    _pulse?.cancel();
    var fails = 0;
    _pulse = Timer.periodic(const Duration(milliseconds: 80), (_) async {
      final c = _c;
      if (c == null || !_styleReady || _pulseBusy || _fix == null) return;
      _pulseBusy = true;
      _phase = (_phase + 0.08 / 1.15) % 1.0;
      final k = _beat(_phase);
      try {
        await c.setLayerProperties('me-halo', CircleLayerProperties(circleRadius: 13.0 + 24.0 * k, circleOpacity: 0.10 + 0.42 * k));
        fails = 0;
      } catch (_) {
        if (++fails > 3) _pulse?.cancel();
      }
      _pulseBusy = false;
    });
  }

  // ───────────────────────── الموقع والكاميرا ─────────────────────────
  void _onSt() {
    if (_styleReady) _pushShops();
  }

  void _onFix() {
    final f = _st.lastFix.value;
    if (f == null) return;
    _fix = f;
    if (_trail.isEmpty || hav(_trail.last.lat, _trail.last.lng, f.lat, f.lng) > 4) {
      _trail.add(_TP(f.lat, f.lng, f.ts));
    }
    if (_styleReady) {
      _pushMe();
      _pushTrail();
    }
    _nav(f);
    final first = !_firstFix;
    _firstFix = true;
    _camera(f, force: first);
    if (mounted) setState(() {});
  }

  void _markProg(int ms) {
    _progUntil = DateTime.now().millisecondsSinceEpoch + ms + 450;
  }

  Future<void> _anim(CameraUpdate u, int ms) async {
    final c = _c;
    if (c == null) return;
    _markProg(ms);
    try {
      await c.animateCamera(u, duration: Duration(milliseconds: ms));
    } catch (_) {}
  }

  void _camera(Fix f, {bool force = false}) {
    if (_c == null || !_follow) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (!force && now - _lastCam < 800) return;
    _lastCam = now;
    final sp = f.speed;
    if (sp > 1.5) {
      final d = ((f.heading - _bearing + 540) % 360) - 180;
      _bearing = (_bearing + d * 0.5 + 360) % 360;
    }
    final zoom = sp < 3 ? 17.2 : (sp < 8 ? 16.7 : (sp < 15 ? 16.0 : 15.4));
    final ahead = _tilt ? math.min(220.0, 40 + sp * 8) : 0.0;
    final t = ahead > 0 ? destination(f.lat, f.lng, _bearing, ahead) : <double>[f.lat, f.lng];
    unawaited(_anim(CameraUpdate.newCameraPosition(CameraPosition(target: LatLng(t[0], t[1]), zoom: zoom, bearing: _bearing, tilt: _tilt ? 58.0 : 0.0)), force ? 1400 : 900));
  }

  void _onCamMove() {
    if (_follow && DateTime.now().millisecondsSinceEpoch > _progUntil) {
      if (mounted) setState(() => _follow = false);
    }
  }

  void _recenter() {
    Hx.tap();
    setState(() => _follow = true);
    final f = _fix;
    if (f != null) _camera(f, force: true);
  }

  void _toggleTilt() {
    Hx.tap();
    setState(() => _tilt = !_tilt);
    final f = _fix;
    if (f != null) {
      _follow = true;
      _camera(f, force: true);
    }
  }

  void _overview() {
    Hx.tap();
    final pts = <List<double>>[];
    if (_route.isNotEmpty) {
      pts.addAll(_route);
    } else {
      final d = _dest;
      if (d != null) pts.add(<double>[d.lat, d.lng]);
    }
    final f = _fix;
    if (f != null) pts.add(<double>[f.lat, f.lng]);
    if (pts.length < 2) return;
    var minLat = 90.0, maxLat = -90.0, minLng = 180.0, maxLng = -180.0;
    for (final p in pts) {
      minLat = math.min(minLat, p[0]);
      maxLat = math.max(maxLat, p[0]);
      minLng = math.min(minLng, p[1]);
      maxLng = math.max(maxLng, p[1]);
    }
    setState(() => _follow = false);
    unawaited(_anim(CameraUpdate.newLatLngBounds(LatLngBounds(southwest: LatLng(minLat, minLng), northeast: LatLng(maxLat, maxLng)), left: 60, top: 220, right: 60, bottom: 200), 900));
  }

  // ───────────────────────── الملاحة ─────────────────────────
  void _setDest(Shop s) {
    setState(() {
      _dest = s;
      _route = <List<double>>[];
      _cum = <double>[];
      _steps = <_Step>[];
      _prog = 0;
      _arrived = false;
      _straight = false;
      _routeErr = null;
      _follow = true;
    });
    _pushRoute();
    _pushShops();
    final f = _fix;
    if (f != null) {
      _fetchRoute();
      _camera(f, force: true);
    } else if (s.hasLocation) {
      unawaited(_anim(CameraUpdate.newLatLngZoom(LatLng(s.lat, s.lng), 15.5), 900));
    }
  }

  void _clearDest() {
    Hx.tap();
    setState(() {
      _dest = null;
      _route = <List<double>>[];
      _cum = <double>[];
      _steps = <_Step>[];
      _arrived = false;
      _routeErr = null;
    });
    _pushRoute();
    _pushShops();
  }

  Future<void> _fetchRoute() async {
    final d = _dest;
    final f = _fix;
    if (d == null || f == null || !d.hasLocation || _loadingRoute) return;
    _loadingRoute = true;
    _lastRoute = DateTime.now().millisecondsSinceEpoch;
    if (mounted) setState(() => _routeErr = null);
    try {
      final uri = Uri.parse('https://router.project-osrm.org/route/v1/driving/${f.lng},${f.lat};${d.lng},${d.lat}?overview=full&geometries=geojson&steps=true');
      final r = await http.get(uri).timeout(const Duration(seconds: 12));
      if (r.statusCode != 200) throw Exception('http ${r.statusCode}');
      final j = jsonDecode(r.body);
      final rt = (j['routes'] as List).first as Map;
      final coords = (rt['geometry']['coordinates'] as List);
      final pts = <List<double>>[for (final p in coords) <double>[toD((p as List)[1]), toD(p[0])]];
      if (pts.length < 2) throw Exception('empty');
      final cum = <double>[0];
      for (var i = 1; i < pts.length; i++) {
        cum.add(cum.last + hav(pts[i - 1][0], pts[i - 1][1], pts[i][0], pts[i][1]));
      }
      final steps = <_Step>[];
      var acc = 0.0;
      for (final leg in (rt['legs'] as List)) {
        for (final s in ((leg as Map)['steps'] as List)) {
          final m = (s as Map)['maneuver'] as Map;
          final loc = m['location'] as List;
          final st = _Step(toS(m['type']), toS(m['modifier']), toS(s['name']), m['exit'] is num ? (m['exit'] as num).toInt() : null, toD(loc[1]), toD(loc[0]), toD(s['distance']));
          st.ri = _lowerBound(cum, acc);
          acc += st.dist;
          steps.add(st);
        }
      }
      if (!mounted) return;
      setState(() {
        _route = pts;
        _cum = cum;
        _routeDist = toD(rt['distance']);
        _routeDur = toD(rt['duration']);
        _steps = steps;
        _prog = 0;
        _straight = false;
        _offCount = 0;
      });
      _pushRoute();
    } catch (_) {
      if (!mounted) return;
      // دون إنترنت: خط مستقيم إلى المحل مع المسافة والاتجاه
      setState(() {
        _route = <List<double>>[
          <double>[f.lat, f.lng],
          <double>[d.lat, d.lng]
        ];
        _cum = <double>[0, hav(f.lat, f.lng, d.lat, d.lng)];
        _routeDist = _cum.last;
        _routeDur = _cum.last / 8.0;
        _steps = <_Step>[];
        _prog = 0;
        _straight = true;
        _routeErr = 'لا يوجد اتصال — خط مستقيم إلى المحل';
      });
      _pushRoute();
    } finally {
      _loadingRoute = false;
    }
  }

  int _lowerBound(List<double> a, double v) {
    var lo = 0, hi = a.length - 1;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (a[mid] < v) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return lo;
  }

  double _segDist(double lat, double lng, List<double> a, List<double> b) {
    final k = math.cos(lat * math.pi / 180);
    final ax = (a[1] - lng) * 111320 * k, ay = (a[0] - lat) * 110540;
    final bx = (b[1] - lng) * 111320 * k, by = (b[0] - lat) * 110540;
    final dx = bx - ax, dy = by - ay;
    final l2 = dx * dx + dy * dy;
    var t = l2 == 0 ? 0.0 : ((-ax) * dx + (-ay) * dy) / l2;
    t = t.clamp(0.0, 1.0);
    final px = ax + t * dx, py = ay + t * dy;
    return math.sqrt(px * px + py * py);
  }

  /// أقرب مقطع من المسار (يعيد فهرس بدايته والمسافة)
  (int, double) _nearestSeg(double lat, double lng) {
    var best = double.infinity;
    var bi = _prog;
    void scan(int from, int to) {
      for (var i = from; i < to; i++) {
        final d = _segDist(lat, lng, _route[i], _route[i + 1]);
        if (d < best) {
          best = d;
          bi = i;
        }
      }
    }

    final n = _route.length - 1;
    scan(math.max(0, _prog - 5), math.min(n, _prog + 120));
    if (best > 80) scan(0, n);
    return (bi, best);
  }

  void _nav(Fix f) {
    final d = _dest;
    if (d == null || !d.hasLocation || _arrived) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final dist = hav(f.lat, f.lng, d.lat, d.lng);
    if (dist < 40) {
      _arrived = true;
      Hx.heartbeat();
      return;
    }
    if (_route.length < 2) {
      if (!_loadingRoute && now - _lastRoute > 5000) _fetchRoute();
      return;
    }
    if (_straight) {
      // محاولة جلب مسار حقيقي كل 30 ثانية، وإلا نحدّث الخط المستقيم
      if (!_loadingRoute && now - _lastRoute > 30000) {
        _fetchRoute();
      } else {
        _route = <List<double>>[
          <double>[f.lat, f.lng],
          <double>[d.lat, d.lng]
        ];
        _cum = <double>[0, dist];
        _routeDist = dist;
        _pushRoute();
      }
      return;
    }
    final (i, off) = _nearestSeg(f.lat, f.lng);
    _prog = i;
    if (off > 60 && f.acc < 60) {
      _offCount++;
      if (_offCount >= 3 && now - _lastRoute > 15000 && !_loadingRoute) {
        _offCount = 0;
        _fetchRoute();
      }
    } else {
      _offCount = 0;
    }
  }

  double get _remaining {
    final f = _fix;
    final d = _dest;
    if (f == null || d == null) return 0;
    if (_route.length < 2 || _straight) return hav(f.lat, f.lng, d.lat, d.lng);
    final i = math.min(_prog + 1, _route.length - 1);
    return hav(f.lat, f.lng, _route[i][0], _route[i][1]) + (_cum.last - _cum[i]);
  }

  _Step? get _nextStep {
    if (_steps.isEmpty) return null;
    for (var k = 1; k < _steps.length; k++) {
      if (_steps[k].ri > _prog) return _steps[k];
    }
    return _steps.last;
  }

  double _distToStep(_Step s) {
    final f = _fix;
    if (f == null) return s.dist;
    return hav(f.lat, f.lng, s.lat, s.lng);
  }

  String _instr(_Step s) {
    String street() => s.name.isEmpty ? '' : ' إلى ${s.name}';
    if (s.type == 'arrive') return 'وصلت إلى وجهتك';
    if (s.type == 'depart') return 'انطلق${s.name.isEmpty ? '' : ' في ${s.name}'}';
    if (s.type == 'roundabout' || s.type == 'rotary' || s.type == 'roundabout turn') {
      return s.exit != null ? 'في الدوّار خذ المخرج ${s.exit}' : 'ادخل الدوّار';
    }
    if (s.mod == 'uturn') return 'استدر للخلف';
    final dir = switch (s.mod) {
      'left' => 'يسارًا',
      'right' => 'يمينًا',
      'slight left' => 'قليلًا يسارًا',
      'slight right' => 'قليلًا يمينًا',
      'sharp left' => 'بحدّة يسارًا',
      'sharp right' => 'بحدّة يمينًا',
      _ => '',
    };
    if (dir.isEmpty) return 'تابع للأمام${street()}';
    switch (s.type) {
      case 'merge':
        return 'ادمج $dir';
      case 'fork':
        return 'عند التفرّع خذ الاتجاه $dir';
      case 'on ramp':
      case 'off ramp':
        return 'اسلك المنحدر $dir';
      default:
        return 'انعطف $dir${street()}';
    }
  }

  IconData _icon(_Step s) {
    if (s.type == 'arrive') return Icons.flag_rounded;
    if (s.type == 'roundabout' || s.type == 'rotary' || s.type == 'roundabout turn') return Icons.roundabout_left;
    return switch (s.mod) {
      'left' => Icons.turn_left,
      'right' => Icons.turn_right,
      'slight left' => Icons.turn_slight_left,
      'slight right' => Icons.turn_slight_right,
      'sharp left' => Icons.turn_sharp_left,
      'sharp right' => Icons.turn_sharp_right,
      'uturn' => Icons.u_turn_left,
      _ => Icons.straight,
    };
  }

  // ───────────────────────── التفاعل ─────────────────────────
  void _tap(LatLng ll) {
    final z = _c?.cameraPosition?.zoom ?? 15.0;
    final mpp = 156543.03 * math.cos(ll.latitude * math.pi / 180) / math.pow(2, z);
    var bd = 30 * mpp;
    Shop? best;
    for (final s in _st.shops) {
      if (!s.hasLocation || s.parentId.isNotEmpty) continue;
      final d = hav(ll.latitude, ll.longitude, s.lat, s.lng);
      if (d < bd) {
        bd = d;
        best = s;
      }
    }
    if (best != null) {
      Hx.light();
      if (best.isMall) {
        showShopSheet(context, best);
      } else {
        _shopSheet(best);
      }
    }
  }

  void _shopSheet(Shop shop) {
    final st = _st;
    final bal = st.balanceOf(shop.id);
    showSheet<void>(context, (ctx) {
      void go(Widget w) {
        Navigator.of(ctx).pop();
        Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => w));
      }

      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(shop.name, style: tx(18, w: FontWeight.w700)),
                    if (shop.owner.isNotEmpty || shop.commune.isNotEmpty)
                      Padding(padding: const EdgeInsets.only(top: 2), child: Text([shop.owner, shop.commune].where((e) => e.isNotEmpty).join(' • '), style: tx(12.5, c: C.dim))),
                  ],
                ),
              ),
              if (bal > 0.5) Tag('عليه ${money(bal)} ${st.currency}', color: C.warn),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: <Widget>[
              IconAction(
                icon: Icons.navigation_rounded,
                label: 'توجّه',
                primary: true,
                onTap: () {
                  Navigator.of(ctx).pop();
                  _setDest(shop);
                },
              ),
              IconAction(icon: Icons.shopping_bag_rounded, label: 'بيع', onTap: () => go(SellScreen(shop: shop))),
              IconAction(icon: Icons.payments_rounded, label: 'تحصيل', onTap: () => go(CollectScreen(shop: shop))),
              IconAction(icon: Icons.call_rounded, label: 'اتصال', onTap: shop.phone.isEmpty ? null : () => Io.call(shop.phone)),
            ],
          ),
          const SizedBox(height: 6),
        ],
      );
    });
  }

  // ───────────────────────── الواجهة ─────────────────────────
  Widget _fab(IconData icon, VoidCallback onTap, {bool active = false, String? tip}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Pressable(
        onTap: onTap,
        child: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: active ? C.violet : C.surface.withValues(alpha: 0.86),
            border: Border.all(color: active ? C.glow : C.line),
            boxShadow: <BoxShadow>[BoxShadow(color: Colors.black.withValues(alpha: 0.4), blurRadius: 12)],
          ),
          child: Icon(icon, color: active ? Colors.white : C.violetL, size: 22),
        ),
      ),
    );
  }

  Widget _maneuverCard() {
    final s = _nextStep;
    final d = _dest;
    if (d == null) return const SizedBox.shrink();
    if (_arrived) return const SizedBox.shrink();
    if (_straight || s == null) {
      final f = _fix;
      final dist = _remaining;
      final brg = f == null ? 0.0 : bearing(f.lat, f.lng, d.lat, d.lng);
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: GlassBox(
          blur: true,
          radius: 22,
          child: Row(
            children: <Widget>[
              Transform.rotate(angle: (brg - _bearing) * math.pi / 180, child: const Icon(Icons.navigation_rounded, color: C.glow, size: 34)),
              const SizedBox(width: 12),
              Expanded(child: Text(f == null ? 'بانتظار إشارة GPS…' : 'اتجه نحو ${d.name}', style: tx(15, w: FontWeight.w600))),
              Text(distStr(dist), style: tx(20, w: FontWeight.w800)),
            ],
          ),
        ),
      );
    }
    final dist = _distToStep(s);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: GlassBox(
        blur: true,
        radius: 22,
        child: Row(
          children: <Widget>[
            Container(
              width: 50,
              height: 50,
              decoration: const BoxDecoration(gradient: C.brand, shape: BoxShape.circle),
              child: Icon(_icon(s), color: Colors.white, size: 30),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(_instr(s), style: tx(15, w: FontWeight.w600, h: 1.35))),
            const SizedBox(width: 8),
            Text(distStr(dist), style: tx(21, w: FontWeight.w800)),
          ],
        ),
      ),
    );
  }

  Widget _bottom(AppState st) {
    final d = _dest;
    final f = _fix;
    final kmh = f == null ? 0 : (f.speed * 3.6).round();
    if (d != null && _arrived) {
      return GlassBox(
        blur: true,
        radius: 26,
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: <Widget>[
                const Icon(Icons.check_circle_rounded, color: C.ok, size: 28),
                const SizedBox(width: 10),
                Expanded(child: Text('وصلت إلى ${d.name}', style: tx(16, w: FontWeight.w700))),
                IconButton(onPressed: _clearDest, icon: const Icon(Icons.close_rounded, color: C.dim)),
              ],
            ),
            const SizedBox(height: 12),
            BigButton(
              icon: Icons.shopping_bag_rounded,
              label: 'بيع / تسليم',
              onTap: () => Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => SellScreen(shop: d))),
            ),
          ],
        ),
      );
    }
    if (d == null) {
      return GlassBox(
        blur: true,
        radius: 26,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        child: Row(
          children: <Widget>[
            Text('$kmh', style: tx(28, w: FontWeight.w800)),
            const SizedBox(width: 6),
            Text('كم/س', style: tx(11, c: C.dim)),
            const Spacer(),
            Flexible(child: Text('المس محلًّا على الخريطة للتوجه إليه', style: tx(12, c: C.dim), textAlign: TextAlign.end)),
          ],
        ),
      );
    }
    final rem = _remaining;
    final eta = _routeDist > 0 ? _routeDur * (rem / _routeDist) : rem / 8.0;
    final arrive = DateTime.now().add(Duration(seconds: eta.round()));
    return GlassBox(
      blur: true,
      radius: 26,
      padding: const EdgeInsets.fromLTRB(18, 12, 8, 12),
      child: Row(
        children: <Widget>[
          Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text('$kmh', style: tx(28, w: FontWeight.w800)),
              Text('كم/س', style: tx(10.5, c: C.dim)),
            ],
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(d.name, style: tx(14, w: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 3),
                if (_loadingRoute && _route.isEmpty)
                  Text('أحسب الطريق…', style: tx(12, c: C.dim))
                else
                  Text('${distStr(rem)}  •  ${durStr(eta)}  •  ${hhmm(arrive)}', style: tx(12.5, c: C.glow, w: FontWeight.w500)),
                if (_routeErr != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(_routeErr!, style: tx(11, c: C.warn))),
              ],
            ),
          ),
          IconButton(onPressed: _clearDest, icon: const Icon(Icons.close_rounded, color: C.dim)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = Ctx.of(context);
    final st = c.st;
    final cam = _initialCam(st);
    final prob = c.tracker.problem;
    final chips = <Widget>[];
    if (prob != null) {
      chips.add(Tag(prob == 'service_off' ? 'شغّل خدمة الموقع (GPS)' : 'اسمح للتطبيق بالوصول إلى الموقع', color: C.bad, icon: Icons.location_off_rounded));
    } else if (_fix == null) {
      chips.add(const Tag('بانتظار إشارة GPS…', color: C.warn, icon: Icons.gps_not_fixed_rounded));
    }
    if (_slowStyle && !_styleReady) {
      chips.add(const Tag('الخريطة تحتاج إنترنتًا أول مرة', color: C.warn, icon: Icons.cloud_off_rounded));
    }
    if (_mapErr != null) chips.add(Tag(_mapErr!, color: C.bad, icon: Icons.error_outline_rounded));

    return Scaffold(
      body: Stack(
        children: <Widget>[
          Positioned.fill(
            child: MapLibreMap(
              styleString: _kStyle,
              initialCameraPosition: cam,
              onMapCreated: (ctl) => _c = ctl,
              onStyleLoadedCallback: () {
                _onStyle();
              },
              onMapClick: (pt, ll) => _tap(ll),
              onCameraMove: (_) => _onCamMove(),
              trackCameraPosition: true,
              compassEnabled: false,
              rotateGesturesEnabled: true,
              tiltGesturesEnabled: true,
              attributionButtonPosition: AttributionButtonPosition.topRight,
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Column(
                children: <Widget>[
                  PulseStrip(st: st, height: 34),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                    child: Row(
                      children: <Widget>[
                        _fab(Icons.arrow_back_rounded, () {
                          Hx.tap();
                          Navigator.of(context).maybePop();
                        }),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Wrap(spacing: 6, runSpacing: 6, children: chips),
                          ),
                        ),
                      ],
                    ),
                  ),
                  _maneuverCard(),
                ],
              ),
            ),
          ),
          PositionedDirectional(
            end: 12,
            top: MediaQuery.of(context).padding.top + 200,
            child: Column(
              children: <Widget>[
                _fab(_follow ? Icons.my_location_rounded : Icons.location_searching_rounded, _recenter, active: _follow),
                _fab(Icons.view_in_ar_rounded, _toggleTilt, active: _tilt),
                if (_dest != null) _fab(Icons.fit_screen_rounded, _overview),
              ],
            ),
          ),
          Positioned(
            left: 12,
            right: 12,
            bottom: 12 + MediaQuery.of(context).padding.bottom,
            child: _bottom(st),
          ),
        ],
      ),
    );
  }

  CameraPosition _initialCam(AppState st) {
    final d = _dest;
    final f = _fix;
    if (f != null) return CameraPosition(target: LatLng(f.lat, f.lng), zoom: 16.0, tilt: 50.0);
    if (d != null && d.hasLocation) return CameraPosition(target: LatLng(d.lat, d.lng), zoom: 14.5, tilt: 40.0);
    var la = 0.0, ln = 0.0, n = 0;
    for (final s in st.shops) {
      if (s.hasLocation) {
        la += s.lat;
        ln += s.lng;
        n++;
      }
    }
    if (n > 0) return CameraPosition(target: LatLng(la / n, ln / n), zoom: 12.5, tilt: 30.0);
    return const CameraPosition(target: LatLng(36.47, 2.83), zoom: 11.0);
  }
}
