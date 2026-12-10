import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

class ApiException implements Exception {
  final String message;
  final int? statusCode; // kode HTTP dari server, null kalau gagal terhubung
  ApiException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

/// Pilihan dosen untuk dropdown di halaman booking.
class DosenOption {
  final int id;
  final String nama;

  const DosenOption({required this.id, required this.nama});
}

/// Slot tersedia milik dosen yang bisa dipesan mahasiswa.
class SlotOption {
  final int id;
  final String judul;
  final String deskripsi;
  final DateTime jadwal;
  final int kapasitas; // jumlah kursi total
  final int sisa; // kursi yang masih kosong

  const SlotOption({
    required this.id,
    required this.judul,
    required this.deskripsi,
    required this.jadwal,
    this.kapasitas = 1,
    this.sisa = 1,
  });
}

class ApiService {
  // Emulator Android : http://10.0.2.2:3000
  // HP asli          : http://IP-LAPTOP:3000 (contoh http://192.168.1.10:3000)
  //                    HP dan laptop harus satu Wi-Fi.
  // Chrome           : http://localhost:3000
  static const String baseUrl = 'http://localhost:3000';

  static const _storage = FlutterSecureStorage();
  static const _tokenKey = 'token';

  /// Dipanggil sekali saat server menjawab 401 untuk request yang memakai token
  /// (token kedaluwarsa atau tidak valid). Diisi di main.dart untuk mengarahkan
  /// pengguna ke layar login.
  static void Function()? onSessionExpired;
  static bool _sesiBerakhirDitangani = false;

  static Future<void> _sesiBerakhir() async {
    await _storage.delete(key: _tokenKey);
    if (_sesiBerakhirDitangani) return; // beberapa request bisa gagal bersamaan
    _sesiBerakhirDitangani = true;
    onSessionExpired?.call();
  }
  static const _timeout = Duration(seconds: 10);
  static const _uploadTimeout = Duration(seconds: 60);

  static Future<String?> getToken() => _storage.read(key: _tokenKey);

  static Future<void> logout() => _storage.delete(key: _tokenKey);

  // ---------- Auth ----------

  /// Login. Menyimpan token dan mengembalikan data user:
  /// { id, nama, email, role, nim_nip }
  static Future<Map<String, dynamic>> login({
    required String email,
    required String password,
  }) async {
    final data = await _request(
      'POST',
      '/auth/login',
      body: {'email': email, 'password': password},
      auth: false,
    );
    await _storage.write(key: _tokenKey, value: data['token'] as String);
    _sesiBerakhirDitangani = false;
    return data['user'] as Map<String, dynamic>;
  }

  static Future<void> register({
    required String nama,
    required String email,
    required String password,
    required String role,
    String? nimNip,
  }) async {
    await _request(
      'POST',
      '/auth/register',
      body: {
        'nama': nama,
        'email': email,
        'password': password,
        'role': role,
        'nim_nip': nimNip,
      },
      auth: false,
    );
  }

  // ---------- Profil ----------

  /// Data akun yang sedang login: { id, nama, email, role, nim_nip }
  static Future<Map<String, dynamic>> getMe() async {
    final data = await _request('GET', '/auth/me');
    return data['user'] as Map<String, dynamic>;
  }

  /// Ubah nama dan NIM/NIP. Email tidak bisa diubah.
  /// Server menerbitkan token baru (nama ikut di dalam token), disimpan di sini.
  static Future<Map<String, dynamic>> updateProfil({
    required String nama,
    required String nimNip,
  }) async {
    final data = await _request(
      'PATCH',
      '/auth/me',
      body: {'nama': nama, 'nim_nip': nimNip},
    );
    final token = data['token'] as String?;
    if (token != null) {
      await _storage.write(key: _tokenKey, value: token);
    }
    return data['user'] as Map<String, dynamic>;
  }

  // ---------- Foto profil ----------

  /// Alamat lengkap foto dari path relatif (mis. '/avatar/7-abc.jpg').
  /// Mengembalikan null kalau belum ada foto.
  static String? fotoUrl(String? path) =>
      (path == null || path.isEmpty) ? null : '$baseUrl$path';

