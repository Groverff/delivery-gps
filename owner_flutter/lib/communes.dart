import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'disk.dart';
import 'omodels.dart';
import 'util.dart';

/// بلديات ولاية البليدة (25). الحدود تُنزَّل مرة واحدة من الإنترنت وتُحفظ على الهاتف.
/// المعرّف (id) يطابق ما يستعمله تطبيق الويب القديم حتى تبقى بيانات العمال سليمة.
const List<List<String>> kCommuneTable = <List<String>>[
  <String>['Blida', 'البليدة'], <String>['Chebli', 'الشبلي'], <String>['Bouinan', 'بوعينان'], <String>['Oued El Alleug', 'وادي العلايق'], <String>['Ouled Yaich', 'أولاد يعيش'],
  <String>['Chrea', 'الشريعة'], <String>['El-Affroun', 'العفرون'], <String>['Chiffa', 'الشفة'], <String>['Hammam Elouane', 'حمام ملوان'], <String>['Benkhelil', 'بن خليل'],
  <String>['Soumaa', 'الصومعة'], <String>['Mouzaia', 'موزاية'], <String>['Souhane', 'صوحان'], <String>['Meftah', 'مفتاح'], <String>['Ouled Slama', 'أولاد سلامة'],
  <String>['Boufarik', 'بوفاريك'], <String>['Larbaa', 'الأربعاء'], <String>['Oued Djer', 'وادي جر'], <String>['Beni-Tamou', 'بني تامو'], <String>['Bouarfa', 'بوعرفة'],
  <String>['Beni Mered', 'بني مراد'], <String>['Bougara', 'بوقرة'], <String>['Guerrouaou', 'قرواو'], <String>['Ain Romana', 'عين الرمانة'], <String>['Djebabra', 'جبابرة'],
];

const List<String> kBoundarySources = <String>[
  'https://cdn.jsdelivr.net/npm/geoalgeria@2.7.0/data/geojson/commune-boundaries/9.geojson',
  'https://unpkg.com/geoalgeria@2.7.0/data/geojson/commune-boundaries/9.geojson',
];

const String _accents = 'àâäáãåçéèêëíìîïñóòôöõúùûüýÿ';
const String _plain = 'aaaaaaceeeeiiiinooooouuuuyy';

String normName(String s) {
  final sb = StringBuffer();
  for (final r in s.toLowerCase().runes) {
    final ch = String.fromCharCode(r);
    final i = _accents.indexOf(ch);
    final c = i >= 0 ? _plain[i] : ch;
    if (RegExp(r'[a-z0-9\u0600-\u06FF]').hasMatch(c)) sb.write(c);
  }
  return sb.toString();
}

Color communeColor(int i) => HSLColor.fromAHSL(1, (i * 137.508 + 262) % 360, 0.72, 0.62).toColor();

typedef Ring = List<List<double>>; // [[lng, lat], ...]

class Commune {
  Commune({required this.id, required this.fr, required this.ar, required this.daira, required this.order, required this.polys});
  final String id;
  final String fr;
  final String ar;
  final String daira;
  final int order;
  final List<List<Ring>> polys; // مضلّع ← حلقات (الأولى الخارجية والباقي ثقوب)
  int idx = 0;
  Color color = const Color(0xFF8B5CF6);
  double minLng = 999, maxLng = -999, minLat = 999, maxLat = -999;

  double get cLng => (minLng + maxLng) / 2;
  double get cLat => (minLat + maxLat) / 2;
  String get hex => hexOf(color);

  void measure() {
    for (final poly in polys) {
      for (final ring in poly) {
        for (final p in ring) {
          minLng = math.min(minLng, p[0]);
          maxLng = math.max(maxLng, p[0]);
          minLat = math.min(minLat, p[1]);
          maxLat = math.max(maxLat, p[1]);
        }
      }
    }
  }

  static bool _inRing(double lng, double lat, Ring ring) {
    var inside = false;
    for (var i = 0, j = ring.length - 1; i < ring.length; j = i++) {
      final xi = ring[i][0], yi = ring[i][1], xj = ring[j][0], yj = ring[j][1];
      if (((yi > lat) != (yj > lat)) && (lng < (xj - xi) * (lat - yi) / (yj - yi) + xi)) inside = !inside;
    }
    return inside;
  }

