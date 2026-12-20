import 'package:url_launcher/url_launcher.dart';

import 'util.dart';

/// واتساب على رقم معيّن والنص جاهز (أو بلا رقم لاختيار جهة اتصال). false إن تعذّر.
Future<bool> openWhatsapp(String phone, String text) async {
  final n = waNumber(phone);
  final enc = Uri.encodeComponent(text);
  final uri = Uri.parse(n != null ? 'https://wa.me/$n?text=$enc' : 'https://wa.me/?text=$enc');
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}

Future<bool> callPhone(String phone) async {
  try {
    return await launchUrl(Uri.parse('tel:${phone.replaceAll(' ', '')}'));
  } catch (_) {
    return false;
  }
}

/// يفتح موقعًا في تطبيق الخرائط
Future<bool> openMapsAt(double lat, double lng) async {
  try {
    return await launchUrl(Uri.parse('geo:$lat,$lng?q=$lat,$lng'), mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}
