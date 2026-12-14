import 'dart:async';
import 'dart:math';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../core/config.dart';
import '../core/i18n.dart';

/// Stockage chiffré du cookie de rafraîchissement (`refresh_token`).
class SecureCookieStorage implements Storage {
  SecureCookieStorage();
  static const _prefix = 'cj_';
  final _s = const FlutterSecureStorage();

  @override
  Future<void> init(bool persistSession, bool ignoreExpires) async {}

  @override
  Future<String?> read(String key) => _s.read(key: '$_prefix$key');

  @override
  Future<void> write(String key, String value) => _s.write(key: '$_prefix$key', value: value);

  @override
  Future<void> delete(String key) => _s.delete(key: '$_prefix$key');

  @override
  Future<void> deleteAll(List<String> keys) async {
    for (final k in keys) {
      await delete(k);
    }
  }
}

/// Client REST de l'API GAAN Secure (`/api/v1`).
///
/// - Jeton d'accès en mémoire uniquement.
/// - Cookie de rafraîchissement HttpOnly conservé dans un cookie jar chiffré.
/// - Rafraîchissement **single-flight** : l'API révoque la session si le même
///   cookie est présenté deux fois.
class Api {
  Api() {
    _build();
  }

  late Dio dio;
  PersistCookieJar? _jar;
  String? accessToken;
  Future<Map<String, dynamic>>? _refreshing;

  /// Appelé quand le rafraîchissement échoue en 401 (session perdue).
  VoidCallback? onSessionLost;

  void _build() {
    dio = Dio(BaseOptions(
      baseUrl: AppConfig.apiBase,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 30),
      contentType: Headers.jsonContentType,
    ));
    if (!kIsWeb) {
      _jar ??= PersistCookieJar(persistSession: true, storage: SecureCookieStorage());
      dio.interceptors.add(CookieManager(_jar!));
    }
    dio.interceptors.add(_AuthInterceptor(this));
    dio.interceptors.add(_RetryInterceptor(this));
  }

  /// À appeler après un changement de serveur.
  Future<void> rebuild() async {
    await clearCookies();
    accessToken = null;
    _build();
  }

  Future<void> clearCookies() async {
    try {
      await _jar?.deleteAll();
    } catch (_) {}
  }

  static bool isPublic(String p) => p == '/auth/login' || p == '/auth/refresh' || p == '/auth/logout';

  /// Rafraîchit la session. Les appels simultanés partagent la même requête.
  Future<Map<String, dynamic>> refresh() =>
      _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);

  Future<Map<String, dynamic>> _doRefresh() async {
    final r = await dio.post('/auth/refresh');
    final data = Map<String, dynamic>.from(r.data as Map);
    accessToken = data['accessToken'] as String?;
    return data;
  }

  Future<Map<String, dynamic>> login(String email, String password) async {
    final r = await dio.post('/auth/login', data: {'email': email, 'password': password});
    final data = Map<String, dynamic>.from(r.data as Map);
    accessToken = data['accessToken'] as String?;
    return data;
  }

  Future<void> logout() async {
    try {
      await dio.post('/auth/logout').timeout(const Duration(seconds: 5));
    } catch (_) {}
    accessToken = null;
    await clearCookies();
  }

  // Raccourcis ---------------------------------------------------------------

  Future<dynamic> get(String path, [Map<String, dynamic>? query]) async =>
      (await dio.get(path, queryParameters: _clean(query))).data;

  Future<dynamic> post(String path, [Object? body]) async => (await dio.post(path, data: body ?? {})).data;

  Future<dynamic> patch(String path, Object body) async => (await dio.patch(path, data: body)).data;

  Future<dynamic> put(String path, Object body) async => (await dio.put(path, data: body)).data;

  Future<dynamic> delete(String path) async => (await dio.delete(path)).data;

  Future<Uint8List> bytes(String path, [Map<String, dynamic>? query]) async {
    final r = await dio.get<List<int>>(path,
        queryParameters: _clean(query), options: Options(responseType: ResponseType.bytes));
    return Uint8List.fromList(r.data ?? const []);
  }

  static Map<String, dynamic>? _clean(Map<String, dynamic>? q) {
    if (q == null) return null;
    final m = <String, dynamic>{};
    q.forEach((k, v) {
      if (v == null) return;
      if (v is String && v.isEmpty) return;
      if (v is List && v.isEmpty) return;
      m[k] = v;
    });
    return m;
  }

  /// Message lisible pour une erreur d'API.
  static String message(Object e, I18n i18n) {
    if (e is DioException) {
      final code = e.response?.statusCode;
      final data = e.response?.data;
      if (code == null) return i18n.t('x.networkError');
      if (code == 429) return i18n.t('x.rateLimited');
      final biz = businessCode(e);
      if (biz != null) {
        final k = 'x.err.$biz';
        final tr = i18n.t(k, {
          'open': (data as Map)['error']['opening_time'] ?? '',
          'close': data['error']['closing_time'] ?? '',
        });
        if (tr != k) return tr;
        final m = data['error']['message'];
        if (m != null) return '$m';
      }
      if (data is Map && data['message'] != null) {
        final m = data['message'];
        if (m is List) return m.join('\n');
        return '$m';
      }
      if (code == 403) return i18n.t('x.forbidden');
      if (code == 409) return i18n.t('x.conflict');
      return '${i18n.t('x.genericError')} ($code)';
    }
    return i18n.t('x.genericError');
  }

  /// Code d'une erreur métier `{error: {code, message, ...}}` (ex. `OUTSIDE_OPENING_HOURS`).
  static String? businessCode(Object e) {
    if (e is! DioException) return null;
    final d = e.response?.data;
    if (d is Map && d['error'] is Map && d['error']['code'] is String) return d['error']['code'] as String;
    return null;
  }

  static int? status(Object e) => e is DioException ? e.response?.statusCode : null;
}