  bool contains(double lng, double lat) {
    if (lng < minLng || lng > maxLng || lat < minLat || lat > maxLat) return false;
    for (final poly in polys) {
      if (poly.isEmpty || !_inRing(lng, lat, poly[0])) continue;
      var hole = false;
      for (var k = 1; k < poly.length; k++) {
        if (_inRing(lng, lat, poly[k])) {
          hole = true;
          break;
        }
      }
      if (!hole) return true;
    }
    return false;
  }
}

/// تبسيط دوغلاس-بوكر (تكراري كي لا نتجاوز عمق الاستدعاء)
Ring _simplify(Ring pts, double tol) {
  if (pts.length <= 8) return pts;
  final keep = List<bool>.filled(pts.length, false);
  keep[0] = true;
  keep[pts.length - 1] = true;
  final stack = <List<int>>[<int>[0, pts.length - 1]];
  final t2 = tol * tol;
  while (stack.isNotEmpty) {
    final seg = stack.removeLast();
    final a = pts[seg[0]], b = pts[seg[1]];
    final dx = b[0] - a[0], dy = b[1] - a[1];
    final len2 = dx * dx + dy * dy;
    var maxD = 0.0;
    var idx = -1;
    for (var i = seg[0] + 1; i < seg[1]; i++) {
      final p = pts[i];
      double d;
      if (len2 == 0) {
        final ex = p[0] - a[0], ey = p[1] - a[1];
        d = ex * ex + ey * ey;
      } else {
        var t = ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / len2;
        t = t < 0 ? 0 : (t > 1 ? 1 : t);
        final ex = p[0] - (a[0] + t * dx), ey = p[1] - (a[1] + t * dy);
        d = ex * ex + ey * ey;
      }
      if (d > maxD) {
        maxD = d;
        idx = i;
      }
    }
    if (idx > 0 && maxD > t2) {
      keep[idx] = true;
      stack.add(<int>[seg[0], idx]);
      stack.add(<int>[idx, seg[1]]);
    }
  }
  final out = <List<double>>[];
  for (var i = 0; i < pts.length; i++) {
    if (keep[i]) out.add(pts[i]);
  }
  return out.length >= 4 ? out : pts;
}

Ring _ring(dynamic r) {
  final out = <List<double>>[];
  if (r is List) {
    for (final p in r) {
      if (p is List && p.length >= 2) out.add(<double>[toD(p[0]), toD(p[1])]);
    }
  }
  return out;
}

List<Ring> _poly(dynamic rings, double tol) {
  final out = <Ring>[];
  if (rings is List) {
    for (final r in rings) {
      final rr = _ring(r);
      if (rr.length >= 4) out.add(_simplify(rr, tol));
    }
  }
  return out;
}

class Communes extends ChangeNotifier {
  List<Commune> list = <Commune>[];
  Map<String, Commune> byId = <String, Commune>{};
  String status = 'idle'; // idle | loading | ready | error
  String error = '';

  Commune? byIdOrNull(String id) => byId[id];
  String nameOf(String id) {
    final c = byId[id];
    if (c != null) return c.ar;
    return id;
  }

  /// البلدية التي تحتوي النقطة (أو null)
  Commune? at(double lat, double lng) {
    for (final c in list) {
      if (c.contains(lng, lat)) return c;
    }
    return null;
  }

  /// GeoJSON جاهز للخريطة (كل بلدية بلونها)
  Map<String, dynamic> featureCollection() {
    return <String, dynamic>{
      'type': 'FeatureCollection',
      'features': <dynamic>[
        for (final c in list)
          <String, dynamic>{
            'type': 'Feature',
            'properties': <String, dynamic>{'id': c.id, 'name': c.ar, 'color': c.hex},
            'geometry': <String, dynamic>{'type': 'MultiPolygon', 'coordinates': c.polys},
          },
      ],
    };
  }

