const express = require('express');
const pool = require('../config/db');
const { verifyToken, requireRole } = require('../middleware/auth');

const router = express.Router();

// Semua endpoint sesi butuh login sebagai mahasiswa atau dosen
router.use(verifyToken, requireRole('mahasiswa', 'dosen'));

// ---------- helper ----------

const SELECT_SESI = `
  SELECT s.id, s.judul, s.deskripsi, s.jadwal, s.status,
         s.mahasiswa_id, s.dosen_id,
         m.nama AS mahasiswa_nama, d.nama AS dosen_nama
  FROM sesi s
  LEFT JOIN users m ON m.id = s.mahasiswa_id
  JOIN users d ON d.id = s.dosen_id`;

function toResponse(row, role) {
  return {
    id: row.id,
    judul: row.judul,
    deskripsi: row.deskripsi,
    jadwal: row.jadwal, // string 'YYYY-MM-DD HH:mm:ss' (dateStrings: true di db.js)
    status: row.status,
    mahasiswa_id: row.mahasiswa_id,
    dosen_id: row.dosen_id,
    // Lawan bicara: dosen melihat nama mahasiswa, mahasiswa melihat nama dosen
    partner_nama: role === 'dosen' ? row.mahasiswa_nama : row.dosen_nama,
  };
}

// Format dari Flutter: 'YYYY-MM-DD HH:mm:ss'. Mengembalikan string yang
// sudah dinormalisasi, atau null kalau formatnya salah / sudah lewat.
function validasiJadwal(str) {
  if (typeof str !== 'string') return null;
  if (!/^\d{4}-\d{2}-\d{2} \d{2}:\d{2}(:\d{2})?$/.test(str)) return null;

  const normal = str.length === 16 ? `${str}:00` : str;
  const waktu = new Date(normal.replace(' ', 'T'));
  if (Number.isNaN(waktu.getTime())) return null;
  if (waktu.getTime() <= Date.now()) return null;
  return normal;
}

// Apakah dosen ini sudah punya slot/sesi aktif di waktu yang sama?
async function adaJadwalSama(dosenId, jadwal, { excludeId } = {}) {
  let sql = `SELECT id FROM sesi
             WHERE dosen_id = ? AND jadwal = ?
               AND status IN ('tersedia', 'menunggu', 'disetujui')`;
  const params = [dosenId, jadwal];

  if (excludeId) {
    sql += ' AND id <> ?';
    params.push(excludeId);
  }

  const [rows] = await pool.query(sql, params);
  return rows.length > 0;
}

// Siapa boleh mengubah status apa (status lama -> status baru yang boleh)
const TRANSISI_DOSEN = {
  menunggu: ['disetujui', 'ditolak'],
  disetujui: ['selesai', 'dibatalkan'],
};
const TRANSISI_MAHASISWA = {
  menunggu: ['dibatalkan'],
};

// ---------- endpoint ----------

// GET /sesi
//  - mahasiswa: sesi yang dia pesan
//  - dosen    : semua sesinya, termasuk slot yang masih 'tersedia'
router.get('/', async (req, res) => {
  try {
    const kolom = req.user.role === 'dosen' ? 's.dosen_id' : 's.mahasiswa_id';
    const [rows] = await pool.query(
      `${SELECT_SESI} WHERE ${kolom} = ? ORDER BY s.created_at DESC, s.id DESC`,
      [req.user.id]
    );
    return res.json({ sesi: rows.map((r) => toResponse(r, req.user.role)) });
  } catch (err) {
    console.error(err);
    return res.status(500).json({ message: 'Terjadi kesalahan pada server' });
  }
});

// POST /sesi  (khusus dosen) -> membuat slot, status 'tersedia'
router.post('/', requireRole('dosen'), async (req, res) => {
  try {
    const { judul, deskripsi, jadwal } = req.body;

    if (!judul || !String(judul).trim()) {
      return res.status(400).json({ message: 'Judul wajib diisi' });
    }
    if (!deskripsi || !String(deskripsi).trim()) {
      return res.status(400).json({ message: 'Deskripsi wajib diisi' });
    }

    const jadwalFix = validasiJadwal(jadwal);
    if (!jadwalFix) {
      return res.status(400).json({
        message: 'Jadwal tidak valid atau sudah lewat (format YYYY-MM-DD HH:mm)',
      });
    }

    if (await adaJadwalSama(req.user.id, jadwalFix)) {
      return res
        .status(409)
        .json({ message: 'Kamu sudah punya slot atau sesi di waktu itu' });
    }

    const [result] = await pool.query(
      `INSERT INTO sesi (judul, deskripsi, mahasiswa_id, dosen_id, jadwal, status)
       VALUES (?, ?, NULL, ?, ?, 'tersedia')`,
      [String(judul).trim(), String(deskripsi).trim(), req.user.id, jadwalFix]
    );

    const [rows] = await pool.query(`${SELECT_SESI} WHERE s.id = ?`, [
      result.insertId,
    ]);
    return res
      .status(201)
      .json({ message: 'Slot dibuat', sesi: toResponse(rows[0], 'dosen') });
  } catch (err) {
    console.error(err);
    return res.status(500).json({ message: 'Terjadi kesalahan pada server' });
  }
});

