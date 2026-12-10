// Model untuk fitur chat (data asli dari API /chat).

/// Lawan bicara di daftar chat: dosen (untuk mahasiswa) atau mahasiswa
/// (untuk dosen), lengkap dengan ringkasan percakapannya.
class ChatContact {
  final int id;
  final String nama;
  final String subtitle; // mis. "Dosen" atau "NIM 24051214146"
  String? fotoPath; // path relatif foto profil (null = pakai inisial)

  String? pesanTerakhir;
  DateTime? waktuTerakhir;
  bool terakhirDariSaya = false;
  int belumDibaca = 0;

  ChatContact({
    required this.id,
    required this.nama,
    required this.subtitle,
    this.fotoPath,
  });

  // Abaikan sapaan "Bu"/"Pak" saat mengambil inisial
  String get inisial {
    final parts = nama.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    final adaSapaan =
        (parts.first == 'Bu' || parts.first == 'Pak') && parts.length > 1;
    return (adaSapaan ? parts[1] : parts.first).substring(0, 1).toUpperCase();
  }
}

class ChatMessage {
  final int id;
  final String text;
  final bool isMe;
  final DateTime time;

  ChatMessage({
    required this.id,
    required this.text,
    required this.isMe,
    required this.time,
  });

  /// Dari JSON { id, isi, waktu (epoch detik), milikku }
  factory ChatMessage.fromApi(Map<String, dynamic> j) {
    return ChatMessage(
      id: (j['id'] as num).toInt(),
      text: j['isi'] as String,
      isMe: j['milikku'] == true,
      time: DateTime.fromMillisecondsSinceEpoch(
        (j['waktu'] as num).toInt() * 1000,
      ),
    );
  }
}

String formatJam(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// Jam kalau hari ini, selain itu tanggal (dd/MM).
String formatWaktuDaftar(DateTime t) {
  final now = DateTime.now();
  if (t.year == now.year && t.month == now.month && t.day == now.day) {
    return formatJam(t);
  }
  return '${t.day.toString().padLeft(2, '0')}/${t.month.toString().padLeft(2, '0')}';
}