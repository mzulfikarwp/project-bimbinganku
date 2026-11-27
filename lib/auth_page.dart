import 'package:flutter/material.dart';
import 'home_page.dart';

class AuthPage extends StatefulWidget {
  const AuthPage({super.key});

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

  @override
  void dispose() {
    _nameController.dispose();
    _identityController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _submitForm() {
    if (!_formKey.currentState!.validate()) return;

    final rawName = isLoginMode
        ? _emailController.text.trim().split('@').first
        : _nameController.text.trim();
    final displayName = rawName.isEmpty ? 'Pengguna' : rawName;

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => HomePage(
          role: selectedRole,
          userName: displayName,
        ),
      ),
    );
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
                  onFieldSubmitted: (_) => _submitForm(),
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
                    onPressed: _submitForm,
                    child: Text(isLoginMode ? 'Masuk' : 'Daftar Akun'),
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