import 'dart:async';

import 'package:flutter/material.dart';

import '../services/api_service.dart';
import 'chat_avatar.dart';
import 'chat_models.dart';
import 'chat_room_page.dart';

/// Daftar chat. Mahasiswa melihat semua dosen (bisa memulai chat dengan siapa
/// saja), dosen melihat mahasiswa bimbingannya ditambah siapa pun yang sudah
/// menghubunginya. Percakapan yang sudah ada tampil paling atas.
class ChatListPage extends StatefulWidget {
  final bool isDosen;

  /// Dipanggil setelah daftar dimuat, supaya lencana tab Chat ikut mutakhir.
  final VoidCallback? onChanged;

  const ChatListPage({super.key, required this.isDosen, this.onChanged});

  @override
  State<ChatListPage> createState() => _ChatListPageState();
}

class _ChatListPageState extends State<ChatListPage> {
  final _searchCtrl = TextEditingController();
  String _query = '';

  List<ChatContact> _direktori = []; // dosen / mahasiswa bimbingan
  List<ChatContact> _kontak = []; // direktori + ringkasan percakapan
  bool _loading = true;
  String? _error;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _loadAll();
    _timer = Timer.periodic(
      const Duration(seconds: 10),
      (_) => _loadPercakapan(),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await ApiService.getKontakChat();
      _direktori = list
          .map((k) => ChatContact(
                id: k['id'] as int,
                nama: k['nama'] as String,
                subtitle: _subtitleDari(k['role'] as String?, k['nim_nip'] as String?),
                fotoPath: k['foto_url'] as String?,
              ))
          .toList();
      await _loadPercakapan(tampilkanError: true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadPercakapan({bool tampilkanError = false}) async {
    try {
      final percakapan = await ApiService.getPercakapan();
      if (!mounted) return;
      setState(() => _kontak = _susun(percakapan));
      widget.onChanged?.call();
    } on ApiException catch (e) {
      if (tampilkanError) rethrow;
      if (mounted && _kontak.isEmpty) setState(() => _error = e.message);
    }
  }

  String _subtitleDari(String? role, String? nimNip) =>
      role == 'dosen' ? 'Dosen' : 'NIM ${nimNip ?? '-'}';

  // Gabungkan direktori dengan ringkasan percakapan dari server
  List<ChatContact> _susun(List<Map<String, dynamic>> percakapan) {
    final byId = <int, ChatContact>{
      for (final d in _direktori)
        d.id: ChatContact(
          id: d.id,
          nama: d.nama,
          subtitle: d.subtitle,
          fotoPath: d.fotoPath,
        ),
    };

    for (final p in percakapan) {
      final id = p['lawan_id'] as int;
      final c = byId.putIfAbsent(
        id,
        () => ChatContact(
          id: id,
          nama: p['nama'] as String,
          subtitle: _subtitleDari(p['role'] as String?, p['nim_nip'] as String?),
          fotoPath: p['foto_url'] as String?,
        ),
      );
      c.pesanTerakhir = p['pesan_terakhir'] as String?;
      c.waktuTerakhir = DateTime.fromMillisecondsSinceEpoch(
        (p['waktu'] as num).toInt() * 1000,
      );
      c.terakhirDariSaya = p['dari_saya'] == true;
      c.belumDibaca = (p['belum_dibaca'] as num?)?.toInt() ?? 0;
    }

    final hasil = byId.values.toList();
    hasil.sort((a, b) {
      final wa = a.waktuTerakhir;
      final wb = b.waktuTerakhir;
      if (wa != null && wb != null) return wb.compareTo(wa);
      if (wa != null) return -1;
      if (wb != null) return 1;
      return a.nama.toLowerCase().compareTo(b.nama.toLowerCase());
    });
    return hasil;
  }

  void _buka(ChatContact kontak) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ChatRoomPage(kontak: kontak)),
    ).then((_) => _loadPercakapan()); // segarkan pratinjau + jumlah belum dibaca
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final q = _query.toLowerCase();
    final hasil = _kontak
        .where((c) =>
            c.nama.toLowerCase().contains(q) ||
            c.subtitle.toLowerCase().contains(q))
        .toList();

    return Scaffold(
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              controller: _searchCtrl,
              onChanged: (v) => setState(() => _query = v.trim()),
              decoration: InputDecoration(
                hintText: widget.isDosen ? 'Cari mahasiswa...' : 'Cari dosen...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _query = '');
                        },
                      ),
                filled: true,
                fillColor: cs.surfaceContainerHighest,
                contentPadding: const EdgeInsets.symmetric(vertical: 0),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(28),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          Expanded(child: _buildList(cs, hasil)),
        ],
      ),
    );
  }

  Widget _buildList(ColorScheme cs, List<ChatContact> hasil) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, style: const TextStyle(color: Colors.red)),
              const SizedBox(height: 8),
              TextButton(onPressed: _loadAll, child: const Text('Coba lagi')),
            ],
          ),
        ),
      );
    }
    if (hasil.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            _query.isNotEmpty
                ? (widget.isDosen
                    ? 'Mahasiswa tidak ditemukan'
                    : 'Dosen tidak ditemukan')
                : (widget.isDosen
                    ? 'Belum ada percakapan. Mahasiswa bimbingan atau mahasiswa '
                        'yang menghubungimu akan muncul di sini.'
                    : 'Belum ada akun dosen yang terdaftar.'),
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey[600]),
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadPercakapan,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: hasil.length,
        separatorBuilder: (_, __) => const Divider(height: 1, indent: 72),
        itemBuilder: (context, i) {
          final c = hasil[i];
          final adaPesan = c.pesanTerakhir != null;
          final belumBaca = c.belumDibaca > 0;
          final preview = adaPesan
              ? '${c.terakhirDariSaya ? 'Kamu: ' : ''}${c.pesanTerakhir}'
              : c.subtitle;

          return ListTile(
            onTap: () => _buka(c),
            leading: ChatAvatar(inisial: c.inisial, fotoPath: c.fotoPath),
            title: Text(
              c.nama,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              preview,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: belumBaca ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
            trailing: adaPesan
                ? Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        formatWaktuDaftar(c.waktuTerakhir!),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 4),
                      if (belumBaca)
                        Badge(label: Text('${c.belumDibaca}'))
                      else
                        const SizedBox(height: 16),
                    ],
                  )
                : const Icon(Icons.chat_bubble_outline),
          );
        },
      ),
    );
  }
}