import 'package:flutter/material.dart';
import 'home_page.dart';

class CreateSessionPage extends StatefulWidget {
  final bool isDosen;
  final String currentUserName;
  final List<String> lecturerOptions;

  const CreateSessionPage({
    super.key,
    required this.isDosen,
    required this.currentUserName,
    this.lecturerOptions = const ['Bu Maya', 'Pak Budi', 'Pak Andi'],
  });

  @override
  State<CreateSessionPage> createState() => _CreateSessionPageState();
}

class _CreateSessionPageState extends State<CreateSessionPage> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();

  String? _selectedLecturer;
  DateTime? _selectedDate;
  TimeOfDay? _selectedTime;

  @override
  void initState() {
    super.initState();
    if (!widget.isDosen && widget.lecturerOptions.isNotEmpty) {
      _selectedLecturer = widget.lecturerOptions.first;
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? now.add(const Duration(days: 1)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked != null) {
      setState(() {
        _selectedDate = picked;
      });
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _selectedTime ?? const TimeOfDay(hour: 10, minute: 0),
    );
    if (picked != null) {
      setState(() {
        _selectedTime = picked;
      });
    }
  }

  String _formatDate(DateTime date) {
    const days = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'Mei',
      'Jun',
      'Jul',
      'Agt',
      'Sep',
      'Okt',
      'Nov',
      'Des',
    ];
    final dayName = days[date.weekday - 1];
    final monthName = months[date.month - 1];
    return '$dayName,${date.day} $monthName${date.year}';
  }

  String _formatTime(TimeOfDay time) {
    final hour = time.hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');
    return '$hour:$minute WIB';
  }

  void _saveSession() {
    if (!_formKey.currentState!.validate()) return;

    if (!widget.isDosen &&
        (_selectedLecturer == null || _selectedLecturer!.isEmpty)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pilih dosen pembimbing terlebih dahulu.'),
        ),
      );
      return;
    }

    if (_selectedDate == null || _selectedTime == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pilih tanggal dan waktu bimbingan terlebih dahulu.'),
        ),
      );
      return;
    }

    final scheduleText =
        '${_formatDate(_selectedDate!)} •${_formatTime(_selectedTime!)}';

    final partnerLabel = widget.isDosen
        ? 'Mahasiswa Bimbingan'
        : (_selectedLecturer ?? 'Bu Maya');

    final newSession = BimbinganSession(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      title: _titleController.text.trim(),
      partnerName: partnerLabel,
      scheduleText: scheduleText,
      status: widget.isDosen ? 'disetujui' : 'menunggu',
      description: _descriptionController.text.trim(),
      attachments: const [],
      comments: const [],
    );

    Navigator.pop(context, newSession);
  }

  @override
  Widget build(BuildContext context) {
    final pageTitle = widget.isDosen ? 'Atur Slot Bimbingan' : 'Booking Sesi';

    return Scaffold(
      appBar: AppBar(
        title: Text(pageTitle),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  widget.isDosen
                      ? 'Buat jadwal slot bimbingan baru untuk mahasiswa.'
                      : 'Pilih dosen pembimbing lalu ajukan jadwal serta topik bimbingan.',
                  style: TextStyle(color: Colors.grey[700]),
                ),
                const SizedBox(height: 18),

                // Pilihan Dosen Pembimbing (khusus Mahasiswa)
                if (!widget.isDosen) ...[
                  DropdownButtonFormField<String>(
                    initialValue: _selectedLecturer,
                    decoration: const InputDecoration(
                      labelText: 'Dosen Pembimbing',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.school_outlined),
                    ),
                    items: widget.lecturerOptions
                        .map(
                          (lecturer) => DropdownMenuItem<String>(
                            value: lecturer,
                            child: Text(lecturer),
                          ),
                        )
                        .toList(),
                    onChanged: (value) {
                      setState(() {
                        _selectedLecturer = value;
                      });
                    },
                    validator: (value) {
                      if (!widget.isDosen &&
                          (value == null || value.trim().isEmpty)) {
                        return 'Dosen pembimbing wajib dipilih';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),
                ],

                // Judul
                TextFormField(
                  controller: _titleController,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: widget.isDosen ? 'Judul Slot' : 'Judul Bimbingan',
                    hintText: widget.isDosen
                        ? 'Contoh: Slot Bimbingan Skripsi Pagi'
                        : 'Contoh: Revisi Bab 2 - Skripsi',
                    border: const OutlineInputBorder(),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Judul wajib diisi';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 14),

                // Deskripsi
                TextFormField(
                  controller: _descriptionController,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'Deskripsi',
                    hintText:
                        'Tuliskan agenda, poin revisi, atau catatan singkat...',
                    border: OutlineInputBorder(),
                    alignLabelWithHint: true,
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Deskripsi wajib diisi';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 18),

                // Pilih Tanggal (Kalender)
                const Text(
                  'Tanggal Bimbingan',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _pickDate,
                  icon: const Icon(Icons.calendar_month_outlined),
                  label: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _selectedDate == null
                          ? 'Pilih tanggal dari kalender'
                          : _formatDate(_selectedDate!),
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 14,
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // Pilih Waktu (Jam)
                const Text(
                  'Waktu Bimbingan',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _pickTime,
                  icon: const Icon(Icons.access_time),
                  label: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _selectedTime == null
                          ? 'Atur jam bimbingan'
                          : _formatTime(_selectedTime!),
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 14,
                    ),
                  ),
                ),
                const SizedBox(height: 28),

                // Tombol Simpan
                SizedBox(
                  height: 48,
                  child: FilledButton(
                    onPressed: _saveSession,
                    child: Text(
                      widget.isDosen ? 'Simpan Slot' : 'Kirim Pengajuan',
                    ),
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