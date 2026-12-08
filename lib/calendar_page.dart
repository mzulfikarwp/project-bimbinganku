import 'package:flutter/material.dart';

/// Satu entri jadwal di kalender (dibuat dari BimbinganSession).
class CalendarEvent {
  final DateTime date;
  final String title;
  final String partner;
  final String status;

  const CalendarEvent({
    required this.date,
    required this.title,
    required this.partner,
    required this.status,
  });
}

/// Mengubah teks seperti "Jumat, 27 Nov • 13:30 WIB" atau "15 Nov • 09:00 WIB"
/// menjadi DateTime. Tahun dibaca dari teks bila ada, kalau tidak tahun berjalan.
/// Mengembalikan null kalau formatnya tidak dikenali.
DateTime? parseScheduleText(String text, {int? year}) {
  const bulan = {
    'jan': 1,
    'feb': 2,
    'mar': 3,
    'apr': 4,
    'mei': 5,
    'jun': 6,
    'jul': 7,
    'agu': 8,
    'agt': 8,
    'sep': 9,
    'okt': 10,
    'nov': 11,
    'des': 12,
  };

  final tgl = RegExp(r'(\d{1,2})\s+([A-Za-z]{3,})').firstMatch(text);
  if (tgl == null) return null;

  final hari = int.parse(tgl.group(1)!);
  final namaBulan = tgl.group(2)!.toLowerCase().substring(0, 3);
  final bln = bulan[namaBulan];
  if (bln == null) return null;

  final jam = RegExp(r'(\d{1,2})[:.](\d{2})').firstMatch(text);
  final h = jam != null ? int.parse(jam.group(1)!) : 0;
  final m = jam != null ? int.parse(jam.group(2)!) : 0;

  // Tahun dibaca dari teks bila ada (mis. "11 Des 2026"), kalau tidak pakai tahun berjalan
  final thn = RegExp(r'(20\d{2})').firstMatch(text);
  final tahun = year ?? (thn != null ? int.parse(thn.group(1)!) : DateTime.now().year);

  return DateTime(tahun, bln, hari, h, m);
}

class CalendarPage extends StatefulWidget {
  final List<CalendarEvent> events;

  const CalendarPage({super.key, required this.events});

  @override
  State<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends State<CalendarPage> {
  static const _namaBulan = [
    'Januari',
    'Februari',
    'Maret',
    'April',
    'Mei',
    'Juni',
    'Juli',
    'Agustus',
    'September',
    'Oktober',
    'November',
    'Desember',
  ];
  static const _namaHari = [
    'Senin',
    'Selasa',
    'Rabu',
    'Kamis',
    'Jumat',
    'Sabtu',
    'Minggu',
  ];
  static const _hariSingkat = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];

  late DateTime _focusedMonth; // selalu tanggal 1 pada bulan yang ditampilkan
  late DateTime _selectedDay;

  @override
  void initState() {
    super.initState();
    final start = _initialDay();
    _selectedDay = start;
    _focusedMonth = DateTime(start.year, start.month, 1);
  }

  // Buka di tanggal sesi terdekat (mulai hari ini), supaya langsung ada isinya.
  DateTime _initialDay() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    if (widget.events.isEmpty) return today;

