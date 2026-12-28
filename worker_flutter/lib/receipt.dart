import 'models.dart';
import 'state.dart';
import 'util.dart';

const List<String> _days = <String>['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];

/// اسم اليوم بالعربية
String dayNameAr(DateTime d) => _days[(d.weekday - 1) % 7];

/// السجل التجاري والرقم الجبائي كسطر واحد (من إعدادات المالك)
String businessIdsOf(Map<String, dynamic> b) {
  final p = <String>[
    if (toS(b['rc']).trim().isNotEmpty) 'RC: ${toS(b['rc']).trim()}',
    if (toS(b['nif']).trim().isNotEmpty) 'NIF: ${toS(b['nif']).trim()}',
  ];
  return p.join('     ');
}

class ReceiptGroup {
  final String company;
  final List<Line> lines;
  ReceiptGroup(this.company, this.lines);

  double get subtotal {
    var t = 0.0;
    for (final l in lines) {
      t += l.total;
    }
    return (t * 100).roundToDouble() / 100;
  }
}

/// كل ما يلزم لرسم الوصل (وصل تسليم أو سند قبض)
class ReceiptData {
  final bool isPayment;
  final String no;
  final DateTime time;
  final String business;
  final String businessPhone;
  final String businessAddress;
  final String businessIds;
  final String worker;
  final String shop;
  final String shopOwner;
  final String shopPhone;
  final String shopAddress;
  final String commune;
  final String currency;
  final List<ReceiptGroup> groups;
  final double total; // مجموع السلع (أو مبلغ التحصيل)
  final double paid; // المدفوع في هذه العملية
  final double? prevBalance;
  final double? newBalance;
  final String footer;
  final Map<String, double> perBox; // معرّف المنتج ← عدد القطع في صندوقه (إن عُرف)

  ReceiptData({
    required this.isPayment,
    required this.no,
    required this.time,
    required this.business,
    required this.businessPhone,
    required this.businessAddress,
    required this.businessIds,
    required this.worker,
    required this.shop,
    required this.shopOwner,
    required this.shopPhone,
    required this.shopAddress,
    required this.commune,
    required this.currency,
    required this.groups,
    required this.total,
    required this.paid,
    required this.prevBalance,
    required this.newBalance,
    required this.footer,
    this.perBox = const <String, double>{},
  });

  double get remaining => (total - paid) < 0 ? 0 : total - paid;
  int get itemCount => groups.fold<int>(0, (a, g) => a + g.lines.length);
  double get qtyTotal => groups.fold<double>(0, (a, g) => a + g.lines.fold<double>(0, (b, l) => b + l.qty));
  bool get multiCompany => groups.length > 1;

  /// عدد الصناديق الكاملة في الوصل (حسب عدد القطع في صندوق كل منتج)
  int get fullBoxes {
    var n = 0;
    for (final g in groups) {
      for (final l in g.lines) {
        final per = perBox[l.pid] ?? 0;
        if (per >= 2) n += (l.qty / per).floor();
      }
    }
    return n;
  }

  /// «يعادل 2 صندوق + 3» لسطر كميته تكمل صندوقًا أو أكثر (فارغ غير ذلك)
  String boxNote(Line l) {
    final t = boxText(l.qty, perBox[l.pid] ?? 0);
    return t.isEmpty ? '' : 'يعادل $t';
  }
  String get companies => groups.map((g) => g.company).where((c) => c.isNotEmpty).join('، ');
}

List<ReceiptGroup> _group(List<Line> lines) {
  final order = <String>[];
  final map = <String, List<Line>>{};
  for (final l in lines) {
    final k = l.company.trim();
    if (!map.containsKey(k)) {
      map[k] = <Line>[];
      order.add(k);
    }
    map[k]!.add(l);
  }
  return order.map((k) => ReceiptGroup(k, map[k]!)).toList();
}

Map<String, double> _boxes(AppState st, List<Line> lines) {
  final m = <String, double>{};
  for (final l in lines) {
    final p = st.productById(l.pid);
    if (p == null) continue;
    final n = st.boxOf(p);
    if (n >= 2) m[l.pid] = n;
  }
  return m;
}

ReceiptData receiptForSale(AppState st, SaleRec s) {
  final shop = st.shopById(s.shopId);
  final b = st.business;
  final prev = s.balBefore;
  return ReceiptData(
    isPayment: false,
    no: s.receiptNo,
    time: s.time,
    business: toS(b['name']),
    businessPhone: toS(b['phone']),
    businessAddress: toS(b['address']),
    businessIds: businessIdsOf(b),
    worker: st.workerName,
    shop: st.placeName(shop),
    shopOwner: shop?.owner ?? '',
    shopPhone: shop?.phone ?? '',
    shopAddress: shop?.address ?? '',
    commune: shop?.commune ?? '',
    currency: st.currency,
    groups: _group(s.lines),
    total: s.total,
    paid: s.paid,
    prevBalance: prev,
    newBalance: prev == null ? null : prev + s.total - s.paid,
    footer: toS(b['footer']).isEmpty ? 'شكرًا لثقتكم' : toS(b['footer']),
    perBox: _boxes(st, s.lines),
  );
}

ReceiptData receiptForPayment(AppState st, PayRec p) {
  final shop = st.shopById(p.shopId);
  final b = st.business;
  final prev = p.balBefore;
  return ReceiptData(
    isPayment: true,
    no: p.receiptNo,
    time: p.time,
    business: toS(b['name']),
    businessPhone: toS(b['phone']),
    businessAddress: toS(b['address']),
    businessIds: businessIdsOf(b),
    worker: st.workerName,
    shop: st.placeName(shop),
    shopOwner: shop?.owner ?? '',
    shopPhone: shop?.phone ?? '',
    shopAddress: shop?.address ?? '',
    commune: shop?.commune ?? '',
    currency: st.currency,
    groups: <ReceiptGroup>[],
    total: p.amount,
    paid: p.amount,
    prevBalance: prev,
    newBalance: prev == null ? null : prev - p.amount,
    footer: toS(b['footer']).isEmpty ? 'شكرًا لثقتكم' : toS(b['footer']),
  );
}

/// نص الوصل لإرساله عبر واتساب إلى صاحب المتجر
String receiptText(ReceiptData r) {
  final sb = StringBuffer();
  final cur = r.currency;
  const bar = '━━━━━━━━━━━━━━';
  if (r.business.isNotEmpty) sb.writeln('*${r.business}*');
  final contact = <String>[if (r.businessAddress.isNotEmpty) r.businessAddress, if (r.businessPhone.isNotEmpty) '☎ ${r.businessPhone}'].join('  •  ');
  if (contact.isNotEmpty) sb.writeln(contact);
  if (r.businessIds.isNotEmpty) sb.writeln(r.businessIds);
  sb.writeln(bar);
  sb.writeln(r.isPayment ? '🧾 *سند قبض* #${r.no}' : '🧾 *وصل تسليم* #${r.no}');
  sb.writeln('📅 ${dayNameAr(r.time)} ${dmy(r.time)} • ${hhmm(r.time)}');
  sb.writeln('🏪 العميل: *${r.shop}*${r.shopOwner.isEmpty ? '' : ' — ${r.shopOwner}'}');
  sb.writeln('👤 المندوب: ${r.worker}');
  if (!r.isPayment) {
    var n = 0;
    for (final g in r.groups) {
      sb.writeln(bar);
      if (g.company.isNotEmpty) sb.writeln('🏢 *${g.company}*');
      for (final l in g.lines) {
        n++;
        sb.writeln('$n. ${l.name}');
        sb.writeln(l.price == 0 ? '    ${qtyStr(l.qty)}${l.unit.isEmpty ? '' : ' ${l.unit}'} — *مجانًا* 🎁' : '    ${qtyStr(l.qty)}${l.unit.isEmpty ? '' : ' ${l.unit}'} × ${money(l.price)} = *${money(l.total)}*');
        final bn = r.boxNote(l);
        if (bn.isNotEmpty) sb.writeln('    ($bn)');
      }
      if (r.multiCompany) sb.writeln('المجموع الجزئي: ${money(g.subtotal)} $cur');
    }
    sb.writeln(bar);
    sb.writeln('الأصناف: ${r.itemCount} • الكميات: ${qtyStr(r.qtyTotal)}${r.fullBoxes > 0 ? ' • الصناديق: ${r.fullBoxes}' : ''}');
    sb.writeln('💰 *الإجمالي: ${money(r.total)} $cur*');
    sb.writeln('المدفوع: ${money(r.paid)} $cur');
    sb.writeln(r.remaining > 0.5 ? '⏳ المتبقي: *${money(r.remaining)} $cur*' : '✅ مدفوع بالكامل');
  } else {
    sb.writeln(bar);
    sb.writeln('💰 *المبلغ المستلَم: ${money(r.total)} $cur*');
  }
  if (r.prevBalance != null && r.newBalance != null) {
    sb.writeln(bar);
    sb.writeln('الرصيد السابق: ${money(r.prevBalance!)} $cur');
    sb.writeln(r.isPayment ? '*المتبقي عليه: ${money(r.newBalance!)} $cur*' : '*إجمالي المستحق: ${money(r.newBalance!)} $cur*');
  }
  sb.writeln(bar);
  sb.write(r.footer);
  return sb.toString();
}