  Map<String, dynamic> labelsCollection() {
    return <String, dynamic>{
      'type': 'FeatureCollection',
      'features': <dynamic>[
        for (final c in list)
          <String, dynamic>{
            'type': 'Feature',
            'properties': <String, dynamic>{'name': c.ar},
            'geometry': <String, dynamic>{'type': 'Point', 'coordinates': <double>[c.cLng, c.cLat]},
          },
      ],
    };
  }

  bool _apply(dynamic fc) {
    if (fc is! Map || fc['features'] is! List) return false;
    final out = <Commune>[];
    for (final f in fc['features'] as List) {
      if (f is! Map) continue;
      final p = f['properties'] is Map ? Map<String, dynamic>.from(f['properties'] as Map) : <String, dynamic>{};
      final g = f['geometry'];
      if (g is! Map) continue;
      final w = p['wilaya_code'] != null ? toS(p['wilaya_code']).replaceFirst(RegExp(r'^0+'), '') : '9';
      if (w != '9') continue;
      final frName = toS(p['name_fr']).isNotEmpty ? toS(p['name_fr']) : toS(p['name']);
      var order = 99;
      var tAr = '';
      var tFr = frName;
      for (var i = 0; i < kCommuneTable.length; i++) {
        if (normName(kCommuneTable[i][0]) == normName(frName)) {
          order = i;
          tAr = kCommuneTable[i][1];
          tFr = kCommuneTable[i][0];
          break;
        }
      }
      final polys = <List<Ring>>[];
      if (g['type'] == 'Polygon') {
        polys.add(_poly(g['coordinates'], 0.0002));
      } else if (g['type'] == 'MultiPolygon' && g['coordinates'] is List) {
        for (final pl in g['coordinates'] as List) {
          polys.add(_poly(pl, 0.0002));
        }
      } else {
        continue;
      }
      polys.removeWhere((x) => x.isEmpty);
      if (polys.isEmpty) continue;
      final id = toS(p['code_commune']).isNotEmpty ? toS(p['code_commune']) : 'c${normName(frName)}';
      out.add(Commune(
        id: id,
        fr: tFr,
        ar: toS(p['name_ar']).isNotEmpty ? toS(p['name_ar']) : (tAr.isNotEmpty ? tAr : frName),
        daira: toS(p['daira']),
        order: order,
        polys: polys,
      ));
    }
    if (out.length < 20) return false;
    out.sort((a, b) => a.order != b.order ? a.order.compareTo(b.order) : a.fr.compareTo(b.fr));
    for (var i = 0; i < out.length; i++) {
      out[i].idx = i;
      out[i].color = communeColor(i);
      out[i].measure();
    }
    list = out;
    byId = <String, Commune>{for (final c in out) c.id: c};
    return true;
  }

  /// ذاكرة الهاتف ← الإنترنت. لا نختلق حدودًا عند الفشل.
  Future<void> load(Disk disk) async {
    status = 'loading';
    notifyListeners();
    final cached = await disk.read('communes');
    if (cached != null && _apply(cached)) {
      status = 'ready';
      notifyListeners();
      return;
    }
    var last = '';
    for (final url in kBoundarySources) {
      try {
        final r = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 40));
        if (r.statusCode != 200) throw Exception('HTTP ${r.statusCode}');
        final fc = jsonDecode(utf8.decode(r.bodyBytes));
        if (!_apply(fc)) throw Exception('بنية غير متوقعة');
        await disk.write('communes', <String, dynamic>{
          'type': 'FeatureCollection',
          'features': <dynamic>[
            for (final c in list)
              <String, dynamic>{
                'type': 'Feature',
                'properties': <String, dynamic>{'name_fr': c.fr, 'name_ar': c.ar, 'wilaya_code': '9', 'code_commune': c.id, 'daira': c.daira},
                'geometry': <String, dynamic>{'type': 'MultiPolygon', 'coordinates': c.polys},
              },
          ],
        });
        status = 'ready';
        error = '';
        notifyListeners();
        return;
      } catch (e) {
        last = e.toString();
      }
    }
    status = 'error';
    error = last;
    notifyListeners();
  }
}
