import 'models.dart';
import 'state.dart';
import 'util.dart';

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
  final String worker;
  final String shop;
  final String shopOwner;
  final String shopPhone;
  final String commune;
  final String currency;
  final List<ReceiptGroup> groups;
  final double total; // مجموع السلع (أو مبلغ التحصيل)
  final double paid; // المدفوع في هذه العملية
  final double? prevBalance;
  final double? newBalance;
  final String footer;

  ReceiptData({
    required this.isPayment,
    required this.no,
    required this.time,
    required this.business,
    required this.businessPhone,
    required this.businessAddress,
    required this.worker,
    required this.shop,
    required this.shopOwner,
    required this.shopPhone,
    required this.commune,
    required this.currency,
    required this.groups,
    required this.total,
    required this.paid,
    required this.prevBalance,
    required this.newBalance,
    required this.footer,
  });

  double get remaining => (total - paid) < 0 ? 0 : total - paid;
  bool get multiCompany => groups.length > 1;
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
    worker: st.workerName,
    shop: st.placeName(shop),
    shopOwner: shop?.owner ?? '',
    shopPhone: shop?.phone ?? '',
    commune: shop?.commune ?? '',
    currency: st.currency,
    groups: _group(s.lines),
    total: s.total,
    paid: s.paid,
    prevBalance: prev,
    newBalance: prev == null ? null : prev + s.total - s.paid,
    footer: toS(b['footer']).isEmpty ? 'شكرًا لثقتكم' : toS(b['footer']),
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
    worker: st.workerName,
    shop: st.placeName(shop),
    shopOwner: shop?.owner ?? '',
    shopPhone: shop?.phone ?? '',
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
  if (r.business.isNotEmpty) sb.writeln('*${r.business}*');
  sb.writeln(r.isPayment ? '🧾 *سند قبض* رقم ${r.no}' : '🧾 *وصل تسليم* رقم ${r.no}');
  sb.writeln('📅 ${dmy(r.time)}  ${hhmm(r.time)}');
  sb.writeln('🏪 المحل: ${r.shop}${r.shopOwner.isEmpty ? '' : ' — ${r.shopOwner}'}');
  sb.writeln('👤 المندوب: ${r.worker}');
  if (!r.isPayment) {
    for (final g in r.groups) {
      sb.writeln('────────────');
      if (g.company.isNotEmpty) sb.writeln('🏢 *${g.company}*');
      for (final l in g.lines) {
        sb.writeln('• ${l.name}: ${qtyStr(l.qty)} × ${money(l.price)} = ${money(l.total)}');
      }
      if (r.multiCompany) sb.writeln('المجموع الجزئي: ${money(g.subtotal)} $cur');
    }
    sb.writeln('────────────');
    sb.writeln('*المجموع: ${money(r.total)} $cur*');
    sb.writeln('المدفوع: ${money(r.paid)} $cur');
    if (r.remaining > 0) sb.writeln('المتبقي: ${money(r.remaining)} $cur');
  } else {
    sb.writeln('────────────');
    sb.writeln('*المبلغ المستلَم: ${money(r.total)} $cur*');
  }
  if (r.prevBalance != null && r.newBalance != null) {
    sb.writeln('الرصيد السابق: ${money(r.prevBalance!)} $cur');
    sb.writeln('*إجمالي المستحق: ${money(r.newBalance!)} $cur*');
  }
  sb.writeln();
  sb.write(r.footer);
  if (r.businessPhone.isNotEmpty) sb.write('\n☎ ${r.businessPhone}');
  return sb.toString();
}
