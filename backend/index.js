require('dotenv').config(); // harus paling atas, sebelum require yang memakai process.env

const path = require('path');
const fs = require('fs');
const express = require('express');
const cors = require('cors');
const pool = require('./config/db');
const authRoutes = require('./routes/auth');
const dosenRoutes = require('./routes/dosen');
const sesiRoutes = require('./routes/sesi');
const unduhRoutes = require('./routes/unduh');
const bimbinganRoutes = require('./routes/bimbingan');
const fotoRoutes = require('./routes/foto');
const notifikasiRoutes = require('./routes/notifikasi');
const chatRoutes = require('./routes/chat');

const app = express();

app.use(cors());
app.use(express.json());

app.get('/', (req, res) => res.json({ pesan: 'API BimbinganKu jalan' }));
app.use('/auth', authRoutes);
app.use('/dosen', dosenRoutes);
app.use('/sesi', sesiRoutes);
app.use('/unduh', unduhRoutes); // tautan unduhan lampiran (token berumur 2 menit)
app.use('/bimbingan', bimbinganRoutes); // daftar mahasiswa bimbingan (khusus dosen)
app.use('/foto', fotoRoutes); // upload dan hapus foto profil
app.use('/notifikasi', notifikasiRoutes); // notifikasi dalam aplikasi (polling)
app.use('/chat', chatRoutes); // chat mahasiswa <-> dosen (polling)

// Foto profil disajikan langsung. Nama file acak dan tipe sudah divalidasi saat
// upload, jadi aman dibuka tanpa token (supaya Image.network bisa memuatnya).
const avatarDir = path.join(__dirname, 'uploads', 'avatar');
fs.mkdirSync(avatarDir, { recursive: true });
app.use(
  '/avatar',
  express.static(avatarDir, {
    setHeaders: (res) => res.setHeader('X-Content-Type-Options', 'nosniff'),
  })
);

const PORT = process.env.PORT || 3000;

app.listen(PORT, () => {
  console.log(`Server jalan di http://localhost:${PORT}`);

  // Cek koneksi database saat server start
  pool
    .query('SELECT 1')
    .then(() => console.log('MySQL terhubung'))
    .catch((err) => console.error('Gagal konek MySQL:', err.message));
});