  /// Upload foto profil (multipart, field 'file'). Format JPG/PNG/WebP, maks 2 MB;
  /// diperiksa server. Mengembalikan data user terbaru (berisi foto_url).
  static Future<Map<String, dynamic>> uploadFoto({
    required String namaFile,
    required List<int> bytes,
  }) async {
    try {
      final token = await getToken();
      final req = http.MultipartRequest('PUT', Uri.parse('$baseUrl/foto'));
      if (token != null) req.headers['Authorization'] = 'Bearer $token';
      req.files.add(
        http.MultipartFile.fromBytes('file', bytes, filename: namaFile),
      );

      final streamed = await req.send().timeout(_uploadTimeout);
      final res = await http.Response.fromStream(streamed);
      final decoded = jsonDecode(res.body) as Map<String, dynamic>;

      if (res.statusCode == 401) await _sesiBerakhir();

      if (res.statusCode >= 200 && res.statusCode < 300) {
        return decoded['user'] as Map<String, dynamic>;
      }
      throw ApiException(
        decoded['message']?.toString() ??
            'Gagal mengunggah foto (${res.statusCode})',
        statusCode: res.statusCode,
      );
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw ApiException('Upload terlalu lama. Coba lagi.');
    } catch (_) {
      throw ApiException(
        'Tidak bisa terhubung ke server. Pastikan backend menyala dan alamat API benar.',
      );
    }
  }

  static Future<Map<String, dynamic>> hapusFoto() async {
    final data = await _request('DELETE', '/foto');
    return data['user'] as Map<String, dynamic>;
  }

  // ---------- Dosen ----------

  /// Dosen: daftar mahasiswa bimbingan (pendaftaran disetujui atau selesai).
  /// Tiap item: { id, nama, nim_nip, selesai, topik_terakhir }
  static Future<List<Map<String, dynamic>>> getMahasiswaBimbingan() async {
    final data = await _request('GET', '/bimbingan/mahasiswa');
    return (data['mahasiswa'] as List).cast<Map<String, dynamic>>();
  }

  /// Ubah password akun yang sedang login. Server memeriksa password lama.
  static Future<void> ubahPassword({
    required String passwordLama,
    required String passwordBaru,
  }) async {
    await _request(
      'PATCH',
      '/auth/password',
      body: {'password_lama': passwordLama, 'password_baru': passwordBaru},
    );
  }

  // ---------- Chat ----------

  /// Daftar orang yang bisa diajak chat (dosen untuk mahasiswa, mahasiswa
  /// bimbingan untuk dosen), lengkap dengan foto_url.
  static Future<List<Map<String, dynamic>>> getKontakChat() async {
    final data = await _request('GET', '/chat/kontak');
    return (data['kontak'] as List).cast<Map<String, dynamic>>();
  }

  /// Ringkasan percakapan: satu item per lawan bicara, terbaru di atas.
  static Future<List<Map<String, dynamic>>> getPercakapan() async {
    final data = await _request('GET', '/chat/percakapan');
    return (data['percakapan'] as List).cast<Map<String, dynamic>>();
  }

  /// Total pesan masuk yang belum dibaca (untuk lencana tab Chat).
  static Future<int> getChatBelumDibaca() async {
    final data = await _request('GET', '/chat/belum-dibaca');
    return (data['jumlah'] as num).toInt();
  }

  /// Isi percakapan dengan [lawanId]. Tanpa [setelah]: 100 pesan terakhir.
  /// Dengan [setelah]: hanya pesan yang id-nya lebih besar (untuk polling).
  /// Mengembalikan { lawan, boleh_kirim, pesan }. Membuka percakapan
  /// menandai pesan masuk sebagai dibaca.
  static Future<Map<String, dynamic>> getChat(
    int lawanId, {
    int? setelah,
  }) {
    final query = (setelah != null && setelah > 0) ? '?setelah=$setelah' : '';
    return _request('GET', '/chat/$lawanId$query');
  }

