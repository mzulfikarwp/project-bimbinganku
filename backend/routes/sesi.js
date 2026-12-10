const express = require('express');
const pool = require('../config/db');
const { verifyToken, requireRole } = require('../middleware/auth');
const { cariSesiMilikku, STATUS_BOLEH_MENULIS } = require('../helpers/aksesSesi');
const lampiranRoutes = require('./lampiran');
const { buatNotifikasi, formatJadwal } = require('../helpers/notifikasi');

const router = express.Router();

// Semua endpoint sesi butuh login sebagai mahasiswa atau dosen
router.use(verifyToken, requireRole('mahasiswa', 'dosen'));

// Lampiran file per booking: /sesi/:id/lampiran/...
router.use('/:id/lampiran', lampiranRoutes);

// ---------- helper ----------

const STATUS_KURSI_TERPAKAI = "'menunggu', 'disetujui', 'selesai'";
const MAKS_KAPASITAS = 20;

// terisi = jumlah booking aktif pada slot ini (hanya bermakna untuk baris slot)
const SELECT_SESI = `
  SELECT s.id, s.judul, s.deskripsi, s.jadwal, s.status,
         s.mahasiswa_id, s.dosen_id, s.kapasitas, s.slot_id,
         (SELECT COUNT(*) FROM sesi b
           WHERE b.slot_id = s.id
             AND b.status IN (${STATUS_KURSI_TERPAKAI})) AS terisi,
         m.nama AS mahasiswa_nama, d.nama AS dosen_nama
  FROM sesi s
  LEFT JOIN users m ON m.id = s.mahasiswa_id
  JOIN users d ON d.id = s.dosen_id`;

