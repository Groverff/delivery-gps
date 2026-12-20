import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'haptics.dart';
import 'photo.dart';
import 'state.dart';
import 'theme.dart';
import 'widgets.dart';

/// حالة الصورة داخل نموذج الإضافة/التعديل: الصورة المحفوظة (مسار) أو صورة جديدة لم تُرفع بعد.
/// لا نرفع شيئًا إلا عند الضغط على «حفظ» كي لا تتراكم صور يتيمة إن ألغى المستخدم.
class PhotoDraft {
  PhotoDraft(this.path);
  final String path; // الصورة المحفوظة سابقًا ('' = لا شيء)
  Uint8List? bytes; // صورة جديدة التُقطت أو اختيرت
  bool removed = false; // حذفها المستخدم

  bool get has => bytes != null || (path.isNotEmpty && !removed);
}

/// يرفع الصورة الجديدة (إن وُجدت) ويعيد المسار الذي يجب حفظه في السجل.
Future<String> commitPhoto(AppState st, PhotoDraft d, String folder, String id) async {
  if (d.bytes != null) return st.uploadPhoto(folder, id, d.bytes!);
  if (d.removed) return '';
  return d.path;
}

/// بعد نجاح الحفظ: نحذف الصورة القديمة من المخزن إن استُبدلت أو حُذفت.
Future<void> cleanupPhoto(AppState st, PhotoDraft d, String newPath) async {
  if (d.path.isNotEmpty && d.path != newPath) await st.removePhoto(d.path);
}

/// خانة الصورة: مربّع كبير. اضغط عليه ← التقاط صورة / من المعرض / حذف.
class PhotoField extends StatefulWidget {
  const PhotoField({super.key, required this.draft, required this.icon, required this.color, this.label = 'إضافة صورة', this.size = 108});
  final PhotoDraft draft;
  final IconData icon;
  final Color color;
  final String label;
  final double size;

  @override
  State<PhotoField> createState() => _PhotoFieldState();
}

class _PhotoFieldState extends State<PhotoField> {
  bool _busy = false;

  Future<void> _pick(ImageSource src) async {
    setState(() => _busy = true);
    try {
      final x = await ImagePicker().pickImage(source: src, maxWidth: 1280, maxHeight: 1280, imageQuality: 82);
      if (x == null) return;
      final b = await x.readAsBytes();
      if (b.length > 1900000) {
        if (mounted) toast(context, 'الصورة كبيرة جدًا. التقط صورة أخرى أو اختر أصغر', bad: true);
        return;
      }
      widget.draft.bytes = b;
      widget.draft.removed = false;
      Hx.light();
    } catch (_) {
      if (mounted) toast(context, 'تعذّر فتح الكاميرا أو المعرض', bad: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _opt(BuildContext ctx, IconData icon, String text, VoidCallback onTap, {Color color = C.violetL}) {
    return Pressable(
      onTap: () {
        Navigator.of(ctx).pop();
        onTap();
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(18), border: Border.all(color: C.line)),
        child: Row(
          children: <Widget>[
            Icon(icon, color: color, size: 24),
            const SizedBox(width: 12),
            Text(text, style: tx(15, w: FontWeight.w500, c: color == C.violetL ? C.text : color)),
          ],
        ),
      ),
    );
  }

  void _menu() {
    Hx.tap();
    showSheet<void>(context, (ctx) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _opt(ctx, Icons.photo_camera_rounded, 'التقاط صورة', () => _pick(ImageSource.camera)),
          _opt(ctx, Icons.photo_library_rounded, 'اختيار من المعرض', () => _pick(ImageSource.gallery)),
          if (widget.draft.has)
            _opt(ctx, Icons.delete_outline_rounded, 'حذف الصورة', () {
              setState(() {
                widget.draft.bytes = null;
                widget.draft.removed = widget.draft.path.isNotEmpty;
              });
            }, color: C.bad),
        ],
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.draft;
    final r = widget.size * 0.26;
    Widget inner;
    if (d.bytes != null) {
      inner = ClipRRect(borderRadius: BorderRadius.circular(r), child: Image.memory(d.bytes!, width: widget.size, height: widget.size, fit: BoxFit.cover));
    } else if (d.path.isNotEmpty && !d.removed) {
      inner = PhotoThumb(path: d.path, icon: widget.icon, color: widget.color, size: widget.size, radius: r);
    } else {
      inner = Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(color: widget.color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(r), border: Border.all(color: widget.color.withValues(alpha: 0.5), width: 1.4)),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(Icons.add_a_photo_rounded, color: widget.color, size: widget.size * 0.28),
            const SizedBox(height: 6),
            Text(widget.label, textAlign: TextAlign.center, style: tx(11.5, c: widget.color, w: FontWeight.w500)),
          ],
        ),
      );
    }
    return Center(
      child: Pressable(
        onTap: _busy ? null : _menu,
        child: Stack(
          clipBehavior: Clip.none,
          children: <Widget>[
            inner,
            if (_busy)
              Positioned.fill(
                child: Container(
                  decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(r)),
                  child: const Center(child: SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 2.6, color: Colors.white))),
                ),
              ),
            if (d.has && !_busy)
              PositionedDirectional(
                bottom: -6,
                end: -6,
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(gradient: C.brand, shape: BoxShape.circle, border: Border.all(color: C.bg, width: 2)),
                  child: const Icon(Icons.edit_rounded, color: Colors.white, size: 17),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
