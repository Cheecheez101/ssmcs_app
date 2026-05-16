import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../models/user_model.dart';
import 'platform_env.dart';

class BackendConfig {
  static const String _defaultBaseUrl =
      'https://alecia-curtainless-precariously.ngrok-free.dev';

  static String get baseUrl {
    final runtimeBaseUrl = readEnvironmentVariable('SSMCS_API_BASE_URL');
    if (runtimeBaseUrl != null && runtimeBaseUrl.isNotEmpty) {
      return runtimeBaseUrl;
    }

    return String.fromEnvironment(
      'SSMCS_API_BASE_URL',
      defaultValue: _defaultBaseUrl,
    );
  }
}

class BackendApiClient {
  BackendApiClient({String? token, String? shopId, String? role})
      : _dio = Dio(
          BaseOptions(
            baseUrl: BackendConfig.baseUrl,
            connectTimeout: const Duration(seconds: 20),
            receiveTimeout: const Duration(seconds: 40),
            headers: {
              'ngrok-skip-browser-warning': 'true',
              if (token != null) 'Authorization': 'Bearer $token',
              if (shopId != null) 'X-Shop-ID': shopId,
              if (role != null) 'X-User-Role': role,
            },
          ),
        ) {
    if (kDebugMode) {
      _dio.interceptors.add(
        LogInterceptor(
          request: true,
          requestHeader: true,
          requestBody: true,
          responseHeader: false,
          responseBody: true,
          error: true,
          logPrint: (obj) => debugPrint(obj.toString()),
        ),
      );
    }
  }

  final Dio _dio;

  Future<Map<String, dynamic>> login({
    required String phone,
    required String? shopId,
    required String password,
    String loginType = 'user',
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/auth/login',
      data: <String, dynamic>{
        'phone': phone,
        'shop_id': shopId,
        'password': password,
        'login_type': loginType,
      },
    );
    return response.data ?? <String, dynamic>{};
  }

  Future<Map<String, dynamic>> signup({
    required String identifier,
    required String password,
    required String shopId,
    required String role,
    required bool isShopAdmin,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/auth/signup',
      data: <String, dynamic>{
        'identifier': identifier,
        'password': password,
        'shop_id': shopId,
        'role': role,
        'is_shop_admin': isShopAdmin,
      },
    );
    return response.data ?? <String, dynamic>{};
  }

  // User Management
  Future<List<BackendUser>> getUsers() async {
    final response = await _dio.get<List<dynamic>>('/auth/users');
    final data = response.data ?? [];
    return data
        .map((e) => BackendUser.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<BackendUser> createUser(Map<String, dynamic> data) async {
    final response =
        await _dio.post<Map<String, dynamic>>('/auth/users', data: data);
    return BackendUser.fromJson(response.data ?? {});
  }

  Future<BackendUser> updateUser(
      String userId, Map<String, dynamic> data) async {
    final response = await _dio
        .patch<Map<String, dynamic>>('/auth/users/$userId', data: data);
    return BackendUser.fromJson(response.data ?? {});
  }

  Future<void> deleteUser(String userId) async {
    await _dio.delete('/auth/users/$userId');
  }

  Future<List<dynamic>> getUserLogs(String userId) async {
    final response = await _dio.get<List<dynamic>>('/auth/users/$userId/logs');
    return response.data ?? [];
  }

  Future<Map<String, dynamic>> getJson(
    String path, {
    Map<String, dynamic>? queryParameters,
    Map<String, dynamic>? headers,
  }) async {
    final response = await _dio.get<Map<String, dynamic>>(
      path,
      queryParameters: queryParameters,
      options: Options(headers: headers),
    );
    return response.data ?? <String, dynamic>{};
  }

  Future<List<dynamic>> getList(
    String path, {
    Map<String, dynamic>? queryParameters,
    Map<String, dynamic>? headers,
  }) async {
    final response = await _dio.get<List<dynamic>>(
      path,
      queryParameters: queryParameters,
      options: Options(headers: headers),
    );
    return response.data ?? <dynamic>[];
  }

  Future<Map<String, dynamic>> postJson(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Map<String, dynamic>? headers,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      path,
      data: data,
      queryParameters: queryParameters,
      options: Options(headers: headers),
    );
    return response.data ?? <String, dynamic>{};
  }

  Future<Map<String, dynamic>> putJson(String path,
      {Object? data, Map<String, dynamic>? headers}) async {
    final response = await _dio.put<Map<String, dynamic>>(path,
        data: data, options: Options(headers: headers));
    return response.data ?? <String, dynamic>{};
  }

  Future<Map<String, dynamic>> patchJson(String path,
      {Object? data, Map<String, dynamic>? headers}) async {
    final response = await _dio.patch<Map<String, dynamic>>(path,
        data: data, options: Options(headers: headers));
    return response.data ?? <String, dynamic>{};
  }

  Future<Map<String, dynamic>> deleteJson(String path,
      {Map<String, dynamic>? headers}) async {
    final response = await _dio.delete<Map<String, dynamic>>(path,
        options: Options(headers: headers));
    return response.data ?? <String, dynamic>{};
  }

  static String decodeJwtClaim(String token, String claim) {
    final parts = token.split('.');
    if (parts.length != 3) {
      throw FormatException('Invalid JWT');
    }
    final normalized = base64Url.normalize(parts[1]);
    final payload = utf8.decode(base64Url.decode(normalized));
    final map = jsonDecode(payload) as Map<String, dynamic>;
    final value = map[claim];
    if (value == null) {
      throw FormatException('Missing JWT claim: $claim');
    }
    return value.toString();
  }
}
