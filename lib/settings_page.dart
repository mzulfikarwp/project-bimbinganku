import 'package:flutter/material.dart';

/// Mode tema aplikasi. Didengarkan oleh MaterialApp di main.dart.
final ValueNotifier<ThemeMode> themeModeNotifier =
    ValueNotifier<ThemeMode>(ThemeMode.light);

class SettingsPage extends StatefulWidget {
  final bool showNearestCard;
  final ValueChanged<bool> onShowNearestCardChanged;

  const SettingsPage({
    super.key,
    required this.showNearestCard,
    required this.onShowNearestCardChanged,
  });

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late bool _showNearestCard;
  bool _pengingatJadwal = true; // dummy, belum terhubung ke notifikasi lokal

  @override
  void initState() {
    super.initState();
    _showNearestCard = widget.showNearestCard;
  }

  bool get _isDark => themeModeNotifier.value == ThemeMode.dark;

  Future<void> _ubahPassword() async {
    final lamaCtrl = TextEditingController();
    final baruCtrl = TextEditingController();
    final konfirmasiCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();

    final berhasil = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Ubah Password'),
          content: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: lamaCtrl,
                    obscureText: true,
                    decoration:
                        const InputDecoration(labelText: 'Password lama'),
                    validator: (v) => (v == null || v.isEmpty)
                        ? 'Password lama wajib diisi'
                        : null,
                  ),
                  TextFormField(
                    controller: baruCtrl,
                    obscureText: true,
                    decoration:
                        const InputDecoration(labelText: 'Password baru'),
                    validator: (v) => (v == null || v.length < 6)
                        ? 'Minimal 6 karakter'
                        : null,
                  ),
                  TextFormField(
                    controller: konfirmasiCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                        labelText: 'Konfirmasi password baru'),
                    validator: (v) => v != baruCtrl.text
                        ? 'Konfirmasi tidak sama'
                        : null,
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () {
                if (formKey.currentState!.validate()) {
                  Navigator.pop(dialogContext, true);
                }
              },
              child: const Text('Simpan'),
            ),
          ],
        );
      },
    );

    lamaCtrl.dispose();
    baruCtrl.dispose();
    konfirmasiCtrl.dispose();

    if (berhasil == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Password berhasil diubah (dummy)')),
      );
    }
  }

  Widget _section(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.bold,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Pengaturan')),
      body: ListView(
        children: [
          _section('Tampilan'),
          SwitchListTile(
            secondary: const Icon(Icons.dark_mode_outlined),
            title: const Text('Mode Gelap'),
            subtitle: const Text('Ganti tema aplikasi menjadi gelap'),
            value: _isDark,
            onChanged: (value) {
              themeModeNotifier.value =
                  value ? ThemeMode.dark : ThemeMode.light;
              setState(() {});
            },
          ),
          SwitchListTile(
            secondary: const Icon(Icons.event_outlined),
            title: const Text('Kartu Jadwal Terdekat'),
            subtitle: const Text('Tampilkan pengingat sesi terdekat di Beranda'),
            value: _showNearestCard,
            onChanged: (value) {
              setState(() => _showNearestCard = value);
              widget.onShowNearestCardChanged(value);
            },
          ),
          _section('Notifikasi'),
          SwitchListTile(
            secondary: const Icon(Icons.notifications_active_outlined),
            title: const Text('Pengingat Jadwal Bimbingan'),
            subtitle: const Text('Pengingat sebelum sesi dimulai'),
            value: _pengingatJadwal,
            onChanged: (value) => setState(() => _pengingatJadwal = value),
          ),
          _section('Akun'),
          ListTile(
            leading: const Icon(Icons.lock_outline),
            title: const Text('Ubah Password'),
            trailing: const Icon(Icons.chevron_right),
            onTap: _ubahPassword,
          ),
          _section('Tentang'),
          const ListTile(
            leading: Icon(Icons.info_outline),
            title: Text('Tentang Aplikasi'),
            subtitle: Text('BimbinganKu Lite • Mode UI & Dummy Data'),
          ),
        ],
      ),
    );
  }
}