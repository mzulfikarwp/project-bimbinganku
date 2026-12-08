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

// GET /dosen/:id/slot  -> slot milik dosen itu yang belum lewat dan MASIH ADA
// kursi kosong. Slot hilang dari daftar hanya kalau sudah penuh, atau kalau
// mahasiswa yang melihatnya sudah memesan slot itu.
router.get('/:id/slot', verifyToken, async (req, res) => {
  try {
    const dosenId = Number(req.params.id);
    if (!Number.isInteger(dosenId)) {
      return res.status(400).json({ message: 'ID dosen tidak valid' });
    }

    const [rows] = await pool.query(
      `SELECT * FROM (
         SELECT s.id, s.judul, s.deskripsi, s.jadwal, s.kapasitas,
                (SELECT COUNT(*) FROM sesi b
                  WHERE b.slot_id = s.id
                    AND b.status IN ('menunggu', 'disetujui', 'selesai')) AS terisi
         FROM sesi s
         WHERE s.dosen_id = ? AND s.status = 'tersedia' AND s.jadwal > NOW()
           AND NOT EXISTS (
             SELECT 1 FROM sesi x
             WHERE x.slot_id = s.id AND x.mahasiswa_id = ?
               AND x.status IN ('menunggu', 'disetujui', 'selesai'))
       ) t
       WHERE t.terisi < t.kapasitas
       ORDER BY t.jadwal ASC`,
      [dosenId, req.user.id]
    );

    const slot = rows.map((r) => ({
      id: r.id,
      judul: r.judul,
      deskripsi: r.deskripsi,
      jadwal: r.jadwal,
      kapasitas: r.kapasitas,
      terisi: Number(r.terisi),
      sisa: r.kapasitas - Number(r.terisi),
    }));
    return res.json({ slot });
  } catch (err) {
    console.error(err);
    return res.status(500).json({ message: 'Terjadi kesalahan pada server' });
  }
});

module.exports = router;