const express = require('express');
const multer = require('multer');
const jwt = require('jsonwebtoken');
const crypto = require('crypto');
const fs = require('fs');
const path = require('path');
const pool = require('../config/db');
const { cariSesiMilikku, STATUS_BOLEH_MENULIS } = require('../helpers/aksesSesi');
const { buatNotifikasi } = require('../helpers/notifikasi');

// Dipasang di sesi.js sebagai /sesi/:id/lampiran (sudah lewat verifyToken)
const router = express.Router({ mergeParams: true });

const UPLOAD_DIR = path.join(__dirname, '..', 'uploads');
const MAKS_UKURAN = 10 * 1024 * 1024; // 10 MB
const MAKS_FILE_PER_SESI = 10;

const MIME_DOCX =
  'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
const MAGIC_JPEG = [0xff, 0xd8, 0xff];

// ekstensi yang diizinkan -> mime resmi + "tanda pengenal" byte awal file.
// Tipe file ditentukan dari ekstensi + isi file, BUKAN dari klaim klien.
const TIPE = {
  '.pdf': { mime: 'application/pdf', magic: [0x25, 0x50, 0x44, 0x46] },
  '.png': { mime: 'image/png', magic: [0x89, 0x50, 0x4e, 0x47] },
  '.jpg': { mime: 'image/jpeg', magic: MAGIC_JPEG },
  '.jpeg': { mime: 'image/jpeg', magic: MAGIC_JPEG },
  '.docx': { mime: MIME_DOCX, magic: [0x50, 0x4b, 0x03, 0x04] },
  '.doc': { mime: 'application/msword', magic: [0xd0, 0xcf, 0x11, 0xe0] },
};

function cocokMagic(filePath, magic) {
  const fd = fs.openSync(filePath, 'r');
  try {
    const buf = Buffer.alloc(magic.length);
    const dibaca = fs.readSync(fd, buf, 0, magic.length, 0);
    return dibaca === magic.length && magic.every((b, i) => buf[i] === b);
  } finally {
    fs.closeSync(fd);
  }
}

function hapusFileDiam(namaFile) {
  fs.unlink(path.join(UPLOAD_DIR, namaFile), () => {});
}

const upload = multer({
  storage: multer.diskStorage({
    destination: (req, file, cb) => cb(null, UPLOAD_DIR),
    // Nama di disk acak, nama asli dari klien tidak pernah dipakai sebagai path
    filename: (req, file, cb) =>
      cb(
        null,
        crypto.randomBytes(16).toString('hex') +
          path.extname(file.originalname).toLowerCase()
      ),
  }),
  limits: { fileSize: MAKS_UKURAN, files: 1 },
  fileFilter: (req, file, cb) => {
    const ext = path.extname(file.originalname).toLowerCase();
    if (!TIPE[ext]) {
      return cb(
        new Error('Tipe file tidak didukung. Gunakan PDF, DOC/DOCX, JPG, atau PNG')
      );
    }
    cb(null, true);
  },
});

function terimaFile(req, res, next) {
  upload.single('file')(req, res, (err) => {
    if (!err) return next();
    if (err.code === 'LIMIT_FILE_SIZE') {
      return res.status(413).json({ message: 'Ukuran file maksimal 10 MB' });
    }
    return res.status(400).json({ message: err.message });
  });
}

const SELECT_LAMPIRAN = `
  SELECT l.id, l.sesi_id, l.nama_asli, l.mime, l.ukuran,
         l.pengunggah_id, l.created_at,
         u.nama AS pengunggah_nama, u.role AS pengunggah_role
  FROM lampiran l
  JOIN users u ON u.id = l.pengunggah_id`;

function toResponse(row, userId) {
  return { ...row, milikku: row.pengunggah_id === userId };
}

// Semua endpoint di sini: sesi harus MILIK user (dosen / mahasiswa pemilik)
router.use(async (req, res, next) => {
  try {
    const sesiId = Number(req.params.id);
    if (!Number.isInteger(sesiId)) {
      return res.status(400).json({ message: 'ID sesi tidak valid' });
    }
    const sesi = await cariSesiMilikku(sesiId, req.user);
    if (!sesi) {
      return res.status(404).json({ message: 'Sesi tidak ditemukan' });
    }
    req.sesi = sesi;
    next();
  } catch (err) {
    console.error(err);
    return res.status(500).json({ message: 'Terjadi kesalahan pada server' });
  }
});

// GET /sesi/:id/lampiran
router.get('/', async (req, res) => {
  try {
    const [rows] = await pool.query(
      `${SELECT_LAMPIRAN} WHERE l.sesi_id = ? ORDER BY l.created_at ASC, l.id ASC`,
      [req.sesi.id]
    );
    return res.json({ lampiran: rows.map((r) => toResponse(r, req.user.id)) });
  } catch (err) {
    console.error(err);
    return res.status(500).json({ message: 'Terjadi kesalahan pada server' });
  }
});

