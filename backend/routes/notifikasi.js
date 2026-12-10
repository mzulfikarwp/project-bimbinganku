const express = require('express');
const pool = require('../config/db');
const { verifyToken } = require('../middleware/auth');

const router = express.Router();
router.use(verifyToken);

const MAKS_DAFTAR = 50;

// GET /notifikasi -> 50 notifikasi terbaru milik user + jumlah yang belum dibaca
router.get('/', async (req, res) => {
  try {
    const [rows] = await pool.query(
      `SELECT id, tipe, judul, isi, sesi_id, dibaca, created_at
       FROM notifikasi WHERE user_id = ? ORDER BY id DESC LIMIT ?`,
      [req.user.id, MAKS_DAFTAR]
    );
    const [[{ n }]] = await pool.query(
      'SELECT COUNT(*) AS n FROM notifikasi WHERE user_id = ? AND dibaca = 0',
      [req.user.id]
    );
    return res.json({
      notifikasi: rows.map((r) => ({ ...r, dibaca: r.dibaca === 1 })),
      belum_dibaca: Number(n),
    });
  } catch (err) {
    console.error(err);
    return res.status(500).json({ message: 'Terjadi kesalahan pada server' });
  }
});

// PATCH /notifikasi/baca-semua
router.patch('/baca-semua', async (req, res) => {
  try {
    await pool.query(
      'UPDATE notifikasi SET dibaca = 1 WHERE user_id = ? AND dibaca = 0',
      [req.user.id]
    );
    return res.json({ message: 'Semua notifikasi ditandai dibaca' });
  } catch (err) {
    console.error(err);
    return res.status(500).json({ message: 'Terjadi kesalahan pada server' });
  }
});

// PATCH /notifikasi/:id/baca  (hanya notifikasi milik sendiri)
router.patch('/:id/baca', async (req, res) => {
  try {
    const id = Number(req.params.id);
    if (!Number.isInteger(id)) {
      return res.status(400).json({ message: 'ID notifikasi tidak valid' });
    }
    await pool.query(
      'UPDATE notifikasi SET dibaca = 1 WHERE id = ? AND user_id = ?',
      [id, req.user.id]
    );
    return res.json({ message: 'Notifikasi ditandai dibaca' });
  } catch (err) {
    console.error(err);
    return res.status(500).json({ message: 'Terjadi kesalahan pada server' });
  }
});

module.exports = router;