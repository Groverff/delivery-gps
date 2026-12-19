import 'package:flutter/material.dart';

/// أنواع الأماكن التجارية (يطابق الحقل kind في قاعدة البيانات).
class KindInfo {
  const KindInfo(this.id, this.label, this.short, this.icon, this.color, this.hex);
  final String id;
  final String label;
  final String short;
  final IconData icon;
  final Color color;
  final String hex; // للخريطة

  String get sellHint => label;
}

const List<KindInfo> kKinds = <KindInfo>[
  KindInfo('shop', 'محل / بقالة', 'محل', Icons.storefront_rounded, Color(0xFF8B5CF6), '#8B5CF6'),
  KindInfo('supermarket', 'سوبرماركت', 'سوبرماركت', Icons.local_grocery_store_rounded, Color(0xFF34D399), '#34D399'),
  KindInfo('hyper', 'هايبرماركت', 'هايبر', Icons.shopping_basket_rounded, Color(0xFF22D3EE), '#22D3EE'),
  KindInfo('mall', 'مول / مركز تجاري', 'مول', Icons.local_mall_rounded, Color(0xFFF472B6), '#F472B6'),
  KindInfo('wholesale', 'جملة / مخزن', 'جملة', Icons.warehouse_rounded, Color(0xFFFBBF24), '#FBBF24'),
  KindInfo('pharmacy', 'صيدلية / براباراما', 'صيدلية', Icons.local_pharmacy_rounded, Color(0xFF60A5FA), '#60A5FA'),
  KindInfo('horeca', 'مطعم / مقهى / فندق', 'مطعم', Icons.restaurant_rounded, Color(0xFFFB923C), '#FB923C'),
  KindInfo('institution', 'مؤسسة / مدرسة / إدارة', 'مؤسسة', Icons.domain_rounded, Color(0xFF94A3B8), '#94A3B8'),
  KindInfo('other', 'أخرى', 'أخرى', Icons.more_horiz_rounded, Color(0xFF9B8FBF), '#9B8FBF'),
];

KindInfo kindOf(String id) {
  for (final k in kKinds) {
    if (k.id == id) return k;
  }
  return kKinds.first;
}

/// تعبير MapLibre يلوّن النقطة حسب النوع (match على الخاصية kind).
List<dynamic> kindColorExpr() {
  final e = <dynamic>['match', <dynamic>['get', 'kind']];
  for (final k in kKinds) {
    e
      ..add(k.id)
      ..add(k.hex);
  }
  e.add(kKinds.first.hex);
  return e;
}
