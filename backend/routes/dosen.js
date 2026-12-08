const express = require('express');
const pool = require('../config/db');
const { verifyToken } = require('../middleware/auth');

const router = express.Router();

// GET /dosen  -> daftar dosen untuk dropdown di halaman booking
router.get('/', verifyToken, async (req, res) => {
  try {
    const [rows] = await pool.query(
      "SELECT id, nama FROM users WHERE role = 'dosen' ORDER BY nama"
    );
    return res.json({ dosen: rows });
  } catch (err) {
    console.error(err);
    return res.status(500).json({ message: 'Terjadi kesalahan pada server' });
  }
});

// GET /dosen/:id/slot  -> slot 'tersedia' milik dosen itu yang belum lewat
router.get('/:id/slot', verifyToken, async (req, res) => {
  try {
    const dosenId = Number(req.params.id);
    if (!Number.isInteger(dosenId)) {
      return res.status(400).json({ message: 'ID dosen tidak valid' });
    }

    const [rows] = await pool.query(
      `SELECT id, judul, deskripsi, jadwal
       FROM sesi
       WHERE dosen_id = ? AND status = 'tersedia' AND mahasiswa_id IS NULL
         AND jadwal > NOW()
       ORDER BY jadwal ASC`,
      [dosenId]
    );
    return res.json({ slot: rows });
  } catch (err) {
    console.error(err);
    return res.status(500).json({ message: 'Terjadi kesalahan pada server' });
  }
});

module.exports = router;