  static Future<Map<String, dynamic>> kirimChat(int lawanId, String isi) async {
    final data = await _request(
      'POST',
      '/chat/$lawanId',
      body: {'isi': isi},
    );
    return data['pesan'] as Map<String, dynamic>;
  }

  // ---------- Notifikasi ----------

  /// Notifikasi terbaru milik user yang login (maks. 50, terbaru di atas).
  static Future<List<Map<String, dynamic>>> getNotifikasi() async {
    final data = await _request('GET', '/notifikasi');
    return (data['notifikasi'] as List).cast<Map<String, dynamic>>();
  }

  static Future<void> tandaiNotifikasiDibaca(String id) async {
    await _request('PATCH', '/notifikasi/$id/baca');
  }

  static Future<void> tandaiSemuaNotifikasiDibaca() async {
    await _request('PATCH', '/notifikasi/baca-semua');
  }

  static Future<List<DosenOption>> getDosenList() async {
    final data = await _request('GET', '/dosen');
    return (data['dosen'] as List)
        .map(
          (e) => DosenOption(
            id: e['id'] as int,
            nama: e['nama'] as String,
          ),
        )
        .toList();
  }

  // ---------- Sesi ----------

  static Future<List<Map<String, dynamic>>> getSesi() async {
    final data = await _request('GET', '/sesi');
    return (data['sesi'] as List).cast<Map<String, dynamic>>();
  }

  /// Slot tersedia milik satu dosen (yang belum dipesan dan belum lewat).
  static Future<List<SlotOption>> getSlotDosen(int dosenId) async {
    final data = await _request('GET', '/dosen/$dosenId/slot');
    return (data['slot'] as List)
        .map(
          (e) => SlotOption(
            id: e['id'] as int,
            judul: e['judul'] as String,
            deskripsi: e['deskripsi'] as String,
            jadwal: DateTime.parse(
              (e['jadwal'] as String).replaceFirst(' ', 'T'),
            ),
            kapasitas: (e['kapasitas'] as num?)?.toInt() ?? 1,
            sisa: (e['sisa'] as num?)?.toInt() ?? 1,
          ),
        )
        .toList();
  }

  /// Dosen: membuat slot (status 'tersedia') untuk [kapasitas] mahasiswa.
  static Future<Map<String, dynamic>> createSlot({
    required String judul,
    required String deskripsi,
    required DateTime jadwal,
    int kapasitas = 1,
  }) async {
    final data = await _request(
      'POST',
      '/sesi',
      body: {
        'judul': judul,
        'deskripsi': deskripsi,
        'jadwal': formatJadwal(jadwal),
        'kapasitas': kapasitas,
      },
    );
    return data['sesi'] as Map<String, dynamic>;
  }

  /// Mahasiswa: memesan slot, topik bimbingan diisi di [judul] dan [deskripsi].
  static Future<Map<String, dynamic>> pesanSlot({
    required int slotId,
    required String judul,
    required String deskripsi,
  }) async {
    final data = await _request(
      'POST',
      '/sesi/$slotId/pesan',
      body: {'judul': judul, 'deskripsi': deskripsi},
    );
    return data['sesi'] as Map<String, dynamic>;
  }

  /// Catatan pribadi sebuah sesi (hanya dosen + mahasiswa pemilik booking).
  static Future<List<Map<String, dynamic>>> getCatatan(String sesiId) async {
    final data = await _request('GET', '/sesi/$sesiId/catatan');
    return (data['catatan'] as List).cast<Map<String, dynamic>>();
  }

  static Future<Map<String, dynamic>> addCatatan(
    String sesiId,
    String isi,
  ) async {
    final data = await _request(
      'POST',
      '/sesi/$sesiId/catatan',
      body: {'isi': isi},
    );
    return data['catatan'] as Map<String, dynamic>;
  }

  // ---------- Lampiran (file pribadi per booking) ----------

  static Future<List<Map<String, dynamic>>> getLampiran(String sesiId) async {
    final data = await _request('GET', '/sesi/$sesiId/lampiran');
    return (data['lampiran'] as List).cast<Map<String, dynamic>>();
  }

