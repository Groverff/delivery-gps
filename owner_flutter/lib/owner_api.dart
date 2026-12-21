import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'api.dart';
import 'config.dart';

/// عميل المالك: حساب بريد وكلمة سر + قراءة وكتابة الجداول مباشرة (RLS تسمح للمالك فقط) + رفع الصور.
class OwnerApi {
  OwnerApi({this.session, required this.onSession});
  Session? session;
  final Future<void> Function(Session? s) onSession;
  final http.Client _c = http.Client();
  Future<void>? _refreshing;

  bool get hasSession => session != null;

  Map<String, String> _h(String? token, Map<String, String>? extra) => <String, String>{
        'apikey': kSupabaseKey,
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
        if (extra != null) ...extra,
      };

  Future<dynamic> _req(String method, String path, {Object? body, List<int>? bytes, String? token, Map<String, String>? headers, int seconds = 25}) async {
    final uri = Uri.parse('$kSupabaseUrl$path');
    final req = http.Request(method, uri);
    req.headers.addAll(_h(token, headers));
    if (bytes != null) {
      req.bodyBytes = bytes;
    } else if (body != null) {
      req.body = jsonEncode(body);
    }
    http.Response r;
    try {
      final sr = await _c.send(req).timeout(Duration(seconds: seconds));
      r = await http.Response.fromStream(sr);
    } catch (_) {
      throw OfflineError();
    }
    final text = utf8.decode(r.bodyBytes, allowMalformed: true);
    dynamic data;
    if (text.isNotEmpty) {
      try {
        data = jsonDecode(text);
      } catch (_) {
        data = text;
      }
    }
    if (r.statusCode >= 200 && r.statusCode < 300) return data;
    var msg = 'http_${r.statusCode}';
    if (data is Map) {
      msg = (data['message'] ?? data['msg'] ?? data['error_description'] ?? data['error'] ?? msg).toString();
    }
    throw ApiError(msg, r.statusCode);
  }

  Session _parse(dynamic d) {
    if (d is! Map || d['access_token'] == null) throw ApiError('confirm_email');
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final exp = d['expires_at'] is num ? (d['expires_at'] as num).toInt() : now + ((d['expires_in'] is num) ? (d['expires_in'] as num).toInt() : 3000);
    final user = d['user'];
    return Session(
      access: d['access_token'].toString(),
      refresh: (d['refresh_token'] ?? '').toString(),
      expiresAt: exp,
      userId: user is Map ? (user['id'] ?? '').toString() : '',
    );
  }

  // ───────── الحساب ─────────
  Future<void> signIn(String email, String password) async {
    final d = await _req('POST', '/auth/v1/token?grant_type=password', body: <String, dynamic>{'email': email, 'password': password});
    session = _parse(d);
    await onSession(session);
  }

  /// يعيد false إن كان البريد يحتاج تأكيدًا (لا جلسة)
  Future<bool> signUp(String email, String password) async {
    final d = await _req('POST', '/auth/v1/signup', body: <String, dynamic>{'email': email, 'password': password});
    if (d is Map && d['access_token'] != null) {
      session = _parse(d);
      await onSession(session);
      return true;
    }
    return false;
  }

  Future<void> signOut() async {
    session = null;
    await onSession(null);
  }

  Future<void> _doRefresh() async {
    final s = session;
    if (s == null) throw ApiError('session_lost');
    try {
      final d = await _req('POST', '/auth/v1/token?grant_type=refresh_token', body: <String, dynamic>{'refresh_token': s.refresh});
      session = _parse(d);
      await onSession(session);
    } on ApiError {
      session = null;
      await onSession(null);
      throw ApiError('session_lost');
    }
  }

  Future<void> _ensure() async {
    final s = session;
    if (s == null) throw ApiError('session_lost');
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    if (s.expiresAt - now < 90) {
      _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);
      await _refreshing;
    }
  }

  Future<dynamic> _authed(String method, String path, {Object? body, List<int>? bytes, Map<String, String>? headers, int seconds = 25}) async {
    await _ensure();
    try {
      return await _req(method, path, body: body, bytes: bytes, token: session!.access, headers: headers, seconds: seconds);
    } on ApiError catch (e) {
      if (e.status == 401) {
        _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);
        await _refreshing;
        return await _req(method, path, body: body, bytes: bytes, token: session!.access, headers: headers, seconds: seconds);
      }
      rethrow;
    }
  }

  // ───────── البيانات ─────────
  Future<dynamic> rpc(String fn, [Map<String, dynamic>? params]) => _authed('POST', '/rest/v1/rpc/$fn', body: params ?? <String, dynamic>{});

  Future<List<Map<String, dynamic>>> select(String table, String query) async {
    final d = await _authed('GET', '/rest/v1/$table?$query');
    if (d is! List) return <Map<String, dynamic>>[];
    return d.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<void> upsert(String table, List<Map<String, dynamic>> rows, {String onConflict = 'id'}) async {
    if (rows.isEmpty) return;
    await _authed('POST', '/rest/v1/$table?on_conflict=$onConflict', body: rows, headers: <String, String>{'Prefer': 'resolution=merge-duplicates,return=minimal'});
  }

  Future<void> patch(String table, String filter, Map<String, dynamic> values) async {
    await _authed('PATCH', '/rest/v1/$table?$filter', body: values, headers: <String, String>{'Prefer': 'return=minimal'});
  }

  /// مثل patch لكنه يعيد عدد الصفوف التي تغيّرت فعلًا (0 = لا صف مطابق أو لا صلاحية)
  Future<int> patchCount(String table, String filter, Map<String, dynamic> values) async {
    final d = await _authed('PATCH', '/rest/v1/$table?$filter', body: values, headers: <String, String>{'Prefer': 'return=representation'});
    return d is List ? d.length : 0;
  }

  // ───────── الصور (مخزن photos) ─────────
  Future<void> uploadPhoto(String path, Uint8List bytes) async {
    await _authed('POST', '/storage/v1/object/photos/${Uri.encodeFull(path)}', bytes: bytes, headers: <String, String>{'Content-Type': 'image/jpeg', 'x-upsert': 'true', 'Cache-Control': 'max-age=31536000'}, seconds: 60);
  }

  Future<void> deletePhoto(String path) async {
    try {
      await _authed('DELETE', '/storage/v1/object/photos/${Uri.encodeFull(path)}');
    } catch (_) {
      // حذف الصورة القديمة اختياري؛ لا نوقف الحفظ بسببه
    }
  }
}
