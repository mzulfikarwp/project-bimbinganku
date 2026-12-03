const express = require('express');
const bcrypt = require('bcrypt');
const jwt = require('jsonwebtoken');
const pool = require('../config/db');
const { verifyToken } = require('../middleware/auth');

const router = express.Router();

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
      'SELECT id, nama, email, role, nim_nip FROM users WHERE id = ?',
      [req.user.id]
    );
    if (rows.length === 0) {
      return res.status(404).json({ message: 'User tidak ditemukan' });
    }
    return res.json({ user: rows[0] });
  } catch (err) {
    console.error(err);
    return res.status(500).json({ message: 'Terjadi kesalahan pada server' });
  }
});

module.exports = router;