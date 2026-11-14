import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../config.dart';

/// A failure the UI can show. [offline] means "no connection": keep the work
/// on the phone and try again later, do not alarm the user.
class ApiFailure implements Exception {
  const ApiFailure(this.message, {this.status, this.offline = false});

  final String message;
  final int? status;
  final bool offline;

  @override
  String toString() => message;
}

/// HTTP access to the EcoGuard API: base URL, sign-in token, token refresh
/// and error translation live here and nowhere else.
class ApiClient {
  ApiClient({Dio? dio, FlutterSecureStorage? vault})
      : _dio = dio ??
            Dio(BaseOptions(
              baseUrl: AppConfig.apiBase,
              connectTimeout: const Duration(seconds: 12),
              receiveTimeout: const Duration(seconds: 30),
              sendTimeout: const Duration(seconds: 60),
            )),
        _vault = vault ?? const FlutterSecureStorage();

  final Dio _dio;
  final FlutterSecureStorage _vault;
  String? _access;
  String? _refresh;

  /// Called when the server says the session is over.
  void Function()? onSessionExpired;

  bool get hasSession => _access != null;
  Map<String, String> get authHeaders => _access == null ? const {} : {'Authorization': 'Bearer $_access'};
  String absolute(String path) => path.startsWith('http') ? path : '${AppConfig.apiUrl}$path';

  Future<void> restore() async {
    try {
      _access = await _vault.read(key: 'access');
      _refresh = await _vault.read(key: 'refresh');
    } catch (_) {
      // A wiped or unreadable keystore just means "signed out".
    }
  }

  Future<void> setTokens(String? access, String? refresh) async {
    _access = access;
    _refresh = refresh;
    try {
      if (access == null) {
        await _vault.delete(key: 'access');
        await _vault.delete(key: 'refresh');
      } else {
        await _vault.write(key: 'access', value: access);
        await _vault.write(key: 'refresh', value: refresh);
      }
    } catch (_) {
      // Session then lasts until the app closes.
    }
  }

  Future<Response<dynamic>> _send(String method, String path, {Object? data, Map<String, dynamic>? query, Map<String, String>? headers, bool allow304 = false, bool retry = true}) async {
    try {
      return await _dio.request<dynamic>(
        path,
        data: data,
        queryParameters: query,
        options: Options(
          method: method,
          headers: {...authHeaders, ...?headers},
          validateStatus: (s) => s != null && (s < 300 || (allow304 && s == 304)),
        ),
      );
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      if (status == 401 && retry && _refresh != null && await _tryRefresh()) {
        // FormData can only be sent once, so multipart callers rebuild it themselves.
        if (data is! FormData) {
          return _send(method, path, data: data, query: query, headers: headers, allow304: allow304, retry: false);
        }
        throw const ApiFailure('retry', status: 401);
      }
      if (status == 401 && _access != null) {
        await setTokens(null, null);
        onSessionExpired?.call();
      }
      throw _translate(e);
    }
  }

  Future<bool> _tryRefresh() async {
    try {
      final r = await _dio.post<dynamic>('/auth/refresh', data: {'refresh_token': _refresh});
      await setTokens(r.data['access_token'] as String, r.data['refresh_token'] as String);
      return true;
    } catch (_) {
      return false;
    }
  }

  ApiFailure _translate(DioException e) {
    const offlineTypes = {
      DioExceptionType.connectionError,
      DioExceptionType.connectionTimeout,
      DioExceptionType.sendTimeout,
      DioExceptionType.receiveTimeout,
    };
    if (e.response == null || offlineTypes.contains(e.type)) {
      return const ApiFailure('offline', offline: true);
    }
    final body = e.response?.data;
    final detail = body is Map && body['detail'] is String ? body['detail'] as String : 'error_generic';
    return ApiFailure(detail, status: e.response?.statusCode);
  }

  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async => (await _send('GET', path, query: query)).data;

  Future<dynamic> post(String path, [Object? body]) async => (await _send('POST', path, data: body)).data;

  /// GET that understands "nothing changed". Returns null on 304.
  Future<({dynamic data, String? etag})?> getIfChanged(String path, {String? etag, Map<String, dynamic>? query}) async {
    final r = await _send('GET', path, query: query, headers: etag == null ? null : {'If-None-Match': etag}, allow304: true);
    if (r.statusCode == 304) return null;
    return (data: r.data, etag: r.headers.value('etag'));
  }

  /// Multipart POST. [build] is called again if the token had to be refreshed.
  Future<dynamic> postForm(String path, Future<FormData> Function() build) async {
    try {
      return (await _send('POST', path, data: await build())).data;
    } on ApiFailure catch (f) {
      if (f.message == 'retry') return (await _send('POST', path, data: await build(), retry: false)).data;
      rethrow;
    }
  }
}