class _AuthInterceptor extends Interceptor {
  _AuthInterceptor(this.api);
  final Api api;

  @override
  void onRequest(RequestOptions o, RequestInterceptorHandler h) {
    final t = api.accessToken;
    if (t != null && !Api.isPublic(o.path)) o.headers['Authorization'] = 'Bearer $t';
    h.next(o);
  }

  @override
  Future<void> onError(DioException e, ErrorInterceptorHandler h) async {
    final o = e.requestOptions;
    if (e.response?.statusCode != 401 || Api.isPublic(o.path) || o.extra['retried'] == true) {
      return h.next(e);
    }
    try {
      await api.refresh();
      o.extra['retried'] = true;
      o.headers['Authorization'] = 'Bearer ${api.accessToken}';
      h.resolve(await api.dio.fetch(o));
    } on DioException catch (err) {
      if (err.requestOptions.path == '/auth/refresh' && err.response?.statusCode == 401) {
        api.onSessionLost?.call();
      }
      h.next(err);
    }
  }
}

/// 429 : réessaie jusqu'à 3 fois avec backoff exponentiel et gigue.
class _RetryInterceptor extends Interceptor {
  _RetryInterceptor(this.api);
  final Api api;
  final _rnd = Random();

  @override
  Future<void> onError(DioException e, ErrorInterceptorHandler h) async {
    final o = e.requestOptions;
    final n = (o.extra['tries429'] as int?) ?? 0;
    if (e.response?.statusCode != 429 || n >= 3) return h.next(e);
    final retryAfter = int.tryParse(e.response?.headers.value('retry-after') ?? '');
    final base = retryAfter != null ? retryAfter * 1000 : 400 * pow(2, n).toInt();
    await Future<void>.delayed(Duration(milliseconds: base + _rnd.nextInt(400)));
    o.extra['tries429'] = n + 1;
    try {
      h.resolve(await api.dio.fetch(o));
    } on DioException catch (err) {
      h.next(err);
    }
  }
}
