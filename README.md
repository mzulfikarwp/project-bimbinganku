# BimbinganKu

Aplikasi mobile untuk mengelola **bimbingan akademik** antara mahasiswa dan dosen:
dosen membuka slot jadwal, mahasiswa memesan, dosen menyetujui atau menolak, lalu
keduanya berkoordinasi lewat catatan, lampiran file, notifikasi, dan chat.

- **Frontend:** Flutter (folder `lib/`)
- **Backend:** Node.js + Express 5 + MySQL/MariaDB (folder `backend/`)
- **Autentikasi:** JWT + bcrypt
- **Skrip database:** `database/bimbinganku.sql`

## Fitur

**Mahasiswa**
- Daftar dan login, edit profil, foto profil, ubah password
- Memesan slot bimbingan milik dosen (judul dan deskripsi topik diisi sendiri)
- Memantau status sesi: menunggu, disetujui, ditolak, selesai, dibatalkan
- Membatalkan pengajuan yang masih menunggu
- Catatan bimbingan dan lampiran file pada sesi yang sudah disetujui
- Kalender dan riwayat sesi
- Notifikasi dan chat dengan dosen mana pun (termasuk sebelum memesan slot)

**Dosen**
- Membuat slot bimbingan dengan **kapasitas** (satu slot bisa dipesan beberapa mahasiswa)
- Menyetujui atau menolak tiap mahasiswa secara terpisah. Kursi yang ditolak
  atau dibatalkan otomatis kosong lagi
- Menandai sesi selesai, melihat daftar mahasiswa bimbingan
- Catatan, lampiran, notifikasi, dan chat dengan mahasiswa

**Lainnya**
- Catatan dan lampiran bersifat **pribadi** per mahasiswa (hanya dosen dan
  pemilik booking yang bisa melihat)
- Lampiran: PDF, DOC/DOCX, JPG, PNG, maksimal 10 MB. Isi file diperiksa di server
- Notifikasi dan chat memakai polling (tanpa push notification)

## Menjalankan project

### Prasyarat
- Node.js 18 atau lebih baru
- MySQL 8 atau MariaDB 10.4+ (mis. XAMPP)
- Flutter SDK (channel stable)
- Windows: aktifkan **Developer Mode** (`start ms-settings:developers`),
  karena plugin Flutter membutuhkan symlink

### 1. Database
Import `database/bimbinganku.sql` lewat phpMyAdmin (tab Import), atau:

```bash
mysql -u root -p < database/bimbinganku.sql
```

### 2. Backend
```bash
cd backend
npm install
cp .env.example .env      # Windows: copy .env.example .env
```
Isi `.env` (user dan password MySQL, serta `JWT_SECRET` berupa teks acak yang panjang), lalu:

```bash
npm run dev
```
Server berjalan di `http://localhost:3000`. Log `MySQL terhubung` menandakan
koneksi database berhasil. Folder `backend/uploads` dibuat otomatis.

### 3. Frontend (Flutter)
```bash
flutter pub get
flutter run
```

Alamat backend diatur di `lib/services/api_service.dart` (`baseUrl`):

| Dijalankan di | baseUrl |
|---|---|
| Chrome / Windows | `http://localhost:3000` |
| Emulator Android | `http://10.0.2.2:3000` |
| HP asli | `http://IP-LAPTOP:3000` (satu Wi-Fi dengan laptop) |

## Mencoba alurnya

Belum ada data bawaan, jadi buat akun lewat layar **Daftar**:

1. Daftar satu akun **dosen** dan dua akun **mahasiswa**.
2. Login dosen, lalu **Atur Slot**: isi judul, deskripsi, tanggal, jam, dan kapasitas.
3. Login mahasiswa, lalu **Booking Sesi**: pilih dosen, pilih slot, isi topik bimbingan.
4. Login dosen: setujui atau tolak pengajuan di kartu slot.
5. Pada sesi yang disetujui, kedua pihak bisa menulis catatan dan melampirkan file.
6. Coba chat dan lihat notifikasi di akun satunya.

## Struktur folder

lib/                Kode Flutter (halaman, chat/, services/api_service.dart)
backend/
  index.js          Titik masuk server
  routes/           auth, dosen, sesi, lampiran, notifikasi, chat, foto, ...
  helpers/          akses sesi dan pembuat notifikasi
  middleware/       verifikasi JWT dan peran
  config/db.js      koneksi MySQL
database/           Skrip database