// Dicek SEBELUM file diterima, supaya file yang ditolak tidak sempat tersimpan
async function cekBolehUnggah(req, res, next) {
  try {
    if (!STATUS_BOLEH_MENULIS.includes(req.sesi.status)) {
      return res.status(409).json({
        message: 'File hanya bisa dilampirkan pada sesi yang sudah disetujui atau selesai',
      });
    }
    const [[{ n }]] = await pool.query(
      'SELECT COUNT(*) AS n FROM lampiran WHERE sesi_id = ?',
      [req.sesi.id]
    );
    if (Number(n) >= MAKS_FILE_PER_SESI) {
      return res.status(409).json({
        message: `Maksimal ${MAKS_FILE_PER_SESI} file per sesi`,
      });
    }
    next();
  } catch (err) {
    console.error(err);
    return res.status(500).json({ message: 'Terjadi kesalahan pada server' });
  }
}

// POST /sesi/:id/lampiran   multipart/form-data, field "file"
router.post('/', cekBolehUnggah, terimaFile, async (req, res) => {
  const file = req.file;
  if (!file) {
    return res.status(400).json({ message: 'File wajib dilampirkan' });
  }

  try {
    const ext = path.extname(file.filename).toLowerCase();
    const tipe = TIPE[ext];

    if (!cocokMagic(file.path, tipe.magic)) {
      hapusFileDiam(file.filename);
      return res
        .status(400)
        .json({ message: 'Isi file tidak sesuai dengan ekstensinya' });
    }

    // multer membaca nama file sebagai latin1; kembalikan ke UTF-8
    const namaAsli = Buffer.from(file.originalname, 'latin1')
      .toString('utf8')
      .slice(0, 255);

    const [result] = await pool.query(
      `INSERT INTO lampiran
         (sesi_id, pengunggah_id, nama_asli, nama_file, mime, ukuran)
       VALUES (?, ?, ?, ?, ?, ?)`,
      [req.sesi.id, req.user.id, namaAsli, file.filename, tipe.mime, file.size]
    );
    const [rows] = await pool.query(`${SELECT_LAMPIRAN} WHERE l.id = ?`, [
      result.insertId,
    ]);

    await buatNotifikasi({
      userId: req.user.role === 'dosen' ? req.sesi.mahasiswa_id : req.sesi.dosen_id,
      tipe: 'comment',
      judul: `${req.user.nama} melampirkan file pada "${req.sesi.judul}"`,
      isi: namaAsli,
      sesiId: req.sesi.id,
    });

    return res
      .status(201)
      .json({ lampiran: toResponse(rows[0], req.user.id) });
  } catch (err) {
    hapusFileDiam(file.filename);
    console.error(err);
    return res.status(500).json({ message: 'Terjadi kesalahan pada server' });
  }
});

async function cariLampiranDiSesi(req, res) {
  const lid = Number(req.params.lid);
  if (!Number.isInteger(lid)) {
    res.status(400).json({ message: 'ID lampiran tidak valid' });
    return null;
  }
  const [rows] = await pool.query(
    'SELECT id, pengunggah_id, nama_file FROM lampiran WHERE id = ? AND sesi_id = ?',
    [lid, req.sesi.id]
  );
  if (rows.length === 0) {
    res.status(404).json({ message: 'Lampiran tidak ditemukan' });
    return null;
  }
  return rows[0];
}

// DELETE /sesi/:id/lampiran/:lid  -> hanya pengunggahnya
router.delete('/:lid', async (req, res) => {
  try {
    const lampiran = await cariLampiranDiSesi(req, res);
    if (!lampiran) return;

    if (lampiran.pengunggah_id !== req.user.id) {
      return res
        .status(403)
        .json({ message: 'Hanya pengunggah yang bisa menghapus file ini' });
    }

    await pool.query('DELETE FROM lampiran WHERE id = ?', [lampiran.id]);
    hapusFileDiam(lampiran.nama_file);
    return res.json({ message: 'Lampiran dihapus' });
  } catch (err) {
    console.error(err);
    return res.status(500).json({ message: 'Terjadi kesalahan pada server' });
  }
});

// POST /sesi/:id/lampiran/:lid/tautan -> tautan unduhan sekali pakai (2 menit).
// File bersifat pribadi, tapi browser tidak bisa mengirim header Authorization,
// jadi aplikasi meminta tautan berumur pendek lalu membukanya di browser.
router.post('/:lid/tautan', async (req, res) => {
  try {
    const lampiran = await cariLampiranDiSesi(req, res);
    if (!lampiran) return;

    const token = jwt.sign(
      { tipe: 'unduh', lid: lampiran.id },
      process.env.JWT_SECRET,
      { expiresIn: '2m' }
    );
    const url = `${req.protocol}://${req.get('host')}/unduh/${token}`;
    return res.json({ url });
  } catch (err) {
    console.error(err);
    return res.status(500).json({ message: 'Terjadi kesalahan pada server' });
  }
});

module.exports = router;