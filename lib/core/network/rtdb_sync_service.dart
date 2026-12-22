import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

/// Lightweight Firebase Realtime Database (RTDB) REST sync client for
/// `fieldops-pro-1cf37-default-rtdb`. Failures are caught silently so offline
/// usage and widget tests remain unaffected.
class RtdbSyncService {
  RtdbSyncService._();
  static final RtdbSyncService instance = RtdbSyncService._();

  static const String baseUrl =
      'https://fieldops-pro-1cf37-default-rtdb.firebaseio.com';

  static bool get _isTest =>
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  final Dio _dio = Dio(
    BaseOptions(
      baseUrl: baseUrl,
      connectTimeout: const Duration(seconds: 4),
      receiveTimeout: const Duration(seconds: 4),
    ),
  );

  Future<void> put(String path, Map<String, dynamic> data) async {
    if (_isTest) return;
    try {
      await _dio.put<dynamic>('/$path.json', data: data);
    } catch (_) {
      // Ignore network errors in offline/test environments.
    }
  }

  Future<void> patch(String path, Map<String, dynamic> data) async {
    if (_isTest) return;
    try {
      await _dio.patch<dynamic>('/$path.json', data: data);
    } catch (_) {
      // Ignore network errors in offline/test environments.
    }
  }

  Future<Map<String, dynamic>?> getMap(String path) async {
    if (_isTest) return null;
    try {
      final res = await _dio.get<dynamic>('/$path.json');
      if (res.data is Map<String, dynamic>) {
        return res.data as Map<String, dynamic>;
      }
      if (res.data is Map) {
        return Map<String, dynamic>.from(res.data as Map);
      }
    } catch (_) {
      // Ignore network errors in offline/test environments.
    }
    return null;
  }
}
