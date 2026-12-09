import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'services/api_service.dart';

class SessionComment {
  final String authorName;
  final String authorRole; // 'Dosen' atau 'Mahasiswa'
  final String message;

  SessionComment({
    required this.authorName,
    required this.authorRole,
    required this.message,
  });
}

class SessionLampiran {
  final String id;
  final String namaAsli;
  final int ukuran;
  final String pengunggahNama;
  final bool milikku; // true = diunggah user ini (boleh dihapus)

  SessionLampiran({
    required this.id,
    required this.namaAsli,
    required this.ukuran,
    required this.pengunggahNama,
    required this.milikku,
  });

  factory SessionLampiran.fromApi(Map<String, dynamic> j) {
    return SessionLampiran(
      id: j['id'].toString(),
      namaAsli: j['nama_asli'] as String,
      ukuran: (j['ukuran'] as num).toInt(),
      pengunggahNama: j['pengunggah_nama'] as String,
      milikku: j['milikku'] == true,
    );
  }
}

class SessionDetailPage extends StatefulWidget {
  final String sesiId;
  final String title;
  final String partnerName;
  final String scheduleText;
  final String status;
  final String description;
  final String currentUserName;
  final bool isDosen;
  final List<String> initialAttachments;
  final List<SessionComment> initialComments;

  const SessionDetailPage({
    super.key,
    required this.sesiId,
    required this.title,
    required this.partnerName,
    required this.scheduleText,
    required this.status,
    required this.description,
    required this.currentUserName,
    required this.isDosen,
    this.initialAttachments = const [],
    this.initialComments = const [],
  });

  @override
  State<SessionDetailPage> createState() => _SessionDetailPageState();
}

class _SessionDetailPageState extends State<SessionDetailPage> {
  List<SessionLampiran> _attachments = [];
  bool _loadingAttachments = true;
  bool _uploading = false;
  String? _attachmentsError;
  static const int _maksUkuranFile = 10 * 1024 * 1024;
  late List<SessionComment> _comments;
  final _commentController = TextEditingController();

  bool _loadingComments = true;
  bool _sending = false;
  String? _commentsError;

  // Catatan baru hanya boleh ditulis setelah sesi disetujui (sama dengan backend)
  bool get _bolehMenulis =>
      widget.status == 'disetujui' || widget.status == 'selesai';

  @override
  void initState() {
    super.initState();
    _comments = List<SessionComment>.from(widget.initialComments);
    _loadComments();
    _loadAttachments();
  }

  SessionComment _fromApi(Map<String, dynamic> j) {
    return SessionComment(
      authorName: j['penulis_nama'] as String,
      authorRole: j['penulis_role'] == 'dosen' ? 'Dosen' : 'Mahasiswa',
      message: j['isi'] as String,
    );
  }

  Future<void> _loadComments() async {
    setState(() {
      _loadingComments = true;
      _commentsError = null;
    });
    try {
      final list = await ApiService.getCatatan(widget.sesiId);
      if (!mounted) return;
      setState(() => _comments = list.map(_fromApi).toList());
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _commentsError = e.message);
    } finally {
      if (mounted) setState(() => _loadingComments = false);
    }
  }

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _addComment() async {
    final text = _commentController.text.trim();
    if (text.isEmpty || _sending || !_bolehMenulis) return;

    setState(() => _sending = true);
    try {
      final json = await ApiService.addCatatan(widget.sesiId, text);
      if (!mounted) return;
      setState(() {
        _comments.add(_fromApi(json));
        _commentController.clear();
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

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _loadAttachments() async {
    setState(() {
      _loadingAttachments = true;
      _attachmentsError = null;
    });
    try {
      final list = await ApiService.getLampiran(widget.sesiId);
      if (!mounted) return;
      setState(() {
        _attachments = list.map(SessionLampiran.fromApi).toList();
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _attachmentsError = e.message);
    } finally {
      if (mounted) setState(() => _loadingAttachments = false);
    }
  }

  Future<void> _pickAndUpload() async {
    // file_picker v12+: pilih satu file langsung lewat FilePicker.pickFile()
    // (null = dibatalkan), isi file dibaca dengan readAsBytes().
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'doc', 'docx', 'jpg', 'jpeg', 'png'],
    );
    if (file == null) return;

    final List<int> bytes;
    try {
      bytes = await file.readAsBytes();
    } catch (_) {
      _snack('File tidak bisa dibaca.');
      return;
    }
    if (bytes.length > _maksUkuranFile) {
      _snack('Ukuran file maksimal 10 MB.');
      return;
    }

    setState(() => _uploading = true);
    try {
      final json = await ApiService.uploadLampiran(
        widget.sesiId,
        namaFile: file.name,
        bytes: bytes,
      );
      if (!mounted) return;
      setState(() => _attachments.add(SessionLampiran.fromApi(json)));
    } on ApiException catch (e) {
      _snack(e.message);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _openAttachment(SessionLampiran f) async {
    try {
      final url = await ApiService.buatTautanUnduh(widget.sesiId, f.id);
      final ok = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
      if (!ok) _snack('Tidak bisa membuka file.');
    } on ApiException catch (e) {
      _snack(e.message);
    }
  }

  Future<void> _deleteAttachment(SessionLampiran f) async {
    try {
      await ApiService.deleteLampiran(widget.sesiId, f.id);
      if (!mounted) return;
      setState(() => _attachments.removeWhere((x) => x.id == f.id));
    } on ApiException catch (e) {
      _snack(e.message);
    }
  }

  String _formatUkuran(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  IconData _ikonFile(String nama) {
    final n = nama.toLowerCase();
    if (n.endsWith('.pdf')) return Icons.picture_as_pdf_outlined;
    if (n.endsWith('.png') || n.endsWith('.jpg') || n.endsWith('.jpeg')) {
      return Icons.image_outlined;
    }
    return Icons.description_outlined;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Detail Sesi'),
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // Judul & Info Bimbingan
                Text(
                  widget.title,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${widget.isDosen ? 'Mahasiswa' : 'Dosen Pembimbing'}: ${widget.partnerName}',
                  style: TextStyle(color: Colors.grey[700]),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Chip(
                      avatar: const Icon(Icons.event, size: 16),
                      label: Text('Jadwal: ${widget.scheduleText}'),
                    ),
                    Chip(
                      label: Text(widget.status.toUpperCase()),
                    ),
                  ],
                ),
                const Divider(height: 28),

                // Deskripsi
                const Text(
                  'Deskripsi Bimbingan',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Text(
                  widget.description.isEmpty
                      ? 'Belum ada deskripsi sesi.'
                      : widget.description,
                  style: const TextStyle(height: 1.45),
                ),
                const SizedBox(height: 20),

                // File / Lampiran (konsep panel tugas di kanan)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'File / Lampiran',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            TextButton.icon(
                              onPressed: (_bolehMenulis && !_uploading)
                                  ? _pickAndUpload
                                  : null,
                              icon: _uploading
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.attach_file, size: 18),
                              label: Text(
                                _uploading ? 'Mengunggah...' : 'Tambah',
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _bolehMenulis
                              ? 'PDF, DOC/DOCX, JPG, PNG • maks. 10 MB • '
                                  'hanya terlihat oleh dosen dan mahasiswa sesi ini'
                              : 'File bisa dilampirkan setelah sesi disetujui.',
                          style: TextStyle(color: Colors.grey[600], fontSize: 12),
                        ),
                        const SizedBox(height: 6),
                        if (_loadingAttachments)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 8),
                            child: Center(child: CircularProgressIndicator()),
                          )
                        else if (_attachmentsError != null)
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _attachmentsError!,
                                  style: const TextStyle(color: Colors.red),
                                ),
                              ),
                              TextButton(
                                onPressed: _loadAttachments,
                                child: const Text('Coba lagi'),
                              ),
                            ],
                          )
                        else if (_attachments.isEmpty)
                          Text(
                            'Belum ada file terlampir.',
                            style: TextStyle(color: Colors.grey[600], fontSize: 13),
                          )
                        else
                          ..._attachments.map(
                            (f) => ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(_ikonFile(f.namaAsli)),
                              title: Text(
                                f.namaAsli,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                '${_formatUkuran(f.ukuran)} • ${f.pengunggahNama}',
                              ),
                              onTap: () => _openAttachment(f),
                              trailing: f.milikku
                                  ? IconButton(
                                      icon: const Icon(Icons.close, size: 18),
                                      tooltip: 'Hapus file',
                                      onPressed: () => _deleteAttachment(f),
                                    )
                                  : null,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const Divider(height: 28),

                // Catatan / Diskusi (mirip Komentar Kelas tanpa tanggal posting)
                Row(
                  children: [
                    const Icon(Icons.forum_outlined, size: 20),
                    const SizedBox(width: 8),
                    Text(
                      'Catatan Bimbingan (${_comments.length})',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Catatan ini pribadi: hanya terlihat oleh dosen dan '
                  'mahasiswa pada sesi ini.',
                  style: TextStyle(color: Colors.grey[600], fontSize: 12),
                ),
                const SizedBox(height: 12),

                if (_loadingComments)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_commentsError != null)
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _commentsError!,
                          style: const TextStyle(color: Colors.red),
                        ),
                      ),
                      TextButton(
                        onPressed: _loadComments,
                        child: const Text('Coba lagi'),
                      ),
                    ],
                  )
                else if (_comments.isEmpty)
                  Text(
                    'Belum ada catatan pada sesi ini.',
                    style: TextStyle(color: Colors.grey[600]),
                  )
                else
                  ..._comments.map(
                    (c) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CircleAvatar(
                            radius: 16,
                            child: Text(
                              c.authorName.isNotEmpty
                                  ? c.authorName[0].toUpperCase()
                                  : '?',
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${c.authorName} • ${c.authorRole}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  c.message,
                                  style: const TextStyle(height: 1.35),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),

          // Input Komentar / Catatan Baru
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                border: Border(
                  top: BorderSide(color: Colors.grey.shade300),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _commentController,
                      textInputAction: TextInputAction.send,
                      enabled: _bolehMenulis,
                      onSubmitted: (_) => _addComment(),
                      decoration: InputDecoration(
                        hintText: _bolehMenulis
                            ? 'Tambahkan catatan bimbingan...'
                            : 'Catatan bisa ditulis setelah sesi disetujui',
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: (_bolehMenulis && !_sending) ? _addComment : null,
                    icon: _sending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.send),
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