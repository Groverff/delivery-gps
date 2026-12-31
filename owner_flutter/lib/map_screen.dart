import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:maplibre_gl/maplibre_gl.dart'
    show
        AttributionButtonPosition,
        CameraPosition,
        CameraUpdate,
        CircleLayerProperties,
        FillLayerProperties,
        LatLng,
        LatLngBounds,
        LineLayerProperties,
        MapLibreMap,
        MapLibreMapController,
        SymbolLayerProperties;

import 'cmd.dart';
import 'ctx.dart';
import 'gauges.dart';
import 'haptics.dart';
import 'home.dart';
import 'kinds.dart';
import 'launch.dart';
import 'omodels.dart';
import 'photo.dart';
import 'pulse.dart';
import 'shops_screen.dart';
import 'state.dart';
import 'theme.dart';
import 'ui.dart';
import 'util.dart';
import 'widgets.dart';
import 'workers_screen.dart';

const String _kStyle = 'https://tiles.openfreemap.org/styles/dark';
const Map<String, dynamic> _kEmpty = <String, dynamic>{'type': 'FeatureCollection', 'features': <dynamic>[]};

/// يضيف طبقات البلديات الملوّنة (تحت كل شيء). تُستعمل في الخريطة الرئيسية وفي شاشة اختيار الموقع.
Future<void> _addCommuneLayers(MapLibreMapController c, AppState st) async {
  Future<void> guard(Future<void> Function() f) async {
    try {
      await f();
    } catch (_) {}
  }

  await guard(() => c.addGeoJsonSource('communes', st.communes.featureCollection()));
  await guard(() => c.addGeoJsonSource('communes-labels', st.communes.labelsCollection()));
  await guard(() => c.addFillLayer('communes', 'communes-fill', FillLayerProperties(fillColor: <dynamic>['get', 'color'], fillOpacity: 0.2)));
  await guard(() => c.addLineLayer('communes', 'communes-line', LineLayerProperties(lineColor: <dynamic>['get', 'color'], lineWidth: 1.6, lineOpacity: 0.85)));
  await guard(() => c.addSymbolLayer(
        'communes-labels',
        'communes-text',
        SymbolLayerProperties(
          textField: <dynamic>['get', 'name'],
          textFont: <dynamic>['Noto Sans Regular'],
          textSize: 12.5,
          textColor: '#F4F4F5',
          textHaloColor: '#09090B',
          textHaloWidth: 1.6,
        ),
        minzoom: 8.5,
        maxzoom: 13.5,
      ));
}

Future<void> _pushCommunes(MapLibreMapController c, AppState st) async {
  try {
    await c.setGeoJsonSource('communes', st.communes.featureCollection());
    await c.setGeoJsonSource('communes-labels', st.communes.labelsCollection());
  } catch (_) {}
}

Widget _fab(IconData icon, VoidCallback onTap, {bool active = false}) {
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
        child: Icon(icon, color: active ? C.onBrand : C.violetL, size: 22),
      ),
    ),
  );
}

