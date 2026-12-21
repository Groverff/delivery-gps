import 'dart:math' as math;

double toD(dynamic v) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v) ?? 0.0;
  return 0.0;
}

String toS(dynamic v) => v == null ? '' : v.toString();

final math.Random _rnd = math.Random.secure();

String uid(String prefix) {
  const a = '0123456789abcdefghijklmnopqrstuvwxyz';
  final tail = List<String>.generate(5, (_) => a[_rnd.nextInt(a.length)]).join();
  return prefix + DateTime.now().millisecondsSinceEpoch.toRadixString(36) + tail;
}

String two(int n) => n < 10 ? '0$n' : '$n';
String hhmm(DateTime d) => '${two(d.hour)}:${two(d.minute)}';
String ymd(DateTime d) => '${d.year}-${two(d.month)}-${two(d.day)}';
String dmy(DateTime d) => '${two(d.day)}/${two(d.month)}/${d.year}';

/// 12,345 — أرقام لاتينية. يُقرَّب للصحيح عند ≥ 10.
String money(double n) {
  final neg = n < 0;
  final a = n.abs();
  final r = a >= 10 ? a.roundToDouble() : (a * 100).roundToDouble() / 100;
  var s = r == r.truncateToDouble() ? r.toInt().toString() : r.toStringAsFixed(2);
  final parts = s.split('.');
  parts[0] = parts[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => ',');
  s = parts.join('.');
  return neg ? '-$s' : s;
}

/// يحوّل الأرقام العربية-الهندية (٠١٢…) إلى لاتينية ويقبل الفاصلة العشرية العربية
String normDigits(String s) {
  const ar = '٠١٢٣٤٥٦٧٨٩';
  final sb = StringBuffer();
  for (final r in s.runes) {
    final ch = String.fromCharCode(r);
    final i = ar.indexOf(ch);
    if (i >= 0) {
      sb.write(i);
    } else if (ch == '٫' || ch == '،' || ch == ',') {
      sb.write('.');
    } else {
      sb.write(ch);
    }
  }
  return sb.toString();
}

double parseNum(String s) => double.tryParse(normDigits(s).trim()) ?? 0.0;

String qtyStr(double q) {
  if (q == q.truncateToDouble()) return q.toInt().toString();
  var s = q.toStringAsFixed(2);
  while (s.endsWith('0')) {
    s = s.substring(0, s.length - 1);
  }
  if (s.endsWith('.')) s = s.substring(0, s.length - 1);
  return s;
}

/// «4 صندوق + 2» لعدد قطع [pieces] وصندوق يحوي [perBox] قطعة. فارغ إن لم تكتمل صندوقًا.
String boxText(double pieces, double perBox) {
  if (perBox < 2 || pieces < perBox) return '';
  final b = (pieces / perBox).floorToDouble();
  final r = (pieces - b * perBox) * 100;
  final rest = r.roundToDouble() / 100;
  return rest == 0 ? '${qtyStr(b)} صندوق' : '${qtyStr(b)} صندوق + ${qtyStr(rest)}';
}

String distStr(double meters) {
  if (meters < 950) return '${(meters / 10).round() * 10} م';
  final km = meters / 1000;
  return '${km < 10 ? km.toStringAsFixed(1) : km.round().toString()} كم';
}

String durStr(double seconds) {
  final m = (seconds / 60).round();
  if (m < 60) return '$m د';
  return '${m ~/ 60} س ${two(m % 60)} د';
}

/// يحوّل رقم هاتف جزائري إلى صيغة دولية بلا + لاستعمالها في wa.me. يعيد null إن لم يصلح.
String? waNumber(String raw) {
  var d = raw.replaceAll(RegExp(r'[^0-9+]'), '');
  if (d.startsWith('+')) d = d.substring(1);
  if (d.startsWith('00')) d = d.substring(2);
  if (d.startsWith('213')) return d.length >= 11 ? d : null;
  if (d.startsWith('0')) {
    d = '213${d.substring(1)}';
  } else if (d.length == 9) {
    d = '213$d';
  }
  return d.length >= 11 ? d : null;
}

