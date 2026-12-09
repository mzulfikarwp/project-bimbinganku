const express = require('express');
const jwt = require('jsonwebtoken');
const fs = require('fs');
const path = require('path');
const pool = require('../config/db');

const router = express.Router();
const UPLOAD_DIR = path.join(__dirname, '..', 'uploads');

// GET /unduh/:token  (TANPA header Authorization: dipakai browser)
// Token dibuat oleh POST /sesi/:id/lampiran/:lid/tautan, berlaku 2 menit, dan
// hanya untuk satu lampiran. Token login biasa tidak bisa dipakai di sini
// (tidak punya klaim tipe 'unduh'), begitu pula sebaliknya.
router.get('/:token', async (req, res) => {
  let payload;
  try {
    payload = jwt.verify(req.params.token, process.env.JWT_SECRET);
  } catch (err) {
    return res
      .status(401)
      .send('Tautan unduhan tidak valid atau sudah kedaluwarsa');
  }
  if (payload.tipe !== 'unduh') {
    return res.status(401).send('Tautan unduhan tidak valid');
  }

  try {
    const [rows] = await pool.query(
      'SELECT nama_file, nama_asli FROM lampiran WHERE id = ?',
      [payload.lid]
    );
    if (rows.length === 0) {
      return res.status(404).send('File tidak ditemukan');
    }

    const lokasi = path.join(UPLOAD_DIR, rows[0].nama_file);
    if (!fs.existsSync(lokasi)) {
      return res.status(404).send('File tidak ditemukan');
    }

    res.set('X-Content-Type-Options', 'nosniff');
    return res.download(lokasi, rows[0].nama_asli); // selalu sebagai unduhan
  } catch (err) {
    console.error(err);
    return res.status(500).send('Terjadi kesalahan pada server');
  }
});

module.exports = router;