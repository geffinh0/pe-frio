import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'config.dart';

class ApiException implements Exception {
  final int? status;
  final String message;
  ApiException(this.message, [this.status]);
  @override
  String toString() => message;
}

typedef Json = Map<String, dynamic>;

class ApiClient {
  ApiClient() {
    _dio = Dio(BaseOptions(
      baseUrl: '${Config.apiBase}/v1',
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 20),
    ));
    _dio.interceptors.add(InterceptorsWrapper(
      onRequest: (o, h) {
        if (_token != null) o.headers['Authorization'] = 'Bearer $_token';
        h.next(o);
      },
      onError: (e, h) {
        final d = e.response?.data;
        final banned = e.response?.statusCode == 403 && d is Map && d['error'] == 'banned';
        if ((e.response?.statusCode == 401 || banned) && _token != null) onUnauthorized?.call();
        h.next(e);
      },
    ));
  }

  late final Dio _dio;
  void Function()? onUnauthorized;
  String? _token;
  static const _storage = FlutterSecureStorage();

  // Na web (só usada para prévia/testes) o token fica em memória: o armazenamento seguro depende de WebCrypto.
  Future<String?> loadToken() async => _token = kIsWeb ? _token : await _storage.read(key: 'token');
  Future<void> setToken(String? t) async {
    _token = t;
    if (kIsWeb) return;
    if (t == null) {
      await _storage.delete(key: 'token');
    } else {
      await _storage.write(key: 'token', value: t);
    }
  }

  bool get hasToken => _token != null;

  Future<dynamic> _run(Future<Response<dynamic>> Function() f) async {
    try {
      return (await f()).data;
    } on DioException catch (e) {
      final d = e.response?.data;
      final msg = d is Map && d['message'] is String
          ? d['message'] as String
          : (e.type == DioExceptionType.connectionError || e.type == DioExceptionType.connectionTimeout
              ? 'Sem conexão com o servidor.'
              : 'Algo deu errado. Tente de novo.');
      throw ApiException(msg, e.response?.statusCode);
    }
  }

  Future<dynamic> get(String p, {Map<String, dynamic>? query}) => _run(() => _dio.get(p, queryParameters: query));
  Future<dynamic> post(String p, [Object? body]) => _run(() => _dio.post(p, data: body));
  Future<dynamic> put(String p, [Object? body]) => _run(() => _dio.put(p, data: body));
  Future<dynamic> patch(String p, [Object? body]) => _run(() => _dio.patch(p, data: body));
  Future<dynamic> delete(String p, [Object? body]) => _run(() => _dio.delete(p, data: body));
  Future<dynamic> postBytes(String p, List<int> bytes, String contentType) =>
      _run(() => _dio.post(p, data: Stream.fromIterable([bytes]), options: Options(
            contentType: contentType, headers: {Headers.contentLengthHeader: bytes.length})));
}

final apiProvider = Provider<ApiClient>((ref) => throw UnimplementedError('sobrescrito no main'));