// POST /sesi/:id/pesan  (khusus mahasiswa) body: { judul, deskripsi }
// Mahasiswa memesan slot yang 'tersedia' -> status menjadi 'menunggu'.
router.post('/:id/pesan', requireRole('mahasiswa'), async (req, res) => {
  try {
    const slotId = Number(req.params.id);
    const { judul, deskripsi } = req.body;

    if (!Number.isInteger(slotId)) {
      return res.status(400).json({ message: 'ID slot tidak valid' });
    }
    if (!judul || !String(judul).trim()) {
      return res.status(400).json({ message: 'Judul wajib diisi' });
    }
    if (!deskripsi || !String(deskripsi).trim()) {
      return res.status(400).json({ message: 'Deskripsi wajib diisi' });
    }

    // Satu query atomik: kalau dua mahasiswa memesan bersamaan, hanya satu yang
    // berhasil (WHERE status = 'tersedia'), yang lain mendapat affectedRows = 0.
    // Catatan: MySQL mengevaluasi SET dari kiri ke kanan, jadi slot_judul dan
    // slot_deskripsi harus ditulis SEBELUM judul dan deskripsi diganti.
    const [result] = await pool.query(
      `UPDATE sesi
       SET slot_judul = judul,
           slot_deskripsi = deskripsi,
           judul = ?,
           deskripsi = ?,
           mahasiswa_id = ?,
           status = 'menunggu'
       WHERE id = ? AND status = 'tersedia' AND mahasiswa_id IS NULL
         AND jadwal > NOW()`,
      [String(judul).trim(), String(deskripsi).trim(), req.user.id, slotId]
    );

    if (result.affectedRows === 0) {
      const [cek] = await pool.query('SELECT id FROM sesi WHERE id = ?', [slotId]);
      if (cek.length === 0) {
        return res.status(404).json({ message: 'Slot tidak ditemukan' });
      }
      return res
        .status(409)
        .json({ message: 'Slot sudah diambil mahasiswa lain atau sudah lewat' });
    }

    const [rows] = await pool.query(`${SELECT_SESI} WHERE s.id = ?`, [slotId]);
    return res
      .status(200)
      .json({ message: 'Slot dipesan', sesi: toResponse(rows[0], 'mahasiswa') });
  } catch (err) {
    console.error(err);
    return res.status(500).json({ message: 'Terjadi kesalahan pada server' });
  }
});

// PATCH /sesi/:id/status  body: { status }
router.patch('/:id/status', async (req, res) => {
  try {
    const id = Number(req.params.id);
    const statusBaru = req.body.status;

    if (!Number.isInteger(id)) {
      return res.status(400).json({ message: 'ID sesi tidak valid' });
    }

    const [rows] = await pool.query('SELECT * FROM sesi WHERE id = ?', [id]);
    const sesi = rows[0];
    if (!sesi) {
      return res.status(404).json({ message: 'Sesi tidak ditemukan' });
    }

    // Hanya pemilik sesi yang boleh mengubah statusnya
    const pemilikDosen =
      req.user.role === 'dosen' && sesi.dosen_id === req.user.id;
    const pemilikMahasiswa =
      req.user.role === 'mahasiswa' && sesi.mahasiswa_id === req.user.id;

    if (!pemilikDosen && !pemilikMahasiswa) {
      return res.status(403).json({ message: 'Kamu tidak berhak mengubah sesi ini' });
    }

    const aturan = pemilikDosen ? TRANSISI_DOSEN : TRANSISI_MAHASISWA;
    const boleh = aturan[sesi.status] || [];
    if (!boleh.includes(statusBaru)) {
      return res.status(400).json({
        message: `Status tidak bisa diubah dari "${sesi.status}" ke "${statusBaru}"`,
      });
    }

    await pool.query('UPDATE sesi SET status = ? WHERE id = ?', [statusBaru, id]);

    // Pengajuan ditolak dosen, atau dibatalkan mahasiswa: slot asli dibuka lagi
    // supaya mahasiswa lain bisa memesannya. Sesi yang ditolak/dibatalkan tetap
    // tersimpan sebagai riwayat.
    const slotDibukaLagi =
      sesi.slot_judul !== null &&
      (statusBaru === 'ditolak' ||
        (statusBaru === 'dibatalkan' && pemilikMahasiswa));

    if (slotDibukaLagi) {
      const jadwalMasihAda = new Date(sesi.jadwal.replace(' ', 'T')) > new Date();
      const bentrok = await adaJadwalSama(sesi.dosen_id, sesi.jadwal, {
        excludeId: id,
      });

      if (jadwalMasihAda && !bentrok) {
        await pool.query(
          `INSERT INTO sesi (judul, deskripsi, mahasiswa_id, dosen_id, jadwal, status)
           VALUES (?, ?, NULL, ?, ?, 'tersedia')`,
          [
            sesi.slot_judul,
            sesi.slot_deskripsi || 'Slot tersedia',
            sesi.dosen_id,
            sesi.jadwal,
          ]
        );
      }
    }

    const [hasil] = await pool.query(`${SELECT_SESI} WHERE s.id = ?`, [id]);
    return res.json({
      message: 'Status diperbarui',
      sesi: toResponse(hasil[0], req.user.role),
    });
  } catch (err) {
    console.error(err);
    return res.status(500).json({ message: 'Terjadi kesalahan pada server' });
  }
});

// DELETE /sesi/:id  (khusus dosen) -> hapus slot yang masih 'tersedia'
router.delete('/:id', requireRole('dosen'), async (req, res) => {
  try {
    const id = Number(req.params.id);
    if (!Number.isInteger(id)) {
      return res.status(400).json({ message: 'ID slot tidak valid' });
    }

    const [result] = await pool.query(
      "DELETE FROM sesi WHERE id = ? AND dosen_id = ? AND status = 'tersedia'",
      [id, req.user.id]
    );

    if (result.affectedRows === 0) {
      return res.status(404).json({
        message: 'Slot tidak ditemukan, bukan milikmu, atau sudah dipesan mahasiswa',
      });
    }
    return res.json({ message: 'Slot dihapus' });
  } catch (err) {
    console.error(err);
    return res.status(500).json({ message: 'Terjadi kesalahan pada server' });
  }
});

module.exports = router;