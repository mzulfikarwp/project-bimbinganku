import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'auth_page.dart';
import 'calendar_page.dart';
import 'chat/chat_dummy.dart';
import 'chat/chat_list_page.dart';
import 'chat/chat_room_page.dart';
import 'create_session_page.dart';
import 'notifications_page.dart';
import 'services/api_service.dart';
import 'session_detail_page.dart';
import 'settings_page.dart';

class BimbinganSession {
  final String id;
  final String title;
  final String partnerName;
  final String scheduleText;
  final bool isUpcoming;
  final String description;
  String status; // 'menunggu', 'disetujui', 'selesai', 'ditolak', 'dibatalkan'
  final List<String> attachments;
  final List<SessionComment> comments;
  final int? kapasitas; // hanya untuk slot 'tersedia'
  final int? terisi; // hanya untuk slot 'tersedia'
  final String? slotId; // booking: id slot induknya (null = bukan booking slot)

  BimbinganSession({
    required this.id,
    required this.title,
    required this.partnerName,
    required this.scheduleText,
    required this.status,
    required this.description,
    this.isUpcoming = false,
    this.attachments = const [],
    this.comments = const [],
    this.kapasitas,
    this.terisi,
    this.slotId,
  });

  /// Membuat sesi dari JSON respons backend (GET/POST /sesi).
  factory BimbinganSession.fromApi(
    Map<String, dynamic> json, {
    required bool isDosen,
  }) {
    final jadwal = DateTime.parse(
      (json['jadwal'] as String).replaceFirst(' ', 'T'),
    );
    final kapasitas = (json['kapasitas'] as num?)?.toInt();
    final terisi = (json['terisi'] as num?)?.toInt();

    String partner;
    if (json['status'] == 'tersedia') {
      // Slot: tampilkan jumlah kursi terpakai, misalnya "2/3 mahasiswa"
      if (kapasitas != null && terisi != null) {
        partner = '$terisi/$kapasitas mahasiswa';
        if (terisi >= kapasitas) partner = '$partner (penuh)';
      } else {
        partner = 'Belum dipesan';
      }
    } else {
      partner = (json['partner_nama'] as String?) ??
          (isDosen ? 'Mahasiswa Bimbingan' : 'Dosen');
    }

    return BimbinganSession(
      id: json['id'].toString(),
      title: json['judul'] as String,
      partnerName: partner,
      scheduleText: formatScheduleText(jadwal),
      status: json['status'] as String,
      description: json['deskripsi'] as String,
      kapasitas: kapasitas,
      terisi: terisi,
      slotId: json['slot_id']?.toString(),
    );
  }
}

/// Contoh hasil: "Jum, 11 Des 2026 • 10:00 WIB"
/// (format ini juga dibaca oleh parseScheduleText di calendar_page.dart)
String formatScheduleText(DateTime d) {
  const hari = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];
  const bulan = [
    'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
    'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
  ];
  final jam = d.hour.toString().padLeft(2, '0');
  final menit = d.minute.toString().padLeft(2, '0');
  return '${hari[d.weekday - 1]}, ${d.day} ${bulan[d.month - 1]} ${d.year} '
      '• $jam:$menit WIB';
}

class MenteeStudent {
  final int id;
  final String name;
  final String nim;
  final String focusTopic;
  final int completedSessions;

  MenteeStudent({
    required this.id,
    required this.name,
    required this.nim,
    required this.focusTopic,
    required this.completedSessions,
  });

  /// Dari JSON GET /bimbingan/mahasiswa
  factory MenteeStudent.fromApi(Map<String, dynamic> json) {
    return MenteeStudent(
      id: json['id'] as int,
      name: json['nama'] as String,
      nim: (json['nim_nip'] as String?) ?? '-',
      focusTopic: (json['topik_terakhir'] as String?) ?? 'Belum ada topik',
      completedSessions: (json['selesai'] as num?)?.toInt() ?? 0,
    );
  }
}

class HomePage extends StatefulWidget {
  final String role; // 'mahasiswa' atau 'dosen'
  final String userName;

  const HomePage({
    super.key,
    required this.role,
    required this.userName,
  });

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _selectedIndex = 0;
  String _selectedFilter = 'proses'; // 'proses' atau 'selesai'

  late String _currentName;
  String _identityNumber = ''; // NIM / NIP apa adanya dari database
  String _email = '';
  String? _fotoPath; // path relatif foto profil, mis. /avatar/7-abc.jpg
  bool _uploadingFoto = false;
  bool _showNearestCard = true;