double _rad(double d) => d * math.pi / 180.0;
double _deg(double r) => r * 180.0 / math.pi;

double hav(double lat1, double lng1, double lat2, double lng2) {
  const r = 6371000.0;
  final dLat = _rad(lat2 - lat1);
  final dLng = _rad(lng2 - lng1);
  final s1 = math.sin(dLat / 2);
  final s2 = math.sin(dLng / 2);
  final a = s1 * s1 + math.cos(_rad(lat1)) * math.cos(_rad(lat2)) * s2 * s2;
  return 2 * r * math.asin(math.min(1.0, math.sqrt(a)));
}

double bearing(double lat1, double lng1, double lat2, double lng2) {
  final y = math.sin(_rad(lng2 - lng1)) * math.cos(_rad(lat2));
  final x = math.cos(_rad(lat1)) * math.sin(_rad(lat2)) -
      math.sin(_rad(lat1)) * math.cos(_rad(lat2)) * math.cos(_rad(lng2 - lng1));
  return (_deg(math.atan2(y, x)) + 360.0) % 360.0;
}

/// نقطة على بعد [meters] من (lat,lng) باتجاه [bearingDeg]
List<double> destination(double lat, double lng, double bearingDeg, double meters) {
  const r = 6371000.0;
  final d = meters / r;
  final b = _rad(bearingDeg);
  final p1 = _rad(lat);
  final l1 = _rad(lng);
  final p2 = math.asin(math.sin(p1) * math.cos(d) + math.cos(p1) * math.sin(d) * math.cos(b));
  final l2 = l1 + math.atan2(math.sin(b) * math.sin(d) * math.cos(p1), math.cos(d) - math.sin(p1) * math.sin(p2));
  return [_deg(p2), _deg(l2)];
}

class GeoPt {
  final String id;
  final double lat;
  final double lng;
  const GeoPt(this.id, this.lat, this.lng);
}

/// ترتيب زيارة مقترح: الأقرب فالأقرب انطلاقًا من موقعك ثم تحسين 2-opt. يعيد المعرّفات بالترتيب.
List<String> bestOrder(double fromLat, double fromLng, List<GeoPt> pts) {
  if (pts.length < 2) return pts.map((p) => p.id).toList();
  final n = pts.length;
  final d = List<List<double>>.generate(n, (i) => List<double>.generate(n, (j) => hav(pts[i].lat, pts[i].lng, pts[j].lat, pts[j].lng)));
  final left = List<int>.generate(n, (i) => i);
  final order = <int>[];
  var cl = fromLat;
  var cg = fromLng;
  while (left.isNotEmpty) {
    var bi = 0;
    var bd = double.infinity;
    for (var k = 0; k < left.length; k++) {
      final p = pts[left[k]];
      final dd = hav(cl, cg, p.lat, p.lng);
      if (dd < bd) {
        bd = dd;
        bi = k;
      }
    }
    final pick = left.removeAt(bi);
    order.add(pick);
    cl = pts[pick].lat;
    cg = pts[pick].lng;
  }
  if (n <= 60) {
    var improved = true;
    var guard = 0;
    while (improved && guard < 40) {
      improved = false;
      guard++;
      for (var i = 0; i < n - 1; i++) {
        for (var j = i + 1; j < n; j++) {
          final a = i == 0 ? hav(fromLat, fromLng, pts[order[0]].lat, pts[order[0]].lng) : d[order[i - 1]][order[i]];
          final b = j == n - 1 ? 0.0 : d[order[j]][order[j + 1]];
          final a2 = i == 0 ? hav(fromLat, fromLng, pts[order[j]].lat, pts[order[j]].lng) : d[order[i - 1]][order[j]];
          final b2 = j == n - 1 ? 0.0 : d[order[i]][order[j + 1]];
          if (a2 + b2 + 0.5 < a + b) {
            final seg = order.sublist(i, j + 1).reversed.toList();
            order.replaceRange(i, j + 1, seg);
            improved = true;
          }
        }
      }
    }
  }
  return order.map((i) => pts[i].id).toList();
}
