// Data dummy untuk fitur chat. Nanti diganti dengan data dari API Express.

class Dosen {
  final String id;
  final String nama;
  final String bidang;
  final bool pembimbing;

  const Dosen({
    required this.id,
    required this.nama,
    required this.bidang,
    this.pembimbing = false,
  });

  // Abaikan sapaan "Bu"/"Pak" saat mengambil inisial
  String get inisial {
    final parts = nama.trim().split(' ');
    final adaSapaan = (parts.first == 'Bu' || parts.first == 'Pak') &&
        parts.length > 1;
    return (adaSapaan ? parts[1] : parts.first).substring(0, 1).toUpperCase();
  }
}

class ChatMessage {
  final String text;
  final bool isMe;
  final DateTime time;

  ChatMessage({required this.text, required this.isMe, required this.time});
}

String formatJam(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

class ChatStore {
  static const List<Dosen> dosenList = [
    Dosen(
      id: 'd1',
      nama: 'Bu Maya',
      bidang: 'Rekayasa Perangkat Lunak',
      pembimbing: true,
    ),
    Dosen(
      id: 'd2',
      nama: 'Pak Budi',
      bidang: 'Sistem Informasi',
    ),
    Dosen(
      id: 'd3',
      nama: 'Pak Andi',
      bidang: 'Basis Data',
    ),
    Dosen(
      id: 'd4',
      nama: 'Bu Rina',
      bidang: 'Jaringan Komputer',
    ),
  ];

  static final Map<String, List<ChatMessage>> _messages = {
    'd1': [
      ChatMessage(
        text: 'Perbaiki alur landasan teori dan tambahkan referensi terbaru.',
        isMe: false,
        time: DateTime.now().subtract(const Duration(hours: 5)),
      ),
      ChatMessage(
        text: 'Siap Bu, draf revisi sudah saya lampirkan.',
        isMe: true,
        time: DateTime.now().subtract(const Duration(hours: 4)),
      ),
    ],
  };

  static List<ChatMessage> messagesOf(String dosenId) =>
      _messages.putIfAbsent(dosenId, () => []);

  static ChatMessage? lastOf(String dosenId) {
    final list = messagesOf(dosenId);
    return list.isEmpty ? null : list.last;
  }

  static void send(String dosenId, String text, {required bool isMe}) {
    messagesOf(dosenId).add(
      ChatMessage(text: text, isMe: isMe, time: DateTime.now()),
    );
  }
}