  List<BimbinganSession> _sessions = [];
  bool _loadingSessions = true;
  String? _sessionsError;
  List<MenteeStudent> _mentees = [];
  bool _loadingMentees = false;
  String? _menteesError;
  late List<AppNotificationItem> _notifications;

  bool get _isDosen => widget.role.toLowerCase() == 'dosen';

  // Teks untuk ditampilkan, mis. "NIM: 24051214146"
  String get _identityInfo => _identityNumber.isEmpty
      ? ''
      : '${_isDosen ? 'NIP' : 'NIM'}: $_identityNumber';

  @override
  void initState() {
    super.initState();
    _currentName = widget.userName;
    _notifications = _dummyNotifications();
    _loadProfile();
    _loadSessions();
    if (_isDosen) _loadMentees();
  }

  // Profil asli dari database (nama, email, NIM/NIP).
  // Kalau gagal, tampilan tetap memakai nama dari login.
  Future<void> _loadProfile() async {
    try {
      final user = await ApiService.getMe();
      if (!mounted) return;
      setState(() {
        _currentName = user['nama'] as String;
        _email = user['email'] as String;
        _identityNumber = (user['nim_nip'] as String?) ?? '';
        _fotoPath = user['foto_url'] as String?;
      });
    } on ApiException {
      // diabaikan: nama dari layar login sudah cukup untuk sementara
    }
  }