// ───────────────────────── الخريطة الحية ─────────────────────────
class MapScreen extends StatefulWidget {
  const MapScreen({super.key, this.focusWorker = '', this.focusShop = ''});
  final String focusWorker;
  final String focusShop;
  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  MapLibreMapController? _c;
  late final AppState _st;
  bool _inited = false;
  bool _styleReady = false;
  bool _communesOn = true;
  bool _tilt = false;
  String? _mapErr;
  int _communeCount = 0;
  int _shopSig = 0;
  String _selKind = ''; // w | s
  String _selId = '';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_inited) {
      _inited = true;
      _st = Ctx.of(context).st;
      _st.addListener(_onState);
    }
  }

  @override
  void dispose() {
    if (_inited) _st.removeListener(_onState);
    super.dispose();
  }

  void _onState() {
    if (!mounted || !_styleReady) return;
    _pushAll();
  }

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

    await _addCommuneLayers(c, _st);
    _communeCount = _st.communes.list.length;
    await guard(() => c.addGeoJsonSource('shops', _kEmpty));
    await guard(() => c.addGeoJsonSource('workers', _kEmpty));
    await guard(() => c.addCircleLayer(
          'shops',
          'shops-c',
          CircleLayerProperties(
            circleRadius: <dynamic>[
              'case',
              <dynamic>['get', 'sel'],
              11,
              <dynamic>['==', <dynamic>['get', 'kind'], 'mall'],
              9,
              6.5
            ],
            circleColor: <dynamic>['case', <dynamic>['get', 'sel'], '#FFFFFF', kindColorExpr()],
            circleStrokeColor: '#F4F4F5',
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
            textColor: '#F4F4F5',
            textHaloColor: '#09090B',
            textHaloWidth: 1.6,
            textOffset: <dynamic>[0, 1.1],
            textAnchor: 'top',
            textOptional: true,
          ),
          minzoom: 13.5,
        ));
    await guard(() => c.addCircleLayer(
          'workers',
          'workers-halo',
          CircleLayerProperties(
            circleRadius: 22.0,
            circleColor: <dynamic>['get', 'color'],
            circleOpacity: <dynamic>['case', <dynamic>['get', 'stale'], 0.08, 0.3],
            circleBlur: 0.6,
          ),
        ));
    await guard(() => c.addCircleLayer(
          'workers',
          'workers-dot',
          CircleLayerProperties(
            circleRadius: 9.5,
            circleColor: <dynamic>['get', 'color'],
            circleStrokeColor: '#FFFFFF',
            circleStrokeWidth: 3.0,
            circleOpacity: <dynamic>['case', <dynamic>['get', 'stale'], 0.55, 1.0],
          ),
        ));
    await guard(() => c.addSymbolLayer(
          'workers',
          'workers-l',
          SymbolLayerProperties(
            textField: <dynamic>['get', 'name'],
            textFont: <dynamic>['Noto Sans Regular'],
            textSize: 12.5,
            textColor: '#FFFFFF',
            textHaloColor: '#09090B',
            textHaloWidth: 2.0,
            textOffset: <dynamic>[0, 1.6],
            textAnchor: 'top',
          ),
        ));
    if (!mounted) return;
    if (fails > 5) {
      setState(() => _mapErr = 'تعذّر تجهيز طبقات الخريطة');
      return;
    }
    setState(() => _styleReady = true);
    _pushAll();
    unawaited(_initialFocus());
  }

  Future<void> _set(String id, Map<String, dynamic> data) async {
    final c = _c;
    if (c == null || !_styleReady) return;
    try {
      await c.setGeoJsonSource(id, data);
    } catch (_) {}
  }

  void _pushAll() {
    final c = _c;
    if (c != null && _st.communes.list.length != _communeCount) {
      _communeCount = _st.communes.list.length;
      unawaited(_pushCommunes(c, _st));
    }
    _pushShops();
    _pushWorkers();
  }

  void _pushShops() {
    final sig = Object.hashAll(<Object>[_selKind, _selId, ..._st.shops.map((s) => '${s.id}|${s.lat}|${s.lng}|${s.kind}|${s.parentId}|${s.name}')]);
    if (sig == _shopSig) return;
    _shopSig = sig;
    _set('shops', <String, dynamic>{
      'type': 'FeatureCollection',
      'features': <dynamic>[
        for (final s in _st.shops)
          // محلات المول لا تُرسم (المول وحده يظهر) إلا إن كانت هي المحدّدة
          if (s.hasLocation && (s.parentId.isEmpty || (_selKind == 's' && _selId == s.id)))
            <String, dynamic>{
              'type': 'Feature',
              'properties': <String, dynamic>{'id': s.id, 'name': s.name, 'kind': s.kind, 'sel': _selKind == 's' && _selId == s.id},
              'geometry': <String, dynamic>{
                'type': 'Point',
                'coordinates': <double>[s.lng, s.lat]
              },
            },
      ],
    });
  }

  void _pushWorkers() {
    _set('workers', <String, dynamic>{
      'type': 'FeatureCollection',
      'features': <dynamic>[
        for (final w in _st.workers)
          if (_st.liveOf(w.id) != null)
            <String, dynamic>{
              'type': 'Feature',
              'properties': <String, dynamic>{
                'id': w.id,
                'name': w.name,
                'color': hexOf(w.col),
                'stale': !<String>['moving', 'live'].contains(_st.statusOf(w).kind),
              },
              'geometry': <String, dynamic>{
                'type': 'Point',
                'coordinates': <double>[_st.liveOf(w.id)!.lng, _st.liveOf(w.id)!.lat]
              },
            },
      ],
    });
  }

  // ───────────────────────── الكاميرا ─────────────────────────
  Future<void> _anim(CameraUpdate u, int ms) async {
    final c = _c;
    if (c == null) return;
    try {
      await c.animateCamera(u, duration: Duration(milliseconds: ms));
    } catch (_) {}
  }

  Future<void> _initialFocus() async {
    if (widget.focusWorker.isNotEmpty) {
      _selectWorker(widget.focusWorker);
      return;
    }
    if (widget.focusShop.isNotEmpty) {
      _selectShop(widget.focusShop);
      return;
    }
    _fitAll();
  }

  void _fitAll() {
    final pts = <List<double>>[
      for (final w in _st.workers)
        if (_st.liveOf(w.id) != null) <double>[_st.liveOf(w.id)!.lat, _st.liveOf(w.id)!.lng],
      for (final s in _st.shops)
        if (s.hasLocation) <double>[s.lat, s.lng],
    ];
    if (pts.isEmpty) return;
    var minLat = 90.0, maxLat = -90.0, minLng = 180.0, maxLng = -180.0;
    for (final p in pts) {
      minLat = math.min(minLat, p[0]);
      maxLat = math.max(maxLat, p[0]);
      minLng = math.min(minLng, p[1]);
      maxLng = math.max(maxLng, p[1]);
    }
    if ((maxLat - minLat) < 0.002 && (maxLng - minLng) < 0.002) {
      unawaited(_anim(CameraUpdate.newLatLngZoom(LatLng(pts.first[0], pts.first[1]), 15.5), 800));
      return;
    }
    unawaited(_anim(CameraUpdate.newLatLngBounds(LatLngBounds(southwest: LatLng(minLat, minLng), northeast: LatLng(maxLat, maxLng)), left: 50, top: 190, right: 50, bottom: 170), 900));
  }

  void _selectWorker(String id) {
    final l = _st.liveOf(id);
    setState(() {
      _selKind = 'w';
      _selId = id;
    });
    _pushShops();
    if (l != null) unawaited(_anim(CameraUpdate.newLatLngZoom(LatLng(l.lat, l.lng), 16.0), 900));
  }

  void _selectShop(String id) {
    final s = _st.shopById(id);
    setState(() {
      _selKind = 's';
      _selId = id;
    });
    _pushShops();
    if (s != null && s.hasLocation) unawaited(_anim(CameraUpdate.newLatLngZoom(LatLng(s.lat, s.lng), 16.5), 900));
  }

  void _clearSel() {
    setState(() {
      _selKind = '';
      _selId = '';
    });
    _pushShops();
  }

  void _toggleTilt() {
    Hx.tap();
    final c = _c;
    final cp = c?.cameraPosition;
    setState(() => _tilt = !_tilt);
    if (cp != null) unawaited(_anim(CameraUpdate.newCameraPosition(CameraPosition(target: cp.target, zoom: cp.zoom, bearing: cp.bearing, tilt: _tilt ? 55.0 : 0.0)), 700));
  }

  Future<void> _toggleCommunes() async {
    Hx.tap();
    final c = _c;
    if (c == null || !_styleReady) return;
    setState(() => _communesOn = !_communesOn);
    final on = _communesOn;
    try {
      await c.setLayerProperties('communes-fill', FillLayerProperties(fillOpacity: on ? 0.2 : 0.0));
      await c.setLayerProperties('communes-line', LineLayerProperties(lineOpacity: on ? 0.85 : 0.0));
      await c.setLayerProperties('communes-text', SymbolLayerProperties(textOpacity: on ? 1.0 : 0.0));
    } catch (_) {}
  }

  void _tap(LatLng ll) {
    final z = _c?.cameraPosition?.zoom ?? 14.0;
    final mpp = 156543.03 * math.cos(ll.latitude * math.pi / 180) / math.pow(2, z);
    var bd = 36 * mpp;
    String kind = '';
    String id = '';
    for (final w in _st.workers) {
      final l = _st.liveOf(w.id);
      if (l == null) continue;
      final d = hav(ll.latitude, ll.longitude, l.lat, l.lng);
      if (d < bd) {
        bd = d;
        kind = 'w';
        id = w.id;
      }
    }
    var sd = 30 * mpp;
    if (kind.isEmpty) {
      for (final s in _st.shops) {
        if (!s.hasLocation || s.parentId.isNotEmpty) continue;
        final d = hav(ll.latitude, ll.longitude, s.lat, s.lng);
        if (d < sd) {
          sd = d;
          kind = 's';
          id = s.id;
        }
      }
    }
    if (kind.isEmpty) {
      if (_selKind.isNotEmpty) _clearSel();
      return;
    }
    Hx.light();
    if (kind == 'w') {
      _selectWorker(id);
    } else {
      _selectShop(id);
    }
  }

  // ───────────────────────── الواجهة ─────────────────────────
  Widget _workerChip(OWorker w) {
    final s = _st.statusOf(w);
    final has = _st.liveOf(w.id) != null;
    final on = _selKind == 'w' && _selId == w.id;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 10),
      child: Pressable(
        onTap: has ? () => _selectWorker(w.id) : null,
        child: Opacity(
          opacity: has ? 1 : 0.45,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                padding: const EdgeInsets.all(2.5),
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: on ? Colors.white : s.color, width: 2.4)),
                child: ClipOval(child: PhotoThumb(path: w.photo, icon: Icons.person_rounded, color: w.col, size: 38, radius: 19)),
              ),
              const SizedBox(height: 2),
              SizedBox(width: 54, child: Text(w.name, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: tx(10, c: C.text))),
            ],
          ),
        ),
      ),
    );
  }

  Widget _selCard() {
    if (_selKind == 'w') {
      final w = _st.workerById(_selId);
      if (w == null) return const SizedBox.shrink();
      final s = _st.statusOf(w);
      final l = _st.liveOf(w.id);
      final head = Row(
          children: <Widget>[
            PhotoThumb(path: w.photo, icon: Icons.person_rounded, color: w.col, size: 56, radius: 18),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(w.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(16, w: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Wrap(spacing: 6, runSpacing: 4, children: <Widget>[
                    StatusPill(color: s.color, text: s.label),
                    if (l != null) Tag(agoOf(l.ts), color: C.dim, icon: Icons.schedule_rounded),
                    if (l != null && l.speed > 1.5) Tag('${(l.speed * 3.6).round()} كم/س', color: C.glow, icon: Icons.speed_rounded),
                  ]),
                  const SizedBox(height: 4),
                  Text('مبيعات اليوم ${moneyOf(_st, _st.workerTotalToday(w.id))}', style: tx(12, c: C.dim)),
                ],
              ),
            ),
            Column(
              children: <Widget>[
                IconButton(onPressed: _clearSel, icon: const Icon(Icons.close_rounded, color: C.dim, size: 20), visualDensity: VisualDensity.compact),
                IconButton(onPressed: () => pushScreen(context, WorkerScreen(id: w.id)), icon: const Icon(Icons.open_in_new_rounded, color: C.violetL, size: 22), visualDensity: VisualDensity.compact),
              ],
            ),
          ],
      );
      final pr = workerProgress(_st, w);
      final live = l != null && l.shift && (s.kind == 'moving' || s.kind == 'live');
      return GlassBox(
        blur: true,
        radius: 24,
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            head,
            if (l != null) ...<Widget>[
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: <Widget>[
                  ArcGauge(value: live ? l.speed * 3.6 : 0.0, max: 120, label: 'السرعة', unit: 'كم/س', size: 96, zones: true, needle: true),
                  ArcGauge(value: pr.pct, max: 100, label: pr.hasTarget ? 'من الهدف' : 'التحصيل', unit: '%', size: 96, color: pr.pct >= 70 ? C.ok : C.warn),
                  ArcGauge(value: _st.vanKinds(w.id).toDouble(), max: _st.products.isEmpty ? 1.0 : _st.products.length.toDouble(), label: 'أصناف سيارته', size: 96, color: C.glow),
                ],
              ),
            ],
          ],
        ),
      );
    }
    if (_selKind == 's') {
      final s = _st.shopById(_selId);
      if (s == null) return const SizedBox.shrink();
      final k = kindOf(s.kind);
      final bal = s.isMall ? _st.mallBalance(s.id) : _st.balanceOf(s.id);
      return GlassBox(
        blur: true,
        radius: 24,
        padding: const EdgeInsets.all(12),
        child: Row(
          children: <Widget>[
            PhotoThumb(path: s.photo, icon: k.icon, color: k.color, size: 56, radius: 18, viewer: true, title: s.name),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(16, w: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Wrap(spacing: 6, runSpacing: 4, children: <Widget>[
                    Tag(k.short, color: k.color, icon: k.icon),
                    if (s.commune.isNotEmpty) Tag(_st.communes.nameOf(s.commune), color: C.dim, icon: Icons.place_rounded),
                  ]),
                  if (!_st.balancesMissing && bal > 0.5) ...<Widget>[const SizedBox(height: 4), Text('الدين ${moneyOf(_st, bal)}', style: tx(12, c: C.warn, w: FontWeight.w600))],
                ],
              ),
            ),
            Column(
              children: <Widget>[
                IconButton(onPressed: _clearSel, icon: const Icon(Icons.close_rounded, color: C.dim, size: 20), visualDensity: VisualDensity.compact),
                IconButton(onPressed: () => pushScreen(context, ShopScreen(id: s.id)), icon: const Icon(Icons.open_in_new_rounded, color: C.violetL, size: 22), visualDensity: VisualDensity.compact),
                IconButton(onPressed: () => openMapsAt(s.lat, s.lng), icon: const Icon(Icons.directions_rounded, color: C.violetL, size: 22), visualDensity: VisualDensity.compact),
              ],
            ),
          ],
        ),
      );
    }
    return const SizedBox.shrink();
  }

  CameraPosition _initialCam() {
    final fw = widget.focusWorker.isEmpty ? null : _st.liveOf(widget.focusWorker);
    if (fw != null) return CameraPosition(target: LatLng(fw.lat, fw.lng), zoom: 15.5);
    final fs = widget.focusShop.isEmpty ? null : _st.shopById(widget.focusShop);
    if (fs != null && fs.hasLocation) return CameraPosition(target: LatLng(fs.lat, fs.lng), zoom: 15.5);
    var la = 0.0, ln = 0.0, n = 0;
    for (final s in _st.shops) {
      if (s.hasLocation) {
        la += s.lat;
        ln += s.lng;
        n++;
      }
    }
    if (n > 0) return CameraPosition(target: LatLng(la / n, ln / n), zoom: 11.5);
    return const CameraPosition(target: LatLng(36.47, 2.83), zoom: 10.5);
  }

  @override
  Widget build(BuildContext context) {
    final st = _st;
    return ListenableBuilder(
      listenable: st,
      builder: (context, _) {
        final chips = <Widget>[];
        if (_mapErr != null) chips.add(Tag(_mapErr!, color: C.bad, icon: Icons.error_outline_rounded));
        if (!_styleReady && _mapErr == null) chips.add(const Tag('جارٍ تحميل الخريطة (تحتاج إنترنت)…', color: C.warn, icon: Icons.cloud_download_rounded));
        return Scaffold(
          body: Stack(
            children: <Widget>[
              Positioned.fill(
                child: MapLibreMap(
                  styleString: _kStyle,
                  initialCameraPosition: _initialCam(),
                  onMapCreated: (ctl) => _c = ctl,
                  onStyleLoadedCallback: () {
                    _onStyle();
                  },
                  onMapClick: (pt, ll) => _tap(ll),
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
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            _fab(Icons.arrow_back_rounded, () {
                              Hx.tap();
                              Navigator.of(context).maybePop();
                            }),
                            const SizedBox(width: 10),
                            Expanded(
                              child: SizedBox(
                                height: 62,
                                child: ListView(scrollDirection: Axis.horizontal, children: <Widget>[for (final w in st.workers) _workerChip(w)]),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (chips.isNotEmpty) Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Wrap(spacing: 6, runSpacing: 6, children: chips)),
                    ],
                  ),
                ),
              ),
              PositionedDirectional(
                end: 12,
                top: MediaQuery.of(context).padding.top + 150,
                child: Column(
                  children: <Widget>[
                    _fab(Icons.layers_rounded, _toggleCommunes, active: _communesOn),
                    _fab(Icons.view_in_ar_rounded, _toggleTilt, active: _tilt),
                    _fab(Icons.fit_screen_rounded, () {
                      Hx.tap();
                      _fitAll();
                    }),
                  ],
                ),
              ),
              if (_selKind.isNotEmpty) Positioned(left: 12, right: 12, bottom: 12 + MediaQuery.of(context).padding.bottom, child: _selCard()),
            ],
          ),
        );
      },
    );
  }
}

