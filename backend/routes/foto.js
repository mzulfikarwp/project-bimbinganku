const express = require('express');
const multer = require('multer');
const crypto = require('crypto');
const fs = require('fs/promises');
const path = require('path');
const pool = require('../config/db');
const { verifyToken } = require('../middleware/auth');

const router = express.Router();

// Folder foto profil. Disajikan lewat express.static di index.js (alamat /avatar).
const AVATAR_DIR = path.join(__dirname, '..', 'uploads', 'avatar');
const MAKS_BYTE = 2 * 1024 * 1024; // 2 MB

// File ditahan di memori dulu supaya isinya bisa diperiksa sebelum disimpan
const upload = multer({
  storage: multer.memoryStorage(),
  limits: { fileSize: MAKS_BYTE, files: 1 },
});

// Tipe ditentukan dari ISI file (magic bytes), bukan dari nama atau Content-Type
// yang dikirim klien, karena keduanya bisa dipalsukan.
function deteksiTipe(buf) {
  if (buf.length >= 3 && buf[0] === 0xff && buf[1] === 0xd8 && buf[2] === 0xff) {
    return 'jpg';
  }
  if (
    buf.length >= 8 &&
    buf
      .subarray(0, 8)
      .equals(Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]))
  ) {
    return 'png';
  }
  if (
    buf.length >= 12 &&
    buf.toString('ascii', 0, 4) === 'RIFF' &&
    buf.toString('ascii', 8, 12) === 'WEBP'
  ) {
    return 'webp';
  }
  return null;
}

async function hapusFile(namaFile) {
  if (!namaFile) return;
  try {
    // basename: hanya satu nama file, tidak bisa keluar dari folder avatar
    await fs.unlink(path.join(AVATAR_DIR, path.basename(namaFile)));
  } catch (err) {
    if (err.code !== 'ENOENT') console.error('Gagal hapus foto lama:', err.message);
  }
}

function toUser(row) {
  return {
    id: row.id,
    nama: row.nama,
    email: row.email,
    role: row.role,
    nim_nip: row.nim_nip,
    foto_url: row.foto ? `/avatar/${row.foto}` : null,
  };
}

async function ambilUser(id) {
  const [rows] = await pool.query(
    'SELECT id, nama, email, role, nim_nip, foto FROM users WHERE id = ?',
    [id]
  );
  return rows[0];
}

// PUT /foto  (multipart, field "file")  -> ganti foto profil
router.put('/', verifyToken, (req, res) => {
  upload.single('file')(req, res, async (err) => {
    if (err) {
      if (err.code === 'LIMIT_FILE_SIZE') {
        return res.status(413).json({ message: 'Ukuran foto maksimal 2 MB' });
      }
      return res.status(400).json({ message: 'Upload gagal' });
    }
    if (!req.file) {
      return res
        .status(400)
        .json({ message: 'File foto wajib dikirim (field "file")' });
    }

    const ext = deteksiTipe(req.file.buffer);
    if (!ext) {
      return res
        .status(400)
        .json({ message: 'Format tidak didukung. Gunakan JPG, PNG, atau WebP' });
    }

    // Nama acak: tidak bisa ditebak, dan alamat berubah tiap ganti foto
    // sehingga cache lama tidak menampilkan foto yang usang.
    const namaFile = `${req.user.id}-${crypto.randomBytes(12).toString('hex')}.${ext}`;
    let tersimpan = false;

    try {
      const lama = await ambilUser(req.user.id);
      if (!lama) {
        return res.status(404).json({ message: 'User tidak ditemukan' });
      }

      await fs.mkdir(AVATAR_DIR, { recursive: true });
      await fs.writeFile(path.join(AVATAR_DIR, namaFile), req.file.buffer);
      tersimpan = true;

      await pool.query('UPDATE users SET foto = ? WHERE id = ?', [
        namaFile,
        req.user.id,
      ]);
      await hapusFile(lama.foto);

      return res.json({
        message: 'Foto diperbarui',
        user: toUser(await ambilUser(req.user.id)),
      });
    } catch (e) {
      console.error(e);
      if (tersimpan) await hapusFile(namaFile); // jangan tinggalkan file yatim
      return res.status(500).json({ message: 'Terjadi kesalahan pada server' });
    }
  });
});

// DELETE /foto  -> hapus foto profil
router.delete('/', verifyToken, async (req, res) => {
  try {
    const lama = await ambilUser(req.user.id);
    if (!lama) {
      return res.status(404).json({ message: 'User tidak ditemukan' });
    }

    await pool.query('UPDATE users SET foto = NULL WHERE id = ?', [req.user.id]);
    await hapusFile(lama.foto);

    return res.json({
      message: 'Foto dihapus',
      user: toUser(await ambilUser(req.user.id)),
    });
  } catch (e) {
    console.error(e);
    return res.status(500).json({ message: 'Terjadi kesalahan pada server' });
  }
});

module.exports = router;