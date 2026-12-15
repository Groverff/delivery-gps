import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:cross_file/cross_file.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'escpos.dart';
import 'receipt.dart';
import 'receipt_render.dart';
import 'util.dart';

/// كل ما يتصل بالنظام (مشاركة، واتساب، طابعة) في مكان واحد لسهولة الإصلاح.
class Io {
  /// يحفظ الصورة مؤقتًا ويفتح قائمة المشاركة (واتساب، طابعة، ملفات…)
  static Future<void> shareImage(Uint8List png, String name, {String? text}) async {
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/$name');
    await f.writeAsBytes(png, flush: true);
    await SharePlus.instance.share(ShareParams(files: <XFile>[XFile(f.path)], text: text));
  }

  /// يفتح واتساب على رقم صاحب المحل والنص جاهز. false إن تعذّر.
  static Future<bool> whatsappText(String phone, String text) async {
    final n = waNumber(phone);
    final enc = Uri.encodeComponent(text);
    final uri = Uri.parse(n != null ? 'https://wa.me/$n?text=$enc' : 'https://wa.me/?text=$enc');
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  static Future<bool> call(String phone) async {
    try {
      return await launchUrl(Uri.parse('tel:${phone.replaceAll(' ', '')}'));
    } catch (_) {
      return false;
    }
  }

  // ───────── طابعة بلوتوث حرارية ─────────
  static Future<bool> _btPerm() async {
    try {
      final s = await Permission.bluetoothConnect.request();
      return s.isGranted;
    } catch (_) {
      return false;
    }
  }

  /// الطابعات المقترنة بالهاتف (يجب اقترانها أولًا من إعدادات بلوتوث الهاتف)
  static Future<List<BluetoothInfo>> pairedPrinters() async {
    if (!await _btPerm()) return <BluetoothInfo>[];
    try {
      return await PrintBluetoothThermal.pairedBluetooths;
    } catch (_) {
      return <BluetoothInfo>[];
    }
  }

  /// يطبع الوصل مباشرة. يعيد null عند النجاح أو رمز الخطأ.
  static Future<String?> printReceipt(ReceiptData r, String mac, int paperMm) async {
    if (!await _btPerm()) return 'bt_permission';
    try {
      final raw = await receiptRaw(r, width: paperMm >= 80 ? 576 : 384);
      final bytes = escposImage(raw.rgba, raw.w, raw.h);
      var connected = false;
      try {
        connected = await PrintBluetoothThermal.connectionStatus;
      } catch (_) {}
      if (!connected) {
        final c = await PrintBluetoothThermal.connect(macPrinterAddress: mac);
        if (!c) return 'connect_failed';
      }
      const step = 2048;
      for (var i = 0; i < bytes.length; i += step) {
        final end = i + step > bytes.length ? bytes.length : i + step;
        final ok = await PrintBluetoothThermal.writeBytes(bytes.sublist(i, end));
        if (!ok) return 'write_failed';
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
      return null;
    } catch (_) {
      return 'print_error';
    }
  }
}
