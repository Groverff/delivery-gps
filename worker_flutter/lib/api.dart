import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'config.dart';

/// خطأ أعاده الخادم (مثل: invalid_code, not_a_worker)
class ApiError implements Exception {
  final String message;
  final int status;
  ApiError(this.message, [this.status = 0]);
  @override
  String toString() => message;
}

/// لا يوجد اتصال بالخادم
class OfflineError implements Exception {
  @override
  String toString() => 'offline';
}

class Session {
  String access;
  String refresh;
  int expiresAt; // ثوانٍ
  String userId;
  Session({required this.access, required this.refresh, required this.expiresAt, required this.userId});

  Map<String, dynamic> toJson() => <String, dynamic>{'access': access, 'refresh': refresh, 'exp': expiresAt, 'uid': userId};

  factory Session.fromJson(Map<String, dynamic> j) => Session(
        access: (j['access'] ?? '').toString(),
        refresh: (j['refresh'] ?? '').toString(),
        expiresAt: (j['exp'] is num) ? (j['exp'] as num).toInt() : 0,
        userId: (j['uid'] ?? '').toString(),
      );
}

/// عميل REST خفيف لـ Supabase (دون حزمة supabase_flutter لتفادي تغيّر واجهاتها).
class Api {
  Session? session;
  final Future<void> Function(Session? s) onSession;
  final http.Client _c = http.Client();
  Future<void>? _refreshing;

  Api({this.session, required this.onSession});

  Map<String, String> _headers(String? token) => <String, String>{
        'apikey': kSupabaseKey,
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

  Future<dynamic> _post(String path, Object? body, {String? token}) async {
    final uri = Uri.parse('$kSupabaseUrl$path');
    http.Response r;
    try {
      r = await _c.post(uri, headers: _headers(token), body: jsonEncode(body ?? <String, dynamic>{})).timeout(const Duration(seconds: 25));
    } catch (_) {
      throw OfflineError();
    }
    final text = utf8.decode(r.bodyBytes);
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
    if (d is! Map) throw ApiError('bad_session');
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final exp = d['expires_at'] is num ? (d['expires_at'] as num).toInt() : now + ((d['expires_in'] is num) ? (d['expires_in'] as num).toInt() : 3000);
    final user = d['user'];
    return Session(
      access: (d['access_token'] ?? '').toString(),
      refresh: (d['refresh_token'] ?? '').toString(),
      expiresAt: exp,
      userId: user is Map ? (user['id'] ?? '').toString() : '',
    );
  }

  /// جلسة مجهولة جديدة (يجب تفعيل Anonymous sign-ins في لوحة Supabase)
  Future<void> signInAnonymously() async {
    final d = await _post('/auth/v1/signup', <String, dynamic>{});
    session = _parse(d);
    await onSession(session);
  }

  Future<void> _doRefresh() async {
    final s = session;
    if (s == null) return signInAnonymously();
    try {
      final d = await _post('/auth/v1/token?grant_type=refresh_token', <String, dynamic>{'refresh_token': s.refresh});
      session = _parse(d);
      await onSession(session);
    } on ApiError {
      // انتهت صلاحية الجلسة نهائيًا — ارتباط الجهاز بالعامل ضاع
      session = null;
      await onSession(null);
      throw ApiError('session_lost');
    }
  }

  Future<void> ensureSession() async {
    final s = session;
    if (s == null) {
      await signInAnonymously();
      return;
    }
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    if (s.expiresAt - now < 90) {
      _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);
      await _refreshing;
    }
  }

  /// استدعاء دالة RPC. params = أسماء معاملات الدالة.
  Future<dynamic> rpc(String fn, [Map<String, dynamic>? params]) async {
    await ensureSession();
    try {
      return await _post('/rest/v1/rpc/$fn', params ?? <String, dynamic>{}, token: session!.access);
    } on ApiError catch (e) {
      if (e.status == 401) {
        _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);
        await _refreshing;
        return await _post('/rest/v1/rpc/$fn', params ?? <String, dynamic>{}, token: session!.access);
      }
      rethrow;
    }
  }
}