function toResponse(row, role) {
  const respon = {
    id: row.id,
    judul: row.judul,
    deskripsi: row.deskripsi,
    jadwal: row.jadwal, // string 'YYYY-MM-DD HH:mm:ss' (dateStrings: true di db.js)
    status: row.status,
    mahasiswa_id: row.mahasiswa_id,
    dosen_id: row.dosen_id,
    slot_id: row.slot_id,
    // Lawan bicara: dosen melihat nama mahasiswa, mahasiswa melihat nama dosen
    partner_nama: role === 'dosen' ? row.mahasiswa_nama : row.dosen_nama,
  };
  // Baris slot membawa info kursi
  if (row.status === 'tersedia') {
    respon.kapasitas = row.kapasitas;
    respon.terisi = Number(row.terisi);
  }
  return respon;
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

// Apakah dosen ini sudah punya slot/sesi di waktu yang sama?
// Booking milik sebuah slot (slot_id terisi) tidak dihitung: mereka memang
// berada di waktu yang sama dengan slotnya.
async function adaJadwalSama(dosenId, jadwal) {
  const [rows] = await pool.query(
    `SELECT id FROM sesi
     WHERE dosen_id = ? AND jadwal = ? AND slot_id IS NULL
       AND status IN ('tersedia', 'menunggu', 'disetujui')`,
    [dosenId, jadwal]
  );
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

// POST /sesi  (khusus dosen) body: { judul, deskripsi, jadwal, kapasitas? }
// Membuat slot 'tersedia'. Judul + deskripsi hanya label slot.
router.post('/', requireRole('dosen'), async (req, res) => {
  try {
    const { judul, deskripsi, jadwal } = req.body;
    const kapasitas = req.body.kapasitas === undefined ? 1 : Number(req.body.kapasitas);

    if (!judul || !String(judul).trim()) {
      return res.status(400).json({ message: 'Judul wajib diisi' });
    }
    if (!deskripsi || !String(deskripsi).trim()) {
      return res.status(400).json({ message: 'Deskripsi wajib diisi' });
    }
    if (!Number.isInteger(kapasitas) || kapasitas < 1 || kapasitas > MAKS_KAPASITAS) {
      return res.status(400).json({
        message: `Kapasitas harus angka 1 sampai ${MAKS_KAPASITAS}`,
      });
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
      `INSERT INTO sesi (judul, deskripsi, mahasiswa_id, dosen_id, jadwal, status, kapasitas)
       VALUES (?, ?, NULL, ?, ?, 'tersedia', ?)`,
      [String(judul).trim(), String(deskripsi).trim(), req.user.id, jadwalFix, kapasitas]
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
// Membuat booking BARU (status 'menunggu') pada slot. Slot-nya sendiri tidak
// berubah, jadi beberapa mahasiswa bisa memesan slot yang sama sampai kapasitas
// penuh. Judul + deskripsi adalah topik bimbingan versi mahasiswa.
router.post('/:id/pesan', requireRole('mahasiswa'), async (req, res) => {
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

  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();

    // Kunci baris slot: kalau beberapa mahasiswa memesan bersamaan, mereka
    // diproses satu per satu sehingga kapasitas tidak bisa terlewati.
    const [slots] = await conn.query(
      `SELECT id, dosen_id, jadwal, kapasitas, (jadwal > NOW()) AS belum_lewat
       FROM sesi WHERE id = ? AND status = 'tersedia' FOR UPDATE`,
      [slotId]
    );
    const slot = slots[0];
    if (!slot) {
      await conn.rollback();
      return res.status(404).json({ message: 'Slot tidak ditemukan' });
    }
    if (!slot.belum_lewat) {
      await conn.rollback();
      return res.status(409).json({ message: 'Slot ini sudah lewat' });
    }

    const [[hitung]] = await conn.query(
      `SELECT COUNT(*) AS terisi,
              COALESCE(SUM(mahasiswa_id = ?), 0) AS milikku
       FROM sesi
       WHERE slot_id = ? AND status IN (${STATUS_KURSI_TERPAKAI})`,
      [req.user.id, slotId]
    );

    if (Number(hitung.milikku) > 0) {
      await conn.rollback();
      return res
        .status(409)
        .json({ message: 'Kamu sudah memesan slot ini' });
    }
    if (Number(hitung.terisi) >= slot.kapasitas) {
      await conn.rollback();
      return res
        .status(409)
        .json({ message: 'Slot sudah penuh, pilih slot lain' });
    }

    const [result] = await conn.query(
      `INSERT INTO sesi
         (judul, deskripsi, mahasiswa_id, dosen_id, jadwal, status, slot_id)
       VALUES (?, ?, ?, ?, ?, 'menunggu', ?)`,
      [
        String(judul).trim(),
        String(deskripsi).trim(),
        req.user.id,
        slot.dosen_id,
        slot.jadwal,
        slotId,
      ]
    );
    await conn.commit();

    await buatNotifikasi({
      userId: slot.dosen_id,
      tipe: 'schedule',
      judul: `Pengajuan sesi baru dari ${req.user.nama}`,
      isi: `${String(judul).trim()} • ${formatJadwal(slot.jadwal)}`,
      sesiId: result.insertId,
    });

    const [rows] = await pool.query(`${SELECT_SESI} WHERE s.id = ?`, [
      result.insertId,
    ]);
    return res
      .status(201)
      .json({ message: 'Slot dipesan', sesi: toResponse(rows[0], 'mahasiswa') });
  } catch (err) {
    await conn.rollback().catch(() => {});
    console.error(err);
    return res.status(500).json({ message: 'Terjadi kesalahan pada server' });
  } finally {
    conn.release();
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

    // Booking yang ditolak/dibatalkan tidak lagi dihitung sebagai kursi terpakai,
    // jadi kursi di slotnya otomatis kosong lagi (tidak perlu membuat slot baru).

    // Kabari pihak lainnya (dosen -> mahasiswa, mahasiswa -> dosen)
    const tujuan = pemilikDosen ? sesi.mahasiswa_id : sesi.dosen_id;
    const dariDosen = pemilikDosen;
    const teksStatus = {
      disetujui: { tipe: 'approved', judul: `${req.user.nama} menyetujui sesi "${sesi.judul}"` },
      ditolak: { tipe: 'rejected', judul: `${req.user.nama} menolak sesi "${sesi.judul}"` },
      selesai: { tipe: 'schedule', judul: `Sesi "${sesi.judul}" ditandai selesai` },
      dibatalkan: dariDosen
        ? { tipe: 'rejected', judul: `${req.user.nama} membatalkan sesi "${sesi.judul}"` }
        : { tipe: 'schedule', judul: `${req.user.nama} membatalkan pengajuan "${sesi.judul}"` },
    }[statusBaru];
    if (teksStatus) {
      await buatNotifikasi({
        userId: tujuan,
        tipe: teksStatus.tipe,
        judul: teksStatus.judul,
        isi: formatJadwal(sesi.jadwal),
        sesiId: id,
      });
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

// DELETE /sesi/:id  (khusus dosen) -> hapus slot 'tersedia'.
// Ditolak kalau masih ada booking aktif (menunggu / disetujui) di slot itu.
router.delete('/:id', requireRole('dosen'), async (req, res) => {
  const id = Number(req.params.id);
  if (!Number.isInteger(id)) {
    return res.status(400).json({ message: 'ID slot tidak valid' });
  }

  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();

    const [slots] = await conn.query(
      "SELECT id FROM sesi WHERE id = ? AND dosen_id = ? AND status = 'tersedia' FOR UPDATE",
      [id, req.user.id]
    );
    if (slots.length === 0) {
      await conn.rollback();
      return res
        .status(404)
        .json({ message: 'Slot tidak ditemukan atau bukan milikmu' });
    }

    const [[aktif]] = await conn.query(
      "SELECT COUNT(*) AS n FROM sesi WHERE slot_id = ? AND status IN ('menunggu', 'disetujui')",
      [id]
    );
    if (Number(aktif.n) > 0) {
      await conn.rollback();
      return res.status(409).json({
        message:
          'Masih ada mahasiswa yang memesan slot ini. Tolak atau batalkan pengajuannya dulu.',
      });
    }

    await conn.query('DELETE FROM sesi WHERE id = ?', [id]);
    await conn.commit();
    return res.json({ message: 'Slot dihapus' });
  } catch (err) {
    await conn.rollback().catch(() => {});
    console.error(err);
    return res.status(500).json({ message: 'Terjadi kesalahan pada server' });
  } finally {
    conn.release();
  }
});

// ---------- Catatan bimbingan (pribadi per booking) ----------

const MAKS_PANJANG_CATATAN = 2000;
const SELECT_CATATAN = `
  SELECT c.id, c.sesi_id, c.penulis_id, c.isi, c.created_at,
         u.nama AS penulis_nama, u.role AS penulis_role
  FROM catatan c
  JOIN users u ON u.id = c.penulis_id`;

// GET /sesi/:id/catatan -> daftar catatan sesi ini (lama -> baru)
router.get('/:id/catatan', async (req, res) => {
  try {
    const sesiId = Number(req.params.id);
    if (!Number.isInteger(sesiId)) {
      return res.status(400).json({ message: 'ID sesi tidak valid' });
    }

    const sesi = await cariSesiMilikku(sesiId, req.user);
    if (!sesi) {
      return res.status(404).json({ message: 'Sesi tidak ditemukan' });
    }

    const [rows] = await pool.query(
      `${SELECT_CATATAN} WHERE c.sesi_id = ? ORDER BY c.created_at ASC, c.id ASC`,
      [sesiId]
    );
    return res.json({ catatan: rows });
  } catch (err) {
    console.error(err);
    return res.status(500).json({ message: 'Terjadi kesalahan pada server' });
  }
});

// POST /sesi/:id/catatan  body: { isi } -> tambah catatan (dosen / mahasiswa)
router.post('/:id/catatan', async (req, res) => {
  try {
    const sesiId = Number(req.params.id);
    const isi = String(req.body.isi ?? '').trim();

    if (!Number.isInteger(sesiId)) {
      return res.status(400).json({ message: 'ID sesi tidak valid' });
    }
    if (!isi) {
      return res.status(400).json({ message: 'Isi catatan wajib diisi' });
    }
    if (isi.length > MAKS_PANJANG_CATATAN) {
      return res.status(400).json({
        message: `Catatan maksimal ${MAKS_PANJANG_CATATAN} karakter`,
      });
    }

    const sesi = await cariSesiMilikku(sesiId, req.user);
    if (!sesi) {
      return res.status(404).json({ message: 'Sesi tidak ditemukan' });
    }
    if (!STATUS_BOLEH_MENULIS.includes(sesi.status)) {
      return res.status(409).json({
        message: 'Catatan hanya bisa ditulis pada sesi yang sudah disetujui atau selesai',
      });
    }

    const [result] = await pool.query(
      'INSERT INTO catatan (sesi_id, penulis_id, isi) VALUES (?, ?, ?)',
      [sesiId, req.user.id, isi]
    );
    const [rows] = await pool.query(`${SELECT_CATATAN} WHERE c.id = ?`, [
      result.insertId,
    ]);

    await buatNotifikasi({
      userId: req.user.role === 'dosen' ? sesi.mahasiswa_id : sesi.dosen_id,
      tipe: 'comment',
      judul: `${req.user.nama} menambahkan catatan pada "${sesi.judul}"`,
      isi: isi,
      sesiId: sesi.id,
    });

    return res.status(201).json({ catatan: rows[0] });
  } catch (err) {
    console.error(err);
    return res.status(500).json({ message: 'Terjadi kesalahan pada server' });
  }
});

module.exports = router;