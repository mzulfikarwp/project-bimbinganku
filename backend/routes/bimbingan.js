const express = require('express');
const pool = require('../config/db');
const { verifyToken, requireRole } = require('../middleware/auth');

const router = express.Router();

router.use(verifyToken, requireRole('dosen'));

// GET /bimbingan/mahasiswa
// "Mahasiswa bimbingan" = mahasiswa yang pendaftarannya ke dosen ini sudah
// disetujui (status 'disetujui') atau sudah selesai (status 'selesai').
// Mahasiswa yang hanya menunggu atau ditolak tidak dihitung.
router.get('/mahasiswa', async (req, res) => {
  try {
    const [rows] = await pool.query(
      `SELECT u.id, u.nama, u.nim_nip,
              SUM(s.status = 'selesai') AS selesai,
              (SELECT s2.judul FROM sesi s2
                WHERE s2.dosen_id = ? AND s2.mahasiswa_id = u.id
                  AND s2.status IN ('disetujui', 'selesai')
                ORDER BY s2.jadwal DESC LIMIT 1) AS topik_terakhir
       FROM sesi s
       JOIN users u ON u.id = s.mahasiswa_id
       WHERE s.dosen_id = ?
         AND s.mahasiswa_id IS NOT NULL
         AND s.status IN ('disetujui', 'selesai')
       GROUP BY u.id, u.nama, u.nim_nip
       ORDER BY u.nama`,
      [req.user.id, req.user.id]
    );

    return res.json({
      mahasiswa: rows.map((r) => ({
        id: r.id,
        nama: r.nama,
        nim_nip: r.nim_nip,
        selesai: Number(r.selesai) || 0,
        topik_terakhir: r.topik_terakhir,
      })),
    });
  } catch (err) {
    console.error(err);
    return res.status(500).json({ message: 'Terjadi kesalahan pada server' });
  }
});

module.exports = router;