import 'package:flutter/material.dart';
import 'home_page.dart';
import 'services/api_service.dart';

class AuthPage extends StatefulWidget {
  /// Pesan singkat yang ditampilkan saat halaman terbuka (mis. "Sesi berakhir").
  final String? pesan;

  const AuthPage({super.key, this.pesan});

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final _formKey = GlobalKey<FormState>();

  bool isLoginMode = true; // true = Login, false = Register
  String selectedRole = 'mahasiswa'; // 'mahasiswa' atau 'dosen'

  final _nameController = TextEditingController();
  final _identityController = TextEditingController(); // NIM atau NIP
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    final pesan = widget.pesan;
    if (pesan != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(pesan)),
        );
      });
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _identityController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submitForm() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _loading = true);

    try {
      final email = _emailController.text.trim();
      final password = _passwordController.text;

      // Mode daftar: buat akun dulu, lalu langsung login
      if (!isLoginMode) {
        await ApiService.register(
          nama: _nameController.text.trim(),
          email: email,
          password: password,
          role: selectedRole,
          nimNip: _identityController.text.trim(),
        );
      }

      final user = await ApiService.login(email: email, password: password);
      if (!mounted) return;

      // Role dan nama diambil dari server, bukan dari pilihan chip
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isMahasiswa = selectedRole == 'mahasiswa';

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 24),
                const Icon(
                  Icons.menu_book_rounded,
                  size: 56,
                  color: Color(0xFF1565C0),
                ),
                const SizedBox(height: 12),
                const Text(
                  'BimbinganKu',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Text(
                  isLoginMode
                      ? 'Masuk untuk mengelola jadwal bimbingan'
                      : 'Daftar akun baru untuk mulai bimbingan',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey[600]),
                ),
                const SizedBox(height: 24),

                // Switch Login / Register
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment<bool>(value: true, label: Text('Masuk')),
                    ButtonSegment<bool>(value: false, label: Text('Daftar')),
                  ],
                  selected: {isLoginMode},
                  onSelectionChanged: (value) {
                    setState(() {
                      isLoginMode = value.first;
                    });
                  },
                ),
                const SizedBox(height: 20),

                // Pilihan Role (Mahasiswa / Dosen)
                const Text(
                  'Masuk / Daftar sebagai:',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: ChoiceChip(
                        label: const Center(child: Text('Mahasiswa')),
                        selected: isMahasiswa,
                        onSelected: (_) {
                          setState(() {
                            selectedRole = 'mahasiswa';
                          });
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ChoiceChip(
                        label: const Center(child: Text('Dosen')),
                        selected: !isMahasiswa,
                        onSelected: (_) {
                          setState(() {
                            selectedRole = 'dosen';
                          });
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // Field tambahan saat mode Daftar
                if (!isLoginMode) ...[
                  TextFormField(
                    controller: _nameController,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Nama Lengkap',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                    validator: (value) {
                      if (!isLoginMode &&
                          (value == null || value.trim().isEmpty)) {
                        return 'Nama lengkap wajib diisi';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _identityController,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      labelText: isMahasiswa ? 'NIM' : 'NIP / NIDN',
                      border: const OutlineInputBorder(),
                      prefixIcon: const Icon(Icons.badge_outlined),
                    ),
                    validator: (value) {
                      if (!isLoginMode &&
                          (value == null || value.trim().isEmpty)) {
                        return isMahasiswa
                            ? 'NIM wajib diisi'
                            : 'NIP / NIDN wajib diisi';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),
                ],

                // Email
                TextFormField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Email',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.email_outlined),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Email wajib diisi';
                    }
                    if (!value.contains('@')) {
                      return 'Format email belum sesuai';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 14),

                // Password
                TextFormField(
                  controller: _passwordController,
                  obscureText: _obscurePassword,
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) {
                    if (!_loading) _submitForm();
                  },
                  decoration: InputDecoration(
                    labelText: 'Password',
                    border: const OutlineInputBorder(),
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_off
                            : Icons.visibility,
                      ),
                      onPressed: () {
                        setState(() {
                          _obscurePassword = !_obscurePassword;
                        });
                      },
                    ),
                  ),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Password wajib diisi';
                    }
                    if (value.length < 6) {
                      return 'Password minimal 6 karakter';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 24),

                // Tombol Submit
                SizedBox(
                  height: 48,
                  child: FilledButton(
                    onPressed: _loading ? null : _submitForm,
                    child: _loading
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2.5),
                          )
                        : Text(isLoginMode ? 'Masuk' : 'Daftar Akun'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}