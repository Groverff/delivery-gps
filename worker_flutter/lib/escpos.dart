import 'dart:math' as math;
import 'dart:typed_data';

/// يحوّل صورة RGBA إلى أوامر ESC/POS (طباعة نقطية GS v 0) للطابعات الحرارية 58/80 مم.
Uint8List escposImage(Uint8List rgba, int w, int h, {bool cut = true}) {
  final out = BytesBuilder();
  out.add(<int>[0x1B, 0x40]); // تهيئة
  final wb = (w + 7) ~/ 8;
  const chunk = 128;
  for (var y0 = 0; y0 < h; y0 += chunk) {
    final rows = math.min(chunk, h - y0);
    out.add(<int>[0x1D, 0x76, 0x30, 0x00, wb & 255, (wb >> 8) & 255, rows & 255, (rows >> 8) & 255]);
    final buf = Uint8List(wb * rows);
    for (var y = 0; y < rows; y++) {
      for (var x = 0; x < w; x++) {
        final i = ((y0 + y) * w + x) * 4;
        final a = rgba[i + 3];
        final lum = (rgba[i] * 299 + rgba[i + 1] * 587 + rgba[i + 2] * 114) ~/ 1000;
        if (a > 127 && lum < 150) {
          buf[y * wb + (x >> 3)] |= (0x80 >> (x & 7));
        }
      }
    }
    out.add(buf);
  }
  out.add(<int>[0x0A, 0x0A, 0x0A]);
  if (cut) out.add(<int>[0x1D, 0x56, 0x00]);
  return out.toBytes();
}