  Future<void> _loadMentees() async {
    setState(() {
      _loadingMentees = true;
      _menteesError = null;
    });

    try {
      final list = await ApiService.getMahasiswaBimbingan();
      if (!mounted) return;
      setState(() {
        _mentees = list.map(MenteeStudent.fromApi).toList();
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _menteesError = e.message);
    } finally {
      if (mounted) setState(() => _loadingMentees = false);
    }
  }

  List<AppNotificationItem> _dummyNotifications() {
    if (_isDosen) {
      return [
        AppNotificationItem(
          id: 'n1',
          title: 'Pengajuan sesi baru dari Citra Dewi',
          subtitle: 'Konsultasi Bab 3 • Menunggu persetujuan',
          type: NotificationType.schedule,
          targetSessionId: '2',
          isRead: false,
        ),
        AppNotificationItem(
          id: 'n2',
          title: 'Raka Pratama membuka sesi Revisi Bab 2 - Skripsi',
          subtitle: 'Jadwal terdekat: Jumat, 27 Nov • 13:30 WIB',
          type: NotificationType.comment,
          targetSessionId: '1',
          isRead: true,
        ),
      ];
    }

    return [
      AppNotificationItem(
        id: 'n1',
        title: 'Bu Maya menyetujui sesi Revisi Bab 2 - Skripsi',
        subtitle: 'Jadwal: Jumat, 27 Nov • 13:30 WIB',
        type: NotificationType.approved,
        targetSessionId: '1',
        isRead: false,
      ),
      AppNotificationItem(
        id: 'n2',
        title: 'Catatan baru pada Konsultasi Metodologi',
        subtitle: 'Bu Maya: Siapkan rancangan alur pengujian sistem.',
        type: NotificationType.comment,
        targetSessionId: '2',
        isRead: false,
      ),
      AppNotificationItem(
        id: 'n3',
        title: 'Sesi Bimbingan Awal Topik ditandai selesai',
        subtitle: 'Cek catatan akhir di halaman detail sesi',
        type: NotificationType.schedule,
        targetSessionId: '3',
        isRead: true,
      ),
    ];
  }

  List<BimbinganSession> get _filteredSessions {
    if (_selectedFilter == 'selesai') {
      return _sessions.where((s) => s.status == 'selesai').toList();
    }
    return _sessions
        .where((s) =>
            s.status == 'tersedia' ||
            s.status == 'menunggu' ||
            s.status == 'disetujui')
        .toList();
  }

  List<BimbinganSession> get _historySessions {
    return _sessions
        .where((s) =>
            s.status == 'selesai' ||
            s.status == 'ditolak' ||
            s.status == 'dibatalkan')
        .toList();
  }

  BimbinganSession? get _nearestSession {
    for (final s in _sessions) {
      if (s.isUpcoming && s.status != 'selesai') {
        return s;
      }
    }
    for (final s in _sessions) {
      if (s.status == 'disetujui' || s.status == 'menunggu') {
        return s;
      }
    }
    return null;
  }

  void _openSessionDetail(BimbinganSession session) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SessionDetailPage(
          sesiId: session.id,
          title: session.title,
          partnerName: session.partnerName,
          scheduleText: session.scheduleText,
          status: session.status,
          description: session.description,
          currentUserName: _currentName,
          isDosen: _isDosen,
          initialAttachments: session.attachments,
          initialComments: session.comments,
        ),
      ),
    ).then((_) {
      setState(() {});
    });
  }

  void _openSessionById(String sessionId) {
    BimbinganSession? found;
    for (final s in _sessions) {
      if (s.id == sessionId) {
        found = s;
        break;
      }
    }
    if (found != null) {
      _openSessionDetail(found);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sesi tidak ditemukan pada daftar aktif.')),
      );
    }
  }

  void _openNotificationsPage() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => NotificationsPage(
          notifications: _notifications,
          onOpenSessionById: _openSessionById,
          onMarkAllRead: () => setState(() {}),
        ),
      ),
    ).then((_) {
      setState(() {});
    });
  }

  Future<void> _loadSessions() async {
    setState(() {
      _loadingSessions = true;
      _sessionsError = null;
    });

    try {
      final list = await ApiService.getSesi();
      if (!mounted) return;
      setState(() {
        _sessions = list
            .map((j) => BimbinganSession.fromApi(j, isDosen: _isDosen))
            .toList();
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _sessionsError = e.message);
    } finally {
      if (mounted) setState(() => _loadingSessions = false);
    }
  }

  Future<void> _updateSessionStatus(String id, String newStatus) async {
    try {
      await ApiService.updateSesiStatus(id, newStatus);
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
      return;
    }
    if (!mounted) return;

    BimbinganSession? target;
    setState(() {
      final index = _sessions.indexWhere((s) => s.id == id);
      if (index != -1) {
        _sessions[index].status = newStatus;
        target = _sessions[index];
      }
      if (target != null) {
        NotificationType notifType = NotificationType.schedule;
        if (newStatus == 'disetujui') notifType = NotificationType.approved;
        if (newStatus == 'ditolak') notifType = NotificationType.rejected;

        _notifications.insert(
          0,
          AppNotificationItem(
            id: DateTime.now().millisecondsSinceEpoch.toString(),
            title: 'Status "${target!.title}" diubah menjadi $newStatus',
            subtitle: '${target!.partnerName} • ${target!.scheduleText}',
            type: notifType,
            targetSessionId: target!.id,
            isRead: false,
          ),
        );
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Status sesi diubah menjadi "$newStatus"')),
    );

    // Persetujuan dan penyelesaian mengubah daftar mahasiswa bimbingan
    if (_isDosen && (newStatus == 'disetujui' || newStatus == 'selesai')) {
      _loadMentees();
    }

    // Saat pengajuan ditolak atau dibatalkan, backend membuka lagi slotnya
    // sebagai baris baru, jadi daftar dimuat ulang agar slot itu muncul.
    if (newStatus == 'ditolak' || newStatus == 'dibatalkan') {
      await _loadSessions();
    }
  }

  Future<void> _deleteSlot(BimbinganSession session) async {
    final yakin = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus slot?'),
        content: Text('Slot "${session.title}" (${session.scheduleText}) akan dihapus.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (yakin != true) return;

    try {
      await ApiService.deleteSlot(session.id);
      if (!mounted) return;
      setState(() => _sessions.removeWhere((s) => s.id == session.id));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Slot dihapus')),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
      // Mungkin slot baru saja dipesan mahasiswa: sinkronkan ulang
      _loadSessions();
    }
  }

  Future<void> _openCreateSessionPage() async {
    // Mahasiswa memilih dosen dari daftar akun dosen di database
    var dosenOptions = <DosenOption>[];
    if (!_isDosen) {
      try {
        dosenOptions = await ApiService.getDosenList();
      } on ApiException catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
        return;
      }
      if (!mounted) return;
      if (dosenOptions.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Belum ada akun dosen yang terdaftar.')),
        );
        return;
      }
    }

    final createdSession = await Navigator.push<BimbinganSession>(
      context,
      MaterialPageRoute(
        builder: (_) => CreateSessionPage(
          isDosen: _isDosen,
          currentUserName: _currentName,
          lecturerOptions: dosenOptions,
        ),
      ),
    );

    if (createdSession == null || !mounted) return;

    setState(() {
      _sessions.insert(0, createdSession);
      _selectedFilter = 'proses';
      _notifications.insert(
        0,
        AppNotificationItem(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          title: _isDosen
              ? 'Slot baru dibuat: ${createdSession.title}'
              : 'Pengajuan dikirim ke ${createdSession.partnerName}',
          subtitle: '${createdSession.title} • ${createdSession.scheduleText}',
          type: NotificationType.schedule,
          targetSessionId: createdSession.id,
          isRead: false,
        ),
      );
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _isDosen
              ? 'Slot bimbingan baru ditambahkan'
              : 'Pengajuan sesi ke ${createdSession.partnerName} dikirim (Menunggu)',
        ),
      ),
    );
  }

  // ---------- Foto profil ----------

  void _showSnack(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _showFotoMenu() async {
    final aksi = await showModalBottomSheet<String>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Pilih foto dari galeri'),
              onTap: () => Navigator.pop(sheetContext, 'pilih'),
            ),
            if (_fotoPath != null)
              ListTile(
                leading: const Icon(Icons.delete_outline, color: Colors.red),
                title: const Text(
                  'Hapus foto',
                  style: TextStyle(color: Colors.red),
                ),
                onTap: () => Navigator.pop(sheetContext, 'hapus'),
              ),
          ],
        ),
      ),
    );

    if (aksi == 'pilih') await _pilihFoto();
    if (aksi == 'hapus') await _hapusFoto();
  }

  Future<void> _pilihFoto() async {
    // Foto diperkecil dulu di perangkat supaya upload cepat dan jauh di bawah 2 MB
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1024,
      maxHeight: 1024,
      imageQuality: 85,
    );
    if (picked == null || !mounted) return;

    setState(() => _uploadingFoto = true);
    try {
      final bytes = await picked.readAsBytes();
      final user = await ApiService.uploadFoto(
        namaFile: picked.name,
        bytes: bytes,
      );
      if (!mounted) return;
      setState(() => _fotoPath = user['foto_url'] as String?);
      _showSnack('Foto profil diperbarui');
    } on ApiException catch (e) {
      if (!mounted) return;
      _showSnack(e.message);
    } finally {
      if (mounted) setState(() => _uploadingFoto = false);
    }
  }

  Future<void> _hapusFoto() async {
    setState(() => _uploadingFoto = true);
    try {
      await ApiService.hapusFoto();
      if (!mounted) return;
      setState(() => _fotoPath = null);
      _showSnack('Foto profil dihapus');
    } on ApiException catch (e) {
      if (!mounted) return;
      _showSnack(e.message);
    } finally {
      if (mounted) setState(() => _uploadingFoto = false);
    }
  }

  Future<void> _showEditProfileDialog() async {
    final updated = await showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _EditProfileDialog(
        initialName: _currentName,
        initialIdentity: _identityNumber,
        isDosen: _isDosen,
      ),
    );

    if (updated == null || !mounted) return;

    setState(() {
      _currentName = updated['nama'] as String;
      _identityNumber = (updated['nim_nip'] as String?) ?? '';
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Profil diperbarui')),
    );
  }

  // Sesi diubah jadi entri kalender (teks jadwal di-parse ke tanggal).
  List<CalendarEvent> get _calendarEvents {
    final result = <CalendarEvent>[];
    for (final s in _sessions) {
      final date = parseScheduleText(s.scheduleText);
      if (date == null) continue; // format tidak dikenali, dilewati
      result.add(
        CalendarEvent(
          date: date,
          title: s.title,
          partner: s.partnerName,
          status: s.status,
        ),
      );
    }
    return result;
  }

  List<Widget> get _pages {
    if (_isDosen) {
      return [
        _buildBerandaBody(),
        _buildMhsBimbinganTab(),
        CalendarPage(events: _calendarEvents),
        _buildRiwayatTab(),
        _buildProfilTab(),
      ];
    }

    return [
      _buildBerandaBody(),
      CalendarPage(events: _calendarEvents),
      _buildRiwayatTab(),
      const ChatListPage(),
      _buildProfilTab(),
    ];
  }

  List<BottomNavigationBarItem> get _navItems {
    return [
      const BottomNavigationBarItem(
        icon: Icon(Icons.home_outlined),
        activeIcon: Icon(Icons.home),
        label: 'Beranda',
      ),
      if (_isDosen)
        const BottomNavigationBarItem(
          icon: Icon(Icons.people_outline),
          activeIcon: Icon(Icons.people),
          label: 'Mhs Bimbingan',
        ),
      const BottomNavigationBarItem(
        icon: Icon(Icons.calendar_month_outlined),
        activeIcon: Icon(Icons.calendar_month),
        label: 'Kalender',
      ),
      const BottomNavigationBarItem(
        icon: Icon(Icons.history_outlined),
        activeIcon: Icon(Icons.history),
        label: 'Riwayat',
      ),
      if (!_isDosen)
        const BottomNavigationBarItem(
          icon: Icon(Icons.chat_bubble_outline),
          activeIcon: Icon(Icons.chat_bubble),
          label: 'Chat',
        ),
      const BottomNavigationBarItem(
        icon: Icon(Icons.person_outline),
        activeIcon: Icon(Icons.person),
        label: 'Profil',
      ),
    ];
  }

  Widget _buildBerandaBody() {
    final selesaiCount = _sessions.where((s) => s.status == 'selesai').length;
    final menungguCount = _sessions.where((s) => s.status == 'menunggu').length;
    final upcoming = _nearestSession;
    final items = _filteredSessions;

    return RefreshIndicator(
      onRefresh: _loadSessions,
      child: ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
      children: [
        if (_loadingSessions) const LinearProgressIndicator(),
        if (_sessionsError != null)
          Card(
            color: Theme.of(context).colorScheme.errorContainer,
            child: ListTile(
              leading: const Icon(Icons.error_outline),
              title: Text(_sessionsError!),
              trailing: TextButton(
                onPressed: _loadSessions,
                child: const Text('Coba lagi'),
              ),
            ),
          ),
        Text(
          'Halo, $_currentName (${_isDosen ? 'Dosen' : 'Mahasiswa'})',
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 4),
        Text(
          _isDosen
              ? '${_mentees.length} Mahasiswa Bimbingan aktif'
              : 'Pilih slot bimbingan dari dosen pilihanmu',
          style: TextStyle(color: Colors.grey[700]),
        ),
        const SizedBox(height: 16),

        if (_showNearestCard && upcoming != null) ...[
          Card(
            color: const Color(0xFF1565C0),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'JADWAL TERDEKAT',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _isDosen
                        ? '${upcoming.title} - ${upcoming.partnerName}'
                        : upcoming.title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _isDosen
                        ? upcoming.scheduleText
                        : '${upcoming.partnerName} • ${upcoming.scheduleText}',
                    style: const TextStyle(color: Colors.white),
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerRight,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white70),
                      ),
                      onPressed: () => _openSessionDetail(upcoming),
                      child: const Text('Lihat Detail'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
        ],

        Row(
          children: [
            _buildSummaryPill(
              label: '$selesaiCount Selesai',
              bgColor: Colors.green.shade100,
              textColor: Colors.green.shade900,
            ),
            const SizedBox(width: 10),
            _buildSummaryPill(
              label: '$menungguCount Menunggu',
              bgColor: Colors.orange.shade100,
              textColor: Colors.orange.shade900,
            ),
          ],
        ),
        const SizedBox(height: 18),

        const Text(
          'Sesi & Jadwal Bimbingan',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            ChoiceChip(
              label: const Text('Proses'),
              selected: _selectedFilter == 'proses',
              onSelected: (_) {
                setState(() => _selectedFilter = 'proses');
              },
            ),
            const SizedBox(width: 10),
            ChoiceChip(
              label: const Text('Selesai'),
              selected: _selectedFilter == 'selesai',
              onSelected: (_) {
                setState(() => _selectedFilter = 'selesai');
              },
            ),
          ],
        ),
        const SizedBox(height: 12),

        if (items.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 28),
            child: Center(
              child: Text('Belum ada sesi pada filter ini.'),
            ),
          )
        else
          ...(_isDosen && _selectedFilter == 'proses'
              ? _buildGroupedItems(items)
              : items.map(_buildSessionCard).toList()),
      ],
      ),
    );
  }

  void _openChatWithMentee(MenteeStudent m) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatRoomPage(
          dosen: Dosen(
            id: 'mhs_${m.id}',
            nama: m.name,
            bidang: 'NIM ${m.nim}',
          ),
          autoReply: 'Baik Bu, terima kasih. Akan saya kerjakan.',
        ),
      ),
    );
  }

  Widget _buildMhsBimbinganTab() {
    return RefreshIndicator(
      onRefresh: _loadMentees,
      child: ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Mahasiswa Bimbingan',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 4),
        Text(
          '${_mentees.length} mahasiswa dengan pendaftaran disetujui',
          style: TextStyle(color: Colors.grey[700]),
        ),
        const SizedBox(height: 14),
        if (_loadingMentees) const LinearProgressIndicator(),
        if (_menteesError != null)
          Card(
            color: Theme.of(context).colorScheme.errorContainer,
            child: ListTile(
              leading: const Icon(Icons.error_outline),
              title: Text(_menteesError!),
              trailing: TextButton(
                onPressed: _loadMentees,
                child: const Text('Coba lagi'),
              ),
            ),
          ),
        if (!_loadingMentees && _menteesError == null && _mentees.isEmpty)
          const Card(
            child: ListTile(
              leading: Icon(Icons.group_outlined),
              title: Text('Belum ada mahasiswa bimbingan'),
              subtitle: Text(
                'Mahasiswa muncul di sini setelah pendaftarannya kamu setujui.',
              ),
            ),
          ),
        ..._mentees.map(
          (m) => Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 8,
              ),
              leading: CircleAvatar(
                child: Text(m.name[0].toUpperCase()),
              ),
              title: Text(
                m.name,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 2),
                  Text('NIM: ${m.nim}'),
                  Text(
                    m.focusTopic,
                    style: TextStyle(color: Colors.grey[700], fontSize: 12),
                  ),
                ],
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Chip(
                    label: Text('${m.completedSessions}x Selesai'),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  IconButton(
                    tooltip: 'Chat dengan ${m.name}',
                    icon: const Icon(Icons.chat_bubble_outline),
                    onPressed: () => _openChatWithMentee(m),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
      ),
    );
  }

  Widget _buildRiwayatTab() {
    final historyItems = _historySessions;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Riwayat Bimbingan',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 4),
        Text(
          'Sesi yang telah selesai, ditolak, atau dibatalkan',
          style: TextStyle(color: Colors.grey[700]),
        ),
        const SizedBox(height: 14),
        if (historyItems.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 36),
            child: Center(
              child: Text('Belum ada riwayat bimbingan.'),
            ),
          )
        else
          ...historyItems.map(_buildSessionCard),
      ],
    );
  }

  Widget _buildSummaryPill({
    required String label,
    required Color bgColor,
    required Color textColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(color: textColor, fontWeight: FontWeight.w600),
      ),
    );
  }

  /// Dosen: booking milik sebuah slot ditampilkan DI DALAM kartu slotnya,
  /// bukan sebagai kartu terpisah. Booking tanpa slot induk (data lama, atau
  /// slotnya sudah dihapus) tetap tampil sebagai kartu biasa.
  List<Widget> _buildGroupedItems(List<BimbinganSession> items) {
    final slotIds =
        items.where((s) => s.status == 'tersedia').map((s) => s.id).toSet();
    final widgets = <Widget>[];

    for (final s in items) {
      if (s.status == 'tersedia') {
        widgets.add(_buildSlotGroupCard(s));
      } else if (s.slotId != null && slotIds.contains(s.slotId)) {
        continue; // sudah tampil di dalam kartu slot
      } else {
        widgets.add(_buildSessionCard(s));
      }
    }
    return widgets;
  }

  Widget _buildSlotGroupCard(BimbinganSession slot) {
    // Dihitung dari data lokal, jadi angkanya langsung berubah setelah
    // dosen menyetujui / menolak tanpa perlu memuat ulang.
    final bookings = _sessions
        .where((b) =>
            b.slotId == slot.id &&
            (b.status == 'menunggu' || b.status == 'disetujui'))
        .toList();
    final terisi = _sessions
        .where((b) =>
            b.slotId == slot.id &&
            (b.status == 'menunggu' ||
                b.status == 'disetujui' ||
                b.status == 'selesai'))
        .length;
    final kapasitas = slot.kapasitas ?? 1;
    final menunggu = bookings.where((b) => b.status == 'menunggu').length;
    final labelKursi = terisi >= kapasitas
        ? 'Terisi $terisi/$kapasitas (penuh)'
        : 'Terisi $terisi/$kapasitas';

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        key: PageStorageKey('slot-${slot.id}'),
        initiallyExpanded: menunggu > 0,
        shape: const Border(),
        collapsedShape: const Border(),
        tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
        title: Text(
          slot.title,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                slot.scheduleText,
                style: TextStyle(color: Colors.grey[700], fontSize: 13),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _buildSummaryPill(
                    label: labelKursi,
                    bgColor: Colors.teal.shade50,
                    textColor: Colors.teal.shade800,
                  ),
                  if (menunggu > 0)
                    _buildSummaryPill(
                      label: '$menunggu menunggu',
                      bgColor: Colors.orange.shade50,
                      textColor: Colors.orange.shade800,
                    ),
                ],
              ),
            ],
          ),
        ),
        children: [
          if (bookings.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('Belum ada mahasiswa yang memesan.'),
              ),
            )
          else
            ...bookings.map(_buildSlotBookingRow),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => _deleteSlot(slot),
              child: const Text(
                'Hapus Slot',
                style: TextStyle(color: Colors.red),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Satu mahasiswa di dalam kartu slot, lengkap dengan tombol Tolak / Setujui.
  Widget _buildSlotBookingRow(BimbinganSession b) {
    final menunggu = b.status == 'menunggu';
    final badgeBg = menunggu ? Colors.orange.shade50 : Colors.blue.shade50;
    final badgeText = menunggu ? Colors.orange.shade800 : Colors.blue.shade800;

    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => _openSessionDetail(b),
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Theme.of(context)
              .colorScheme
              .surfaceContainerHighest
              .withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Theme.of(context).dividerColor),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    b.partnerName,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    menunggu ? 'Menunggu' : 'Disetujui',
                    style: TextStyle(
                      color: badgeText,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(b.title, style: const TextStyle(fontSize: 14)),
            if (b.description.trim().isNotEmpty)
              Text(
                b.description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: Colors.grey[700], fontSize: 12),
              ),
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerRight,
              child: _buildCardActionButtons(b),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSessionCard(BimbinganSession session) {
    Color badgeBg = Colors.blue.shade50;
    Color badgeText = Colors.blue.shade800;
    String statusLabel = 'Disetujui';

    if (session.status == 'tersedia') {
      badgeBg = Colors.teal.shade50;
      badgeText = Colors.teal.shade800;
      statusLabel = 'Tersedia';
    } else if (session.status == 'menunggu') {
      badgeBg = Colors.orange.shade50;
      badgeText = Colors.orange.shade800;
      statusLabel = 'Menunggu';
    } else if (session.status == 'selesai') {
      badgeBg = Colors.green.shade50;
      badgeText = Colors.green.shade800;
      statusLabel = 'Selesai';
    } else if (session.status == 'ditolak' || session.status == 'dibatalkan') {
      badgeBg = Colors.red.shade50;
      badgeText = Colors.red.shade800;
      statusLabel = session.status == 'ditolak' ? 'Ditolak' : 'Dibatalkan';
    }

    final latestComment =
        session.comments.isNotEmpty ? session.comments.last.message : '';

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _openSessionDetail(session),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                session.title,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              Text(
                '${session.partnerName} • ${session.scheduleText}',
                style: TextStyle(color: Colors.grey[700], fontSize: 13),
              ),
              if (latestComment.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  'Catatan: $latestComment',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Colors.grey[600], fontSize: 12),
                ),
              ],
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: badgeBg,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      statusLabel,
                      style: TextStyle(
                        color: badgeText,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  _buildCardActionButtons(session),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCardActionButtons(BimbinganSession session) {
    if (session.status == 'tersedia') {
      return TextButton(
        onPressed: () => _deleteSlot(session),
        child: const Text('Hapus Slot', style: TextStyle(color: Colors.red)),
      );
    }

    if (session.status == 'selesai' ||
        session.status == 'ditolak' ||
        session.status == 'dibatalkan') {
      return const SizedBox.shrink();
    }

    if (!_isDosen) {
      if (session.status == 'menunggu') {
        return TextButton(
          onPressed: () => _updateSessionStatus(session.id, 'dibatalkan'),
          child: const Text('Batalkan', style: TextStyle(color: Colors.red)),
        );
      }
      return const SizedBox.shrink();
    }

    if (session.status == 'menunggu') {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextButton(
            onPressed: () => _updateSessionStatus(session.id, 'ditolak'),
            child: const Text('Tolak', style: TextStyle(color: Colors.red)),
          ),
          const SizedBox(width: 4),
          FilledButton.tonal(
            onPressed: () => _updateSessionStatus(session.id, 'disetujui'),
            child: const Text('Setujui'),
          ),
        ],
      );
    }

    if (session.status == 'disetujui') {
      return FilledButton.tonal(
        onPressed: () => _updateSessionStatus(session.id, 'selesai'),
        child: const Text('Tandai Selesai'),
      );
    }

    return const SizedBox.shrink();
  }

  Widget _buildProfilTab() {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const SizedBox(height: 8),
        Center(
          child: Stack(
            children: [
              CircleAvatar(
                radius: 44,
                // foregroundImage tampil di atas child; kalau gagal dimuat,
                // ikon orang di bawahnya tetap terlihat
                foregroundImage: (_fotoPath == null || _uploadingFoto)
                    ? null
                    : NetworkImage(ApiService.fotoUrl(_fotoPath)!),
                child: _uploadingFoto
                    ? const CircularProgressIndicator()
                    : const Icon(Icons.person, size: 40),
              ),
              Positioned(
                right: 0,
                bottom: 0,
                child: Material(
                  color: Theme.of(context).colorScheme.primary,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: _uploadingFoto ? null : _showFotoMenu,
                    child: Padding(
                      padding: const EdgeInsets.all(7),
                      child: Icon(
                        Icons.camera_alt,
                        size: 18,
                        color: Theme.of(context).colorScheme.onPrimary,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          _currentName,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 4),
        Text(
          '${_isDosen ? 'Dosen' : 'Mahasiswa'}${_identityInfo.isNotEmpty ? ' • $_identityInfo' : ''}',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.grey[700]),
        ),
        if (_email.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            _email,
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey[600], fontSize: 13),
          ),
        ],
        const SizedBox(height: 16),
        Center(
          child: OutlinedButton.icon(
            onPressed: _showEditProfileDialog,
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Edit Profil'),
          ),
        ),
        const SizedBox(height: 24),
        Card(
          child: ListTile(
            leading: const Icon(Icons.settings_outlined),
            title: const Text('Pengaturan'),
            subtitle: const Text('Tampilan, notifikasi, dan akun'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => SettingsPage(
                    showNearestCard: _showNearestCard,
                    onShowNearestCardChanged: (value) {
                      setState(() => _showNearestCard = value);
                    },
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 24),
        OutlinedButton.icon(
          onPressed: () async {
            await ApiService.logout();
            if (!mounted) return;
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (_) => const AuthPage()),
            );
          },
          icon: const Icon(Icons.logout),
          label: const Text('Keluar / Ganti Akun'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final showBerandaFab = _selectedIndex == 0;
    final unreadNotifCount = _notifications.where((n) => !n.isRead).length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('BimbinganKu'),
        actions: [
          IconButton(
            tooltip: 'Notifikasi',
            icon: Badge(
              isLabelVisible: unreadNotifCount > 0,
              label: Text('$unreadNotifCount'),
              child: const Icon(Icons.notifications_none),
            ),
            onPressed: _openNotificationsPage,
          ),
          IconButton(
            tooltip: 'Profil',
            icon: const Icon(Icons.account_circle_outlined),
            onPressed: () {
              setState(() {
                _selectedIndex = _navItems.length - 1; // Profil selalu tab terakhir
              });
            },
          ),
        ],
      ),
      body: _pages[_selectedIndex],
      floatingActionButton: showBerandaFab
          ? FloatingActionButton.extended(
              onPressed: _openCreateSessionPage,
              icon: const Icon(Icons.add),
              label: Text(_isDosen ? 'Atur Slot' : 'Booking Sesi'),
            )
          : null,
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedIndex,
        type: BottomNavigationBarType.fixed,
        items: _navItems,
        onTap: (index) {
          setState(() {
            _selectedIndex = index;
          });
        },
      ),
    );
  }
}

/// Dialog Edit Profil. Mengurus controller sendiri dan memanggil API.
/// Menutup dirinya dengan data user terbaru (Map), atau null kalau dibatalkan.
class _EditProfileDialog extends StatefulWidget {
  final String initialName;
  final String initialIdentity;
  final bool isDosen;

  const _EditProfileDialog({
    required this.initialName,
    required this.initialIdentity,
    required this.isDosen,
  });

  @override
  State<_EditProfileDialog> createState() => _EditProfileDialogState();
}

class _EditProfileDialogState extends State<_EditProfileDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController =
      TextEditingController(text: widget.initialName);
  late final TextEditingController _identityController =
      TextEditingController(text: widget.initialIdentity);

  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _nameController.dispose();
    _identityController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final user = await ApiService.updateProfil(
        nama: _nameController.text.trim(),
        nimNip: _identityController.text.trim(),
      );
      if (!mounted) return;
      Navigator.pop(context, user);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit Profil'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _nameController,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Nama Lengkap',
                border: OutlineInputBorder(),
              ),
              validator: (value) {
                final text = value?.trim() ?? '';
                if (text.length < 2) return 'Nama minimal 2 karakter';
                if (text.length > 100) return 'Nama maksimal 100 karakter';
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _identityController,
              decoration: InputDecoration(
                labelText: widget.isDosen ? 'NIP / NIDN' : 'NIM',
                border: const OutlineInputBorder(),
              ),
              validator: (value) {
                if ((value?.trim() ?? '').length > 30) {
                  return 'Maksimal 30 karakter';
                }
                return null;
              },
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Simpan'),
        ),
      ],
    );
  }
}