import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/api_service.dart';
import 'chat_avatar.dart';
import 'chat_models.dart';

class ChatRoomPage extends StatefulWidget {
  final ChatContact kontak;

  const ChatRoomPage({super.key, required this.kontak});

  @override
  State<ChatRoomPage> createState() => _ChatRoomPageState();
}

class _ChatRoomPageState extends State<ChatRoomPage> {
  final _ctrl = TextEditingController();
  final List<ChatMessage> _msgs = [];

  bool _loading = true;
  String? _error;
  bool _bolehKirim = true;
  String? _foto; // foto lawan chat (diperbarui dari server)
  bool _sending = false;
  bool _polling = false;
  Timer? _timer;

  int get _lastId => _msgs.isEmpty ? 0 : _msgs.last.id;

  @override
  void initState() {
    super.initState();
    _foto = widget.kontak.fotoPath;
    _load();
    // Polling: cek pesan baru tiap 3 detik selama ruang chat terbuka
    _timer = Timer.periodic(const Duration(seconds: 3), (_) => _poll());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  List<ChatMessage> _parse(dynamic list) => (list as List)
      .cast<Map<String, dynamic>>()
      .map(ChatMessage.fromApi)
      .toList();

  // Tambahkan pesan yang belum ada (berdasarkan id), jaga urutan
  void _tambah(List<ChatMessage> baru) {
    final ada = _msgs.map((m) => m.id).toSet();
    for (final m in baru) {
      if (ada.add(m.id)) _msgs.add(m);
    }
    _msgs.sort((a, b) => a.id.compareTo(b.id));
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await ApiService.getChat(widget.kontak.id);
      if (!mounted) return;
      setState(() {
        _msgs
          ..clear()
          ..addAll(_parse(data['pesan']));
        _bolehKirim = data['boleh_kirim'] != false;
        final lawan = data['lawan'] as Map<String, dynamic>?;
        _foto = (lawan?['foto_url'] as String?) ?? _foto;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _poll() async {
    if (_loading || _polling || _error != null) return;
    _polling = true;
    try {
      final data = await ApiService.getChat(
        widget.kontak.id,
        setelah: _lastId,
      );
      if (!mounted) return;
      final baru = _parse(data['pesan']);
      if (baru.isNotEmpty) setState(() => _tambah(baru));
    } on ApiException {
      // Polling yang gagal tidak mengganggu pengguna; dicoba lagi 3 detik lagi
    } finally {
      _polling = false;
    }
  }

  Future<void> _kirim() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty || _sending || !_bolehKirim) return;

    setState(() => _sending = true);
    try {
      final json = await ApiService.kirimChat(widget.kontak.id, text);
      if (!mounted) return;
      setState(() {
        _tambah([ChatMessage.fromApi(json)]);
        _ctrl.clear();
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Widget _buildBody(ColorScheme cs) {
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
              TextButton(onPressed: _load, child: const Text('Coba lagi')),
            ],
          ),
        ),
      );
    }
    if (_msgs.isEmpty) {
      return const Center(child: Text('Belum ada pesan. Mulai chat!'));
    }
    return ListView.builder(
      reverse: true, // pesan terbaru selalu di bawah
      padding: const EdgeInsets.all(12),
      itemCount: _msgs.length,
      itemBuilder: (context, i) {
        final m = _msgs[_msgs.length - 1 - i];
        return _Bubble(message: m);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            ChatAvatar(
              inisial: widget.kontak.inisial,
              fotoPath: _foto,
              radius: 18,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.kontak.nama,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                  Text(
                    widget.kontak.subtitle,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(child: _buildBody(cs)),
          if (!_loading && _error == null && !_bolehKirim)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Kamu belum bisa mengirim pesan ke mahasiswa ini. '
                'Chat terbuka setelah dia menghubungimu atau memesan sesi bimbingan.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey[600], fontSize: 13),
              ),
            )
          else if (!_loading && _error == null)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _ctrl,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _kirim(),
                        minLines: 1,
                        maxLines: 4,
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(1000),
                        ],
                        decoration: InputDecoration(
                          hintText: 'Tulis pesan...',
                          filled: true,
                          fillColor: cs.surfaceContainerHighest,
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 10),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      icon: _sending
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.send),
                      onPressed: _sending ? null : _kirim,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  final ChatMessage message;

  const _Bubble({required this.message});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isMe = message.isMe;
    final textColor = isMe ? cs.onPrimary : cs.onSurface;

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.75,
        ),
        margin: const EdgeInsets.symmetric(vertical: 3),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isMe ? cs.primary : cs.surfaceContainerHighest,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(isMe ? 16 : 4),
            bottomRight: Radius.circular(isMe ? 4 : 16),
          ),
        ),
        child: Column(
          crossAxisAlignment:
              isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            Text(message.text, style: TextStyle(color: textColor)),
            const SizedBox(height: 2),
            Text(
              formatJam(message.time),
              style: TextStyle(
                fontSize: 10,
                color: textColor.withValues(alpha: 0.7),
              ),
            ),
          ],
        ),
      ),
    );
  }
}