  /// Upload satu file (multipart, field 'file'). Tipe dan ukuran dicek server.
  static Future<Map<String, dynamic>> uploadLampiran(
    String sesiId, {
    required String namaFile,
    required List<int> bytes,
  }) async {
    try {
      final token = await getToken();
      final req = http.MultipartRequest(
        'POST',
        Uri.parse('$baseUrl/sesi/$sesiId/lampiran'),
      );
      if (token != null) req.headers['Authorization'] = 'Bearer $token';
      req.files.add(
        http.MultipartFile.fromBytes('file', bytes, filename: namaFile),
      );

      final streamed = await req.send().timeout(_uploadTimeout);
      final res = await http.Response.fromStream(streamed);
      final decoded = jsonDecode(res.body) as Map<String, dynamic>;

      if (res.statusCode == 401) await _sesiBerakhir();

      if (res.statusCode >= 200 && res.statusCode < 300) {
        return decoded['lampiran'] as Map<String, dynamic>;
      }
      throw ApiException(
        decoded['message']?.toString() ??
            'Gagal mengunggah (${res.statusCode})',
        statusCode: res.statusCode,
      );
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw ApiException('Upload terlalu lama. Coba lagi.');
    } catch (_) {
      throw ApiException(
        'Tidak bisa terhubung ke server. Pastikan backend menyala dan alamat API benar.',
      );
    }
  }

  static Future<void> deleteLampiran(String sesiId, String lampiranId) async {
    await _request('DELETE', '/sesi/$sesiId/lampiran/$lampiranId');
  }

  /// Minta tautan unduhan berumur 2 menit, lalu dibuka di browser.
  static Future<String> buatTautanUnduh(
    String sesiId,
    String lampiranId,
  ) async {
    final data = await _request(
      'POST',
      '/sesi/$sesiId/lampiran/$lampiranId/tautan',
    );
    return data['url'] as String;
  }

  /// Dosen: menghapus slot yang masih tersedia.
  static Future<void> deleteSlot(String id) async {
    await _request('DELETE', '/sesi/$id');
  }

  static Future<Map<String, dynamic>> updateSesiStatus(
    String id,
    String status,
  ) async {
    final data = await _request(
      'PATCH',
      '/sesi/$id/status',
      body: {'status': status},
    );
    return data['sesi'] as Map<String, dynamic>;
  }

  /// DateTime lokal -> 'YYYY-MM-DD HH:mm:ss' (format yang dibaca backend).
  static String formatJadwal(DateTime d) {
    String dua(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${dua(d.month)}-${dua(d.day)} '
        '${dua(d.hour)}:${dua(d.minute)}:00';
  }

  // ---------- Inti request ----------

  static Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
    bool auth = true,
  }) async {
    try {
      final uri = Uri.parse('$baseUrl$path');
      final headers = <String, String>{'Content-Type': 'application/json'};

      if (auth) {
        final token = await getToken();
        if (token != null) headers['Authorization'] = 'Bearer $token';
      }

      final encoded = body == null ? null : jsonEncode(body);
      final http.Response res;

      switch (method) {
        case 'GET':
          res = await http.get(uri, headers: headers).timeout(_timeout);
          break;
        case 'POST':
          res = await http
              .post(uri, headers: headers, body: encoded)
              .timeout(_timeout);
          break;
        case 'DELETE':
          res = await http.delete(uri, headers: headers).timeout(_timeout);
          break;
        case 'PATCH':
          res = await http
              .patch(uri, headers: headers, body: encoded)
              .timeout(_timeout);
          break;
        default:
          throw ApiException('Method tidak didukung: $method');
      }

      final decoded = jsonDecode(res.body) as Map<String, dynamic>;

      if (auth && res.statusCode == 401) await _sesiBerakhir();

      if (res.statusCode >= 200 && res.statusCode < 300) {
        return decoded;
      }
      throw ApiException(
        decoded['message']?.toString() ??
            'Terjadi kesalahan (${res.statusCode})',
        statusCode: res.statusCode,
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