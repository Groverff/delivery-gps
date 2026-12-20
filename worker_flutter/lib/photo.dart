import 'dart:io';

import 'package:cross_file/cross_file.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'config.dart';
import 'haptics.dart';
import 'theme.dart';
import 'widgets.dart';

/// صور العمال والمحلات والمنتجات: تُخزَّن في مخزن Supabase باسم photos،
/// وفي قاعدة البيانات نحفظ «مسار» الصورة فقط (مثل products/p123-abc.jpg).
String photoUrl(String path) {
  final p = path.startsWith('/') ? path.substring(1) : path;
  return '$kSupabaseUrl/storage/v1/object/public/photos/${Uri.encodeFull(p)}';
}

/// مربّع صغير: الصورة إن وُجدت، وإلا أيقونة ملوّنة. اضغط عليه لتكبير الصورة (إن viewer=true).
class PhotoThumb extends StatelessWidget {
  const PhotoThumb({
    super.key,
    required this.path,
    required this.icon,
    required this.color,
    this.size = 44,
    this.radius = 14,
    this.viewer = false,
    this.title = '',
    this.shareText = '',
  });
  final String path;
  final IconData icon;
  final Color color;
  final double size;
  final double radius;
  final bool viewer;
  final String title;
  final String shareText;

  Widget _fallback() {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: color.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(radius)),
      child: Icon(icon, color: color, size: size * 0.5),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (path.isEmpty) return _fallback();
    final img = ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: size,
        height: size,
        child: Image.network(
          photoUrl(path),
          fit: BoxFit.cover,
          cacheWidth: (size * 3).round(),
          errorBuilder: (context, error, stack) => _fallback(),
          loadingBuilder: (context, child, progress) => progress == null ? child : _fallback(),
        ),
      ),
    );
    if (!viewer) return img;
    return Pressable(
      onTap: () {
        Hx.light();
        showPhotoViewer(context, path: path, title: title, shareText: shareText);
      },
      child: img,
    );
  }
}

/// تنزيل الصورة وفتح قائمة المشاركة (واتساب وغيره)
Future<bool> sharePhoto(String path, {String text = ''}) async {
  try {
    final r = await http.get(Uri.parse(photoUrl(path))).timeout(const Duration(seconds: 30));
    if (r.statusCode != 200 || r.bodyBytes.isEmpty) return false;
    final dir = await getTemporaryDirectory();
    final name = path.split('/').last.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final f = File('${dir.path}/$name');
    await f.writeAsBytes(r.bodyBytes, flush: true);
    await SharePlus.instance.share(ShareParams(files: <XFile>[XFile(f.path)], text: text.isEmpty ? null : text));
    return true;
  } catch (_) {
    return false;
  }
}

/// عرض الصورة كاملة (تكبير بالأصبعين) مع زر إرسالها للزبون
Future<void> showPhotoViewer(BuildContext context, {required String path, String title = '', String shareText = ''}) {
  return Navigator.of(context).push(
    PageRouteBuilder<void>(
      opaque: false,
      barrierDismissible: true,
      barrierColor: Colors.black87,
      transitionDuration: const Duration(milliseconds: 200),
      reverseTransitionDuration: const Duration(milliseconds: 160),
      pageBuilder: (context, a, b) => _PhotoViewer(path: path, title: title, shareText: shareText),
      transitionsBuilder: (context, a, b, child) => FadeTransition(opacity: a, child: child),
    ),
  );
}

class _PhotoViewer extends StatefulWidget {
  const _PhotoViewer({required this.path, required this.title, required this.shareText});
  final String path;
  final String title;
  final String shareText;

  @override
  State<_PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<_PhotoViewer> {
  bool _busy = false;

  Future<void> _share() async {
    setState(() => _busy = true);
    final ok = await sharePhoto(widget.path, text: widget.shareText.isEmpty ? widget.title : widget.shareText);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) toast(context, 'تعذّر إرسال الصورة. تحقق من الإنترنت', bad: true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
              child: Row(
                children: <Widget>[
                  IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.close_rounded, color: C.text, size: 28),
                  ),
                  Expanded(child: Text(widget.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: tx(17, w: FontWeight.w600))),
                ],
              ),
            ),
            Expanded(
              child: InteractiveViewer(
                minScale: 1,
                maxScale: 5,
                child: Center(
                  child: Image.network(
                    photoUrl(widget.path),
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stack) => Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        const Icon(Icons.broken_image_rounded, color: C.faint, size: 56),
                        const SizedBox(height: 8),
                        Text('تعذّر تحميل الصورة', style: tx(14, c: C.dim)),
                      ],
                    ),
                    loadingBuilder: (context, child, progress) => progress == null ? child : const CircularProgressIndicator(color: C.violetL),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
              child: BigButton(icon: Icons.ios_share_rounded, label: 'إرسال الصورة للزبون', busy: _busy, onTap: _share),
            ),
          ],
        ),
      ),
    );
  }
}
