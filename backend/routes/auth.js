const express = require('express');
const bcrypt = require('bcrypt');
const jwt = require('jsonwebtoken');
const pool = require('../config/db');
const { verifyToken } = require('../middleware/auth');

const router = express.Router();

// Baris users dari database -> bentuk respons (nama file foto jadi alamat /avatar/...)
function withFoto(row) {
  const { foto, ...rest } = row;
  return { ...rest, foto_url: foto ? `/avatar/${foto}` : null };
}

// Role 'admin' sengaja tidak bisa dibuat lewat register publik.
// Akun admin dibuat manual lewat phpMyAdmin / seed.
const ROLE_BOLEH_DAFTAR = ['mahasiswa', 'dosen'];

// POST /auth/register
router.post('/register', async (req, res) => {
  try {
    const { nama, email, password, role, nim_nip } = req.body;

    if (!nama || !email || !password || !role) {
      return res
        .status(400)
        .json({ message: 'nama, email, password, dan role wajib diisi' });
    }
    if (!ROLE_BOLEH_DAFTAR.includes(role)) {
      return res.status(400).json({ message: 'Role tidak valid' });
    }
    if (password.length < 6) {
      return res.status(400).json({ message: 'Password minimal 6 karakter' });
    }

    const [exist] = await pool.query('SELECT id FROM users WHERE email = ?', [
      email,
    ]);
    if (exist.length > 0) {
      return res.status(409).json({ message: 'Email sudah terdaftar' });
    }

    const passwordHash = await bcrypt.hash(password, 10);
    const [result] = await pool.query(
      'INSERT INTO users (nama, email, password_hash, role, nim_nip) VALUES (?, ?, ?, ?, ?)',
      [nama, email, passwordHash, role, nim_nip || null]
    );

    return res.status(201).json({
      message: 'Registrasi berhasil',
      user: { id: result.insertId, nama, email, role, nim_nip: nim_nip || null },
    });
  } catch (err) {
    console.error(err);
    return res.status(500).json({ message: 'Terjadi kesalahan pada server' });
  }
});

// POST /auth/login
router.post('/login', async (req, res) => {
  try {
    const { email, password } = req.body;

    if (!email || !password) {
      return res.status(400).json({ message: 'Email dan password wajib diisi' });
    }

    const [rows] = await pool.query('SELECT * FROM users WHERE email = ?', [
      email,
    ]);
    const user = rows[0];

    // Pesan sengaja sama untuk email salah maupun password salah
    const gagal = { message: 'Email atau password salah' };
    if (!user) return res.status(401).json(gagal);

    const cocok = await bcrypt.compare(password, user.password_hash);
    if (!cocok) return res.status(401).json(gagal);

    const token = jwt.sign(
      { id: user.id, role: user.role, nama: user.nama },
      process.env.JWT_SECRET,
      { expiresIn: process.env.JWT_EXPIRES || '7d' }
    );

    return res.json({
      token,
      user: {
        id: user.id,
        nama: user.nama,
        email: user.email,
        role: user.role,
        nim_nip: user.nim_nip,
      },
    });
  } catch (err) {
    console.error(err);
    return res.status(500).json({ message: 'Terjadi kesalahan pada server' });
  }
});

// GET /auth/me  (butuh token)
router.get('/me', verifyToken, async (req, res) => {
  try {
    const [rows] = await pool.query(
      'SELECT id, nama, email, role, nim_nip, foto FROM users WHERE id = ?',
      [req.user.id]
    );
    if (rows.length === 0) {
      return res.status(404).json({ message: 'User tidak ditemukan' });
    }
    return res.json({ user: withFoto(rows[0]) });
  } catch (err) {
    console.error(err);
    return res.status(500).json({ message: 'Terjadi kesalahan pada server' });
  }
});

// PATCH /auth/me  (butuh token)  body: { nama, nim_nip }
// Email tidak bisa diubah karena dipakai untuk login.
router.patch('/me', verifyToken, async (req, res) => {
  try {
    const nama = typeof req.body.nama === 'string' ? req.body.nama.trim() : '';
    const nimNipMentah =
      typeof req.body.nim_nip === 'string' ? req.body.nim_nip.trim() : '';

    if (nama.length < 2 || nama.length > 100) {
      return res.status(400).json({ message: 'Nama harus 2 sampai 100 karakter' });
    }
    if (nimNipMentah.length > 30) {
      return res.status(400).json({ message: 'NIM/NIP maksimal 30 karakter' });
    }
    if (nimNipMentah && !/^[0-9A-Za-z.\- ]+$/.test(nimNipMentah)) {
      return res.status(400).json({
        message: 'NIM/NIP hanya boleh berisi huruf, angka, titik, strip, dan spasi',
      });
    }

    await pool.query('UPDATE users SET nama = ?, nim_nip = ? WHERE id = ?', [
      nama,
      nimNipMentah || null, // kosong disimpan sebagai NULL
      req.user.id,
    ]);

    const [rows] = await pool.query(
      'SELECT id, nama, email, role, nim_nip, foto FROM users WHERE id = ?',
      [req.user.id]
    );
    if (rows.length === 0) {
      return res.status(404).json({ message: 'User tidak ditemukan' });
    }
    const user = withFoto(rows[0]);

    // Nama ada di dalam token, jadi terbitkan token baru supaya tidak basi
    const token = jwt.sign(
      { id: user.id, role: user.role, nama: user.nama },
      process.env.JWT_SECRET,
      { expiresIn: process.env.JWT_EXPIRES || '7d' }
    );

    return res.json({ message: 'Profil diperbarui', user, token });
  } catch (err) {
    console.error(err);
    return res.status(500).json({ message: 'Terjadi kesalahan pada server' });
  }
});

// PATCH /auth/password  (butuh token)  body: { password_lama, password_baru }
router.patch('/password', verifyToken, async (req, res) => {
  try {
    const { password_lama: lama, password_baru: baru } = req.body;

    if (typeof lama !== 'string' || typeof baru !== 'string' || !lama || !baru) {
      return res
        .status(400)
        .json({ message: 'Password lama dan password baru wajib diisi' });
    }
    if (baru.length < 6) {
      return res.status(400).json({ message: 'Password baru minimal 6 karakter' });
    }
    // bcrypt hanya memakai 72 byte pertama; tolak yang lebih panjang supaya
    // tidak ada bagian password yang diam-diam diabaikan
    if (Buffer.byteLength(baru, 'utf8') > 72) {
      return res
        .status(400)
        .json({ message: 'Password baru maksimal 72 karakter' });
    }
    if (baru === lama) {
      return res.status(400).json({
        message: 'Password baru tidak boleh sama dengan password lama',
      });
    }

    const [rows] = await pool.query(
      'SELECT password_hash FROM users WHERE id = ?',
      [req.user.id]
    );
    if (rows.length === 0) {
      return res.status(404).json({ message: 'User tidak ditemukan' });
    }

    const cocok = await bcrypt.compare(lama, rows[0].password_hash);
    if (!cocok) {
      // 400 (bukan 401) supaya aplikasi tidak mengira sesi login berakhir
      return res.status(400).json({ message: 'Password lama salah' });
    }

    const hashBaru = await bcrypt.hash(baru, 10);
    await pool.query('UPDATE users SET password_hash = ? WHERE id = ?', [
      hashBaru,
      req.user.id,
    ]);
    return res.json({ message: 'Password berhasil diubah' });
  } catch (err) {
    console.error(err);
    return res.status(500).json({ message: 'Terjadi kesalahan pada server' });
  }
});

module.exports = router;