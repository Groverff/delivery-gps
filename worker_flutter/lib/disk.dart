import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// تخزين JSON بسيط على الجهاز (يعمل دون إنترنت). الكتابة ذرّية: ملف مؤقت ثم إعادة تسمية.
class Disk {
  Directory? _dir;

  Future<void> init() async {
    _dir = await getApplicationDocumentsDirectory();
  }

  File _f(String name) => File('${_dir!.path}/$name.json');

  Future<dynamic> read(String name) async {
    try {
      final f = _f(name);
      if (!await f.exists()) return null;
      return jsonDecode(await f.readAsString());
    } catch (_) {
      return null;
    }
  }

  Future<void> write(String name, Object data) async {
    try {
      final f = _f(name);
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsString(jsonEncode(data), flush: true);
      await tmp.rename(f.path);
    } catch (_) {
      // تجاهل: لا نريد إيقاف التطبيق بسبب فشل كتابة
    }
  }

  Future<void> delete(String name) async {
    try {
      final f = _f(name);
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }
}