// ───────────────────────── اختيار موقع على الخريطة ─────────────────────────
/// يفتح خريطة بدبوس ثابت في الوسط؛ حرّك الخريطة ثم أكّد. يعيد [lat, lng] أو null.
Future<List<double>?> pickLocation(BuildContext context, {double? lat, double? lng}) {
  return Navigator.of(context).push<List<double>>(MaterialPageRoute<List<double>>(builder: (_) => _PickScreen(lat: lat, lng: lng)));
}

class _PickScreen extends StatefulWidget {
  const _PickScreen({this.lat, this.lng});
  final double? lat;
  final double? lng;
  @override
  State<_PickScreen> createState() => _PickScreenState();
}

class _PickScreenState extends State<_PickScreen> {
  MapLibreMapController? _c;
  late final ValueNotifier<LatLng> _center;
  bool _inited = false;

  @override
  void initState() {
    super.initState();
    _center = ValueNotifier<LatLng>(const LatLng(36.47, 2.83));
  }

  LatLng _start(AppState st) {
    if (widget.lat != null && widget.lng != null) return LatLng(widget.lat!, widget.lng!);
    var la = 0.0, ln = 0.0, n = 0;
    for (final s in st.shops) {
      if (s.hasLocation) {
        la += s.lat;
        ln += s.lng;
        n++;
      }
    }
    if (n > 0) return LatLng(la / n, ln / n);
    return const LatLng(36.47, 2.83);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_inited) {
      _inited = true;
      _center.value = _start(Ctx.of(context).st);
    }
  }

  @override
  void dispose() {
    _center.dispose();
    super.dispose();
  }

  void _confirm() {
    final p = _c?.cameraPosition?.target ?? _center.value;
    Hx.heartbeat();
    Navigator.of(context).pop(<double>[p.latitude, p.longitude]);
  }

  @override
  Widget build(BuildContext context) {
    final st = Ctx.of(context).st;
    final has = widget.lat != null && widget.lng != null;
    return Scaffold(
      body: Stack(
        children: <Widget>[
          Positioned.fill(
            child: MapLibreMap(
              styleString: _kStyle,
              initialCameraPosition: CameraPosition(target: _start(st), zoom: has ? 17.0 : 12.0),
              onMapCreated: (ctl) => _c = ctl,
              onStyleLoadedCallback: () {
                final c = _c;
                if (c != null) unawaited(_addCommuneLayers(c, st));
              },
              onCameraMove: (p) => _center.value = p.target,
              trackCameraPosition: true,
              compassEnabled: false,
              rotateGesturesEnabled: false,
              tiltGesturesEnabled: false,
              attributionButtonPosition: AttributionButtonPosition.topRight,
            ),
          ),
          const IgnorePointer(child: Center(child: Padding(padding: EdgeInsets.only(bottom: 44), child: Icon(Icons.location_on_rounded, size: 52, color: C.glow)))),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: Row(
                  children: <Widget>[
                    _fab(Icons.arrow_back_rounded, () => Navigator.of(context).maybePop()),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(color: C.surface.withValues(alpha: 0.9), borderRadius: BorderRadius.circular(18), border: Border.all(color: C.line)),
                        child: Text('حرّك الخريطة حتى يصبح الدبوس على باب المحل', style: tx(12.5)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: 14,
            right: 14,
            bottom: 14 + MediaQuery.of(context).padding.bottom,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                ValueListenableBuilder<LatLng>(
                  valueListenable: _center,
                  builder: (context, p, _) {
                    final c = st.communes.at(p.latitude, p.longitude);
                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(color: C.surface.withValues(alpha: 0.92), borderRadius: BorderRadius.circular(16), border: Border.all(color: C.line)),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(Icons.place_rounded, size: 18, color: c?.color ?? C.dim),
                          const SizedBox(width: 6),
                          Text(c == null ? 'خارج البلديات المحمّلة' : c.ar, style: tx(13, w: FontWeight.w600)),
                          const SizedBox(width: 10),
                          Directionality(textDirection: TextDirection.ltr, child: Text('${p.latitude.toStringAsFixed(5)}, ${p.longitude.toStringAsFixed(5)}', style: tx(10.5, c: C.dim))),
                        ],
                      ),
                    );
                  },
                ),
                BigButton(icon: Icons.check_rounded, label: 'تأكيد الموقع', onTap: _confirm),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
