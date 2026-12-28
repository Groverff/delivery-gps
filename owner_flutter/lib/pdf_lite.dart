import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// صفحة PDF من صورة RGBA خام.
class PdfPageImg {
  PdfPageImg(this.rgba, this.w, this.h);
  final Uint8List rgba;
  final int w;
  final int h;
}

/// يبني ملف PDF بسيطًا: كل صفحة A4 فيها صورة واحدة بكامل الصفحة (بلا أي حزمة خارجية).
Uint8List pdfFromImages(List<PdfPageImg> pages) {
  final out = BytesBuilder(copy: false);
  final offsets = <int>[];
  var pos = 0;

  void raw(List<int> b) {
    out.add(b);
    pos += b.length;
  }

  void txt(String s) => raw(latin1.encode(s));

  void obj(int n) {
    offsets.add(pos);
    txt('$n 0 obj\n');
  }

  txt('%PDF-1.4\n');
  raw(<int>[0x25, 0xE2, 0xE3, 0xCF, 0xD3, 0x0A]);
  obj(1);
  txt('<< /Type /Catalog /Pages 2 0 R >>\nendobj\n');
  obj(2);
  final kids = StringBuffer();
  for (var i = 0; i < pages.length; i++) {
    kids.write('${3 + i * 3} 0 R ');
  }
  txt('<< /Type /Pages /Kids [${kids.toString().trim()}] /Count ${pages.length} >>\nendobj\n');

  for (var i = 0; i < pages.length; i++) {
    final p = pages[i];
    final pn = 3 + i * 3;
    final cn = pn + 1;
    final im = pn + 2;
    obj(pn);
    txt('<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595.28 841.89] /Resources << /XObject << /Im0 $im 0 R >> >> /Contents $cn 0 R >>\nendobj\n');

    final content = latin1.encode('q 595.28 0 0 841.89 0 0 cm /Im0 Do Q\n');
    obj(cn);
    txt('<< /Length ${content.length} >>\nstream\n');
    raw(content);
    txt('endstream\nendobj\n');

    final px = p.w * p.h;
    final rgb = Uint8List(px * 3);
    var s = 0;
    var d = 0;
    for (var k = 0; k < px; k++) {
      rgb[d] = p.rgba[s];
      rgb[d + 1] = p.rgba[s + 1];
      rgb[d + 2] = p.rgba[s + 2];
      s += 4;
      d += 3;
    }
    final z = ZLibCodec(level: 6).encode(rgb);
    obj(im);
    txt('<< /Type /XObject /Subtype /Image /Width ${p.w} /Height ${p.h} /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /FlateDecode /Length ${z.length} >>\nstream\n');
    raw(z);
    txt('\nendstream\nendobj\n');
  }

  final xref = pos;
  final n = 2 + pages.length * 3;
  txt('xref\n0 ${n + 1}\n');
  txt('0000000000 65535 f \n');
  for (final o in offsets) {
    txt('${o.toString().padLeft(10, '0')} 00000 n \n');
  }
  txt('trailer\n<< /Size ${n + 1} /Root 1 0 R >>\nstartxref\n$xref\n%%EOF\n');
  return out.takeBytes();
}

/// يحفظ البيانات مؤقتًا ويفتح قائمة المشاركة (واتساب، بريد، ملفات…).
Future<void> shareBytes(Uint8List bytes, String fileName, {String? text}) async {
  final dir = await getTemporaryDirectory();
  final f = File('${dir.path}/$fileName');
  await f.writeAsBytes(bytes, flush: true);
  await SharePlus.instance.share(ShareParams(files: <XFile>[XFile(f.path)], text: text));
}
