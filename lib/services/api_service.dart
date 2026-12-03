import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

class ApiException implements Exception {
  final String message;
  ApiException(this.message);

  @override
  String toString() => message;
}

class ApiService {
  // Emulator Android : http://10.0.2.2:3000
  // HP asli          : http://IP-LAPTOP:3000 (contoh http://192.168.1.10:3000)
  //                    HP dan laptop harus satu Wi-Fi.
  static const String baseUrl = 'http://localhost:3000';

  static const _storage = FlutterSecureStorage();
  static const _tokenKey = 'token';

  static Future<String?> getToken() => _storage.read(key: _tokenKey);

  static Future<void> logout() => _storage.delete(key: _tokenKey);

  /// Login. Menyimpan token dan mengembalikan data user:
  /// { id, nama, email, role, nim_nip }
  static Future<Map<String, dynamic>> login({
    required String email,
    required String password,
  }) async {
    final data = await _post('/auth/login', {
      'email': email,
      'password': password,
    });
    await _storage.write(key: _tokenKey, value: data['token'] as String);
    return data['user'] as Map<String, dynamic>;
  }

  static Future<void> register({
    required String nama,
    required String email,
    required String password,
    required String role,
    String? nimNip,
  }) async {
    await _post('/auth/register', {
      'nama': nama,
      'email': email,
      'password': password,
      'role': role,
      'nim_nip': nimNip,
    });
  }

  static Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body,
  ) async {
    try {
      final res = await http
          .post(
            Uri.parse('$baseUrl$path'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 10));

      final decoded = jsonDecode(res.body) as Map<String, dynamic>;

      if (res.statusCode >= 200 && res.statusCode < 300) {
        return decoded;
      }
      throw ApiException(
        decoded['message']?.toString() ??
            'Terjadi kesalahan (${res.statusCode})',
      );
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw ApiException('Server tidak merespons. Coba lagi.');
    } catch (_) {
      throw ApiException(
        'Tidak bisa terhubung ke server. Pastikan backend menyala dan alamat API benar.',
      );
    }
  }
}