    final sorted = [...widget.events]
      ..sort((a, b) => a.date.compareTo(b.date));
    final upcoming = sorted.where((e) => !e.date.isBefore(today));
    final target = upcoming.isNotEmpty ? upcoming.first : sorted.last;
    return DateTime(target.date.year, target.date.month, target.date.day);
  }

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  List<CalendarEvent> _eventsOn(DateTime day) {
    final list = widget.events.where((e) => _sameDay(e.date, day)).toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    return list;
  }

  void _gantiBulan(int delta) {
    setState(() {
      _focusedMonth =
          DateTime(_focusedMonth.year, _focusedMonth.month + delta, 1);
    });
  }

  void _keHariIni() {
    final now = DateTime.now();
    setState(() {
      _selectedDay = DateTime(now.year, now.month, now.day);
      _focusedMonth = DateTime(now.year, now.month, 1);
    });
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'tersedia':
        return Colors.teal;
      case 'disetujui':
        return Colors.green;
      case 'menunggu':
        return Colors.orange;
      case 'selesai':
        return Colors.blue;
      case 'ditolak':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'tersedia':
        return 'Tersedia';
      case 'disetujui':
        return 'Disetujui';
      case 'menunggu':
        return 'Menunggu';
      case 'selesai':
        return 'Selesai';
      case 'ditolak':
        return 'Ditolak';
      case 'dibatalkan':
        return 'Dibatalkan';
      default:
        return status;
    }
  }

  String _jam(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final eventsOfDay = _eventsOn(_selectedDay);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Kalender Bimbingan',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        _buildMonthHeader(),
        const SizedBox(height: 8),
        Row(
          children: _hariSingkat
              .map(
                (h) => Expanded(
                  child: Center(
                    child: Text(
                      h,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 4),
        _buildGrid(cs),
        const SizedBox(height: 16),
        Text(
          '${_namaHari[_selectedDay.weekday - 1]}, ${_selectedDay.day} '
          '${_namaBulan[_selectedDay.month - 1]} ${_selectedDay.year}',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        if (eventsOfDay.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: Text('Tidak ada sesi di tanggal ini.')),
          )
        else
          ...eventsOfDay.map(_buildEventCard),
      ],
    );
  }

  Widget _buildMonthHeader() {
    return Row(
      children: [
        IconButton(
          tooltip: 'Bulan sebelumnya',
          icon: const Icon(Icons.chevron_left),
          onPressed: () => _gantiBulan(-1),
        ),
        Expanded(
          child: Center(
            child: Text(
              '${_namaBulan[_focusedMonth.month - 1]} ${_focusedMonth.year}',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
          ),
        ),
        IconButton(
          tooltip: 'Bulan berikutnya',
          icon: const Icon(Icons.chevron_right),
          onPressed: () => _gantiBulan(1),
        ),
        TextButton(onPressed: _keHariIni, child: const Text('Hari ini')),
      ],
    );
  }

  Widget _buildGrid(ColorScheme cs) {
    final daysInMonth =
        DateTime(_focusedMonth.year, _focusedMonth.month + 1, 0).day;
    final leadingBlanks = _focusedMonth.weekday - 1; // Senin = 0

    final cells = <Widget>[
      for (var i = 0; i < leadingBlanks; i++) const SizedBox.shrink(),
      for (var d = 1; d <= daysInMonth; d++)
        _buildDayCell(
          DateTime(_focusedMonth.year, _focusedMonth.month, d),
          cs,
        ),
    ];
    while (cells.length % 7 != 0) {
      cells.add(const SizedBox.shrink());
    }

    final rows = <Widget>[];
    for (var i = 0; i < cells.length; i += 7) {
      rows.add(
        Row(
          children: cells
              .sublist(i, i + 7)
              .map((c) => Expanded(child: AspectRatio(aspectRatio: 1, child: c)))
              .toList(),
        ),
      );
    }
    return Column(children: rows);
  }

  Widget _buildDayCell(DateTime day, ColorScheme cs) {
    final selected = _sameDay(day, _selectedDay);
    final isToday = _sameDay(day, DateTime.now());
    final events = _eventsOn(day);

    return Padding(
      padding: const EdgeInsets.all(2),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => setState(() => _selectedDay = day),
        child: Container(
          decoration: BoxDecoration(
            color: selected ? cs.primary : null,
            borderRadius: BorderRadius.circular(12),
            border: isToday && !selected
                ? Border.all(color: cs.primary)
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '${day.day}',
                style: TextStyle(
                  color: selected ? cs.onPrimary : null,
                  fontWeight: isToday ? FontWeight.bold : FontWeight.normal,
                ),
              ),
              const SizedBox(height: 3),
              SizedBox(
                height: 5,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final e in events.take(3))
                      Container(
                        width: 5,
                        height: 5,
                        margin: const EdgeInsets.symmetric(horizontal: 1),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color:
                              selected ? cs.onPrimary : _statusColor(e.status),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEventCard(CalendarEvent e) {
    final color = _statusColor(e.status);

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              _jam(e.date),
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const Text('WIB', style: TextStyle(fontSize: 10)),
          ],
        ),
        title: Text(
          e.title,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(e.partner),
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: color.withOpacity(0.15),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            _statusLabel(e.status),
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ),
      ),
    );
  }
}