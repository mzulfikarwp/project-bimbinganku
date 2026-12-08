import 'package:flutter/material.dart';
import 'home_page.dart';
import 'services/api_service.dart';

/// Dosen   : "Atur Slot Bimbingan"  -> membuat slot (tanggal + jam).
/// Mahasiswa: "Booking Sesi"        -> memilih dosen, memilih salah satu slot
///                                     tersedia, lalu mengisi topik bimbingan.
class CreateSessionPage extends StatefulWidget {
  final bool isDosen;
  final String currentUserName;
  final List<DosenOption> lecturerOptions;

  const CreateSessionPage({
    super.key,
    required this.isDosen,
    required this.currentUserName,
    this.lecturerOptions = const [],
  });

  @override
  State<CreateSessionPage> createState() => _CreateSessionPageState();
}

class _CreateSessionPageState extends State<CreateSessionPage> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();

  // Dosen: tanggal + jam slot + kapasitas mahasiswa
  static const int _maksKapasitas = 20;
  DateTime? _selectedDate;
  TimeOfDay? _selectedTime;
  int _kapasitas = 1;

  // Mahasiswa: dosen dan slot yang dipilih
  int? _selectedLecturerId;
  List<SlotOption> _slots = [];
  int? _selectedSlotId;
  bool _loadingSlots = false;
  String? _slotError;

  bool _saving = false;

  @override
  void initState() {
    super.initState();
    if (!widget.isDosen && widget.lecturerOptions.isNotEmpty) {
      _selectedLecturerId = widget.lecturerOptions.first.id;
      _loadSlots(_selectedLecturerId!);
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  // ---------- Mahasiswa: muat slot milik dosen terpilih ----------

  Future<void> _loadSlots(int dosenId) async {
    setState(() {
      _loadingSlots = true;
      _slotError = null;
      _slots = [];
      _selectedSlotId = null;
    });

    try {
      final slots = await ApiService.getSlotDosen(dosenId);
      if (!mounted || _selectedLecturerId != dosenId) return;
      setState(() => _slots = slots);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _slotError = e.message);
    } finally {
      if (mounted) setState(() => _loadingSlots = false);
    }
  }

  // ---------- Dosen: pemilih tanggal dan jam ----------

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
      'Agu',
      'Sep',
      'Okt',
      'Nov',
      'Des',
    ];
    final dayName = days[date.weekday - 1];
    final monthName = months[date.month - 1];
    return '$dayName, ${date.day} $monthName ${date.year}';
  }

  String _formatTime(TimeOfDay time) {
    final hour = time.hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');
    return '$hour:$minute WIB';
  }

  void _showMessage(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  // ---------- Simpan ----------

  Future<void> _saveSession() async {
    if (!_formKey.currentState!.validate()) return;

    if (widget.isDosen) {
      await _saveSlot();
    } else {
      await _bookSlot();
    }
  }

  // Dosen: membuat slot baru
  Future<void> _saveSlot() async {
    if (_selectedDate == null || _selectedTime == null) {
      _showMessage('Pilih tanggal dan waktu slot terlebih dahulu.');
      return;
    }

    final jadwal = DateTime(
      _selectedDate!.year,
      _selectedDate!.month,
      _selectedDate!.day,
      _selectedTime!.hour,
      _selectedTime!.minute,
    );

    if (!jadwal.isAfter(DateTime.now())) {
      _showMessage('Jadwal harus di waktu yang akan datang.');
      return;
    }

    setState(() => _saving = true);
    try {
      final json = await ApiService.createSlot(
        judul: _titleController.text.trim(),
        deskripsi: _descriptionController.text.trim(),
        jadwal: jadwal,
        kapasitas: _kapasitas,
      );
      if (!mounted) return;
      Navigator.pop(context, BimbinganSession.fromApi(json, isDosen: true));
    } on ApiException catch (e) {
      if (!mounted) return;
      _showMessage(e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // Mahasiswa: memesan slot yang dipilih
  Future<void> _bookSlot() async {
    if (_selectedSlotId == null) {
      _showMessage('Pilih salah satu slot yang tersedia terlebih dahulu.');
      return;
    }

    setState(() => _saving = true);
    try {
      final json = await ApiService.pesanSlot(
        slotId: _selectedSlotId!,
        judul: _titleController.text.trim(),
        deskripsi: _descriptionController.text.trim(),
      );
      if (!mounted) return;
      Navigator.pop(context, BimbinganSession.fromApi(json, isDosen: false));
    } on ApiException catch (e) {
      if (!mounted) return;
      _showMessage(e.message);
      // Slot mungkin baru diambil orang lain: muat ulang daftar slot
      if (_selectedLecturerId != null) _loadSlots(_selectedLecturerId!);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ---------- Tampilan ----------

  Widget _buildSlotPicker() {
    final cs = Theme.of(context).colorScheme;

    if (_loadingSlots) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_slotError != null) {
      return Card(
        color: cs.errorContainer,
        child: ListTile(
          leading: const Icon(Icons.error_outline),
          title: Text(_slotError!),
          trailing: TextButton(
            onPressed: _selectedLecturerId == null
                ? null
                : () => _loadSlots(_selectedLecturerId!),
            child: const Text('Coba lagi'),
          ),
        ),
      );
    }

    if (_slots.isEmpty) {
      return const Card(
        child: ListTile(
          leading: Icon(Icons.event_busy_outlined),
          title: Text('Belum ada slot tersedia'),
          subtitle: Text('Dosen ini belum membuka slot bimbingan.'),
        ),
      );
    }

    return Column(
      children: _slots.map((slot) {
        final selected = slot.id == _selectedSlotId;
        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          color: selected ? cs.primaryContainer : null,
          child: ListTile(
            onTap: () => setState(() => _selectedSlotId = slot.id),
            leading: Icon(
              selected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              color: selected ? cs.primary : null,
            ),
            title: Text(
              formatScheduleText(slot.jadwal),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              '${slot.judul}\nSisa ${slot.sisa} dari ${slot.kapasitas} kursi',
            ),
            isThreeLine: true,
          ),
        );
      }).toList(),
    );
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
                      ? 'Buat jadwal slot bimbingan yang bisa dipesan mahasiswa.'
                      : 'Pilih dosen, pilih salah satu slot yang tersedia, lalu isi topik bimbingan.',
                  style: TextStyle(color: Colors.grey[700]),
                ),
                const SizedBox(height: 18),

                // ===== Mahasiswa: pilih dosen lalu pilih slot =====
                if (!widget.isDosen) ...[
                  DropdownButtonFormField<int>(
                    initialValue: _selectedLecturerId,
                    decoration: const InputDecoration(
                      labelText: 'Dosen Pembimbing',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.school_outlined),
                    ),
                    items: widget.lecturerOptions
                        .map(
                          (lecturer) => DropdownMenuItem<int>(
                            value: lecturer.id,
                            child: Text(lecturer.nama),
                          ),
                        )
                        .toList(),
                    onChanged: (value) {
                      if (value == null) return;
                      setState(() => _selectedLecturerId = value);
                      _loadSlots(value);
                    },
                    validator: (value) {
                      if (value == null) return 'Dosen pembimbing wajib dipilih';
                      return null;
                    },
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Slot Tersedia',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  _buildSlotPicker(),
                  const SizedBox(height: 18),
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

                // ===== Dosen: pilih tanggal dan jam slot =====
                if (widget.isDosen) ...[
                  const SizedBox(height: 18),
                  const Text(
                    'Tanggal Slot',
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
                  const Text(
                    'Waktu Slot',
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
                            ? 'Atur jam slot'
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
                  const SizedBox(height: 14),
                  const Text(
                    'Kapasitas Mahasiswa',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Berapa mahasiswa yang boleh memesan slot ini. '
                    'Kamu tetap menyetujui atau menolak tiap pengajuan.',
                    style: TextStyle(color: Colors.grey[700], fontSize: 12),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      IconButton.outlined(
                        onPressed: _kapasitas > 1
                            ? () => setState(() => _kapasitas--)
                            : null,
                        icon: const Icon(Icons.remove),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Text(
                          '$_kapasitas mahasiswa',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      IconButton.outlined(
                        onPressed: _kapasitas < _maksKapasitas
                            ? () => setState(() => _kapasitas++)
                            : null,
                        icon: const Icon(Icons.add),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 28),

                // Tombol Simpan
                SizedBox(
                  height: 48,
                  child: FilledButton(
                    onPressed: _saving ? null : _saveSession,
                    child: _saving
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2.5),
                          )
                        : Text(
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