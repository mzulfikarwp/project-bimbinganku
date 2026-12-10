import 'package:flutter/material.dart';

import 'auth_page.dart';
import 'home_page.dart';
import 'services/api_service.dart';

/// Halaman pertama saat aplikasi dibuka. Mengecek token yang tersimpan:
///  - tidak ada token         -> layar login
///  - token valid             -> langsung ke Beranda (role dari server)
///  - token ditolak (401)     -> ditangani ApiService.onSessionExpired (ke login)
///  - server tidak terjangkau -> pesan error + tombol coba lagi
///    (token TIDAK dihapus, karena belum tentu tidak valid)
class SplashPage extends StatefulWidget {
  const SplashPage({super.key});

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> {
  String? _error;

  @override
  void initState() {
    super.initState();
    // Tunggu frame pertama supaya Navigator sudah siap dipakai
    WidgetsBinding.instance.addPostFrameCallback((_) => _cek());
  }

  void _keLogin({String? pesan}) {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => AuthPage(pesan: pesan)),
    );
  }

  Future<void> _cek() async {
    setState(() => _error = null);

    final token = await ApiService.getToken();
    if (!mounted) return;

    if (token == null) {
      _keLogin();
      return;
    }

    try {
      final user = await ApiService.getMe();
      if (!mounted) return;

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => HomePage(
            role: user['role'] as String,
            userName: user['nama'] as String,
          ),
        ),
      );
    } on ApiException catch (e) {
      if (!mounted) return;

      // 401: ApiService sudah menghapus token dan mengarahkan ke login
      if (e.statusCode == 401) return;

      // Akun sudah dihapus dari database
      if (e.statusCode == 404) {
        await ApiService.logout();
        if (!mounted) return;
        _keLogin(pesan: 'Akun tidak ditemukan. Silakan masuk lagi.');
        return;
      }

      // Server mati / jaringan putus
      setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.menu_book_rounded, size: 64, color: cs.primary),
                const SizedBox(height: 12),
                const Text(
                  'BimbinganKu',
                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 28),
                if (_error == null)
                  const CircularProgressIndicator()
                else ...[
                  Icon(Icons.cloud_off_outlined, size: 36, color: cs.error),
                  const SizedBox(height: 8),
                  Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: cs.error),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _cek,
                    child: const Text('Coba lagi'),
                  ),
                  TextButton(
                    onPressed: _keLogin,
                    child: const Text('Ke halaman login'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}