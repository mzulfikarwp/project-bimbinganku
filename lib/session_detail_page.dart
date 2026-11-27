import 'package:flutter/material.dart';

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

class SessionDetailPage extends StatefulWidget {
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
  late List<String> _attachments;
  late List<SessionComment> _comments;
  final _commentController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _attachments = List<String>.from(widget.initialAttachments);
    _comments = List<SessionComment>.from(widget.initialComments);
  }

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  void _addComment() {
    final text = _commentController.text.trim();
    if (text.isEmpty) return;

    setState(() {
      _comments.add(
        SessionComment(
          authorName: widget.currentUserName,
          authorRole: widget.isDosen ? 'Dosen' : 'Mahasiswa',
          message: text,
        ),
      );
      _commentController.clear();
    });
  }

  void _addDummyAttachment() {
    setState(() {
      final nextIndex = _attachments.length + 1;
      _attachments.add('Lampiran_Revisi_$nextIndex.pdf');
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Lampiran simulasi ditambahkan (belum upload file asli).'),
      ),
    );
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
                              onPressed: _addDummyAttachment,
                              icon: const Icon(Icons.attach_file, size: 18),
                              label: const Text('Tambah'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        if (_attachments.isEmpty)
                          Text(
                            'Belum ada file terlampir.',
                            style: TextStyle(color: Colors.grey[600], fontSize: 13),
                          )
                        else
                          ..._attachments.map(
                            (fileName) => ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(Icons.description_outlined),
                              title: Text(fileName),
                              trailing: IconButton(
                                icon: const Icon(Icons.close, size: 18),
                                onPressed: () {
                                  setState(() {
                                    _attachments.remove(fileName);
                                  });
                                },
                              ),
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
                const SizedBox(height: 12),

                if (_comments.isEmpty)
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
                      onSubmitted: (_) => _addComment(),
                      decoration: const InputDecoration(
                        hintText: 'Tambahkan catatan bimbingan...',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _addComment,
                    icon: const Icon(Icons.send),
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