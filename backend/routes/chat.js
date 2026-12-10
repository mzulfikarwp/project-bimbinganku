const express = require('express');
const pool = require('../config/db');
const { verifyToken, requireRole } = require('../middleware/auth');

const router = express.Router();
router.use(verifyToken, requireRole('mahasiswa', 'dosen'));

const MAKS_PANJANG = 1000;
const BATAS_AWAL = 100; // pesan yang dimuat saat ruang chat pertama dibuka
const BATAS_POLLING = 200;

// Waktu dikirim sebagai epoch detik (UNIX_TIMESTAMP): tidak bergantung zona
// waktu server MySQL, dan aplikasi mengubahnya ke jam lokal perangkat.
const KOLOM_PESAN = `id, pengirim_id, isi, UNIX_TIMESTAMP(created_at) AS waktu`;

// Kolom users.foto dipakai apa adanya oleh fitur foto profil. Aplikasi
// meminta alamat relatif seperti '/avatar/7-abc.jpg'; terima dua kemungkinan
// isi kolom: nama file saja atau path lengkapnya.
function fotoUrl(foto) {
  if (!foto) return null;
  return foto.startsWith('/') ? foto : `/avatar/${foto}`;
}

function toPesan(row, userId) {
  return {
    id: row.id,
    pengirim_id: row.pengirim_id,
    isi: row.isi,
    waktu: Number(row.waktu),
    milikku: row.pengirim_id === userId,
  };
}

// Lawan bicara harus ada dan berperan kebalikan (mahasiswa <-> dosen)
async function ambilLawan(req, res) {
  const lawanId = Number(req.params.lawanId);
  if (!Number.isInteger(lawanId) || lawanId === req.user.id) {
    res.status(400).json({ message: 'Lawan chat tidak valid' });
    return null;
  }
  const [rows] = await pool.query(
    'SELECT id, nama, role, foto FROM users WHERE id = ?',
    [lawanId]
  );
  const lawan = rows[0];
  if (!lawan) {
    res.status(404).json({ message: 'Pengguna tidak ditemukan' });
    return null;
  }
  const pasanganSah =
    (req.user.role === 'mahasiswa' && lawan.role === 'dosen') ||
    (req.user.role === 'dosen' && lawan.role === 'mahasiswa');
  if (!pasanganSah) {
    res
      .status(400)
      .json({ message: 'Chat hanya antara mahasiswa dan dosen' });
    return null;
  }
  return lawan;
}

// Mahasiswa boleh memulai chat dengan dosen mana pun (koordinasi sebelum
// memesan slot). Dosen hanya boleh menulis ke mahasiswa yang sudah pernah
// chat dengannya atau punya booking dengannya, supaya tidak bisa mengirim
// pesan ke sembarang mahasiswa.
async function bolehKirim(user, lawan) {
  if (user.role === 'mahasiswa') return true;

  const [pernahChat] = await pool.query(
    `SELECT 1 FROM pesan
     WHERE (pengirim_id = ? AND penerima_id = ?)
        OR (pengirim_id = ? AND penerima_id = ?)
     LIMIT 1`,
    [user.id, lawan.id, lawan.id, user.id]
  );
  if (pernahChat.length > 0) return true;

  const [punyaBooking] = await pool.query(
    `SELECT 1 FROM sesi
     WHERE dosen_id = ? AND mahasiswa_id = ? AND status <> 'tersedia'
     LIMIT 1`,
    [user.id, lawan.id]
  );
  return punyaBooking.length > 0;
}

// GET /chat/kontak -> siapa saja yang bisa diajak chat (lengkap dengan foto):
//  - mahasiswa: semua dosen
//  - dosen: mahasiswa bimbingannya (sesi disetujui / selesai)
// Percakapan yang sudah ada tetap muncul lewat /chat/percakapan.
router.get('/kontak', async (req, res) => {
  try {
    let rows;
    if (req.user.role === 'mahasiswa') {
      [rows] = await pool.query(
        `SELECT id, nama, role, nim_nip, foto FROM users
         WHERE role = 'dosen' ORDER BY nama`
      );
    } else {
      [rows] = await pool.query(
        `SELECT DISTINCT u.id, u.nama, u.role, u.nim_nip, u.foto
         FROM sesi s JOIN users u ON u.id = s.mahasiswa_id
         WHERE s.dosen_id = ? AND s.status IN ('disetujui', 'selesai')
         ORDER BY u.nama`,
        [req.user.id]
      );
    }
    return res.json({
      kontak: rows.map((r) => ({
        id: r.id,
        nama: r.nama,
        role: r.role,
        nim_nip: r.nim_nip,
        foto_url: fotoUrl(r.foto),
      })),
    });
  } catch (err) {
    console.error(err);
    return res.status(500).json({ message: 'Terjadi kesalahan pada server' });
  }
});

// GET /chat/percakapan -> satu baris per lawan bicara, terbaru di atas
router.get('/percakapan', async (req, res) => {
  try {
    const me = req.user.id;
    const [rows] = await pool.query(
      `SELECT t.lawan_id, u.nama, u.role, u.nim_nip, u.foto,
              p.isi, p.pengirim_id, UNIX_TIMESTAMP(p.created_at) AS waktu,
              (SELECT COUNT(*) FROM pesan x
                WHERE x.pengirim_id = t.lawan_id
                  AND x.penerima_id = ? AND x.dibaca = 0) AS belum_dibaca
       FROM (
         SELECT IF(pengirim_id = ?, penerima_id, pengirim_id) AS lawan_id,
                MAX(id) AS terakhir_id
         FROM pesan
         WHERE pengirim_id = ? OR penerima_id = ?
         GROUP BY lawan_id
       ) t
       JOIN pesan p ON p.id = t.terakhir_id
       JOIN users u ON u.id = t.lawan_id
       ORDER BY p.id DESC`,
      [me, me, me, me]
    );
    return res.json({
      percakapan: rows.map((r) => ({
        lawan_id: r.lawan_id,
        nama: r.nama,
        role: r.role,
        nim_nip: r.nim_nip,
        foto_url: fotoUrl(r.foto),
        pesan_terakhir: r.isi,
        dari_saya: r.pengirim_id === me,
        waktu: Number(r.waktu),
        belum_dibaca: Number(r.belum_dibaca),
      })),
    });
  } catch (err) {
    console.error(err);
    return res.status(500).json({ message: 'Terjadi kesalahan pada server' });
  }
});

// GET /chat/belum-dibaca -> total pesan masuk yang belum dibaca (lencana tab Chat)
router.get('/belum-dibaca', async (req, res) => {
  try {
    const [[{ n }]] = await pool.query(
      'SELECT COUNT(*) AS n FROM pesan WHERE penerima_id = ? AND dibaca = 0',
      [req.user.id]
    );
    return res.json({ jumlah: Number(n) });
  } catch (err) {
    console.error(err);
    return res.status(500).json({ message: 'Terjadi kesalahan pada server' });
  }
});

// GET /chat/:lawanId            -> 100 pesan terakhir (urut lama -> baru)
// GET /chat/:lawanId?setelah=N  -> hanya pesan dengan id > N (untuk polling)
// Membuka percakapan menandai pesan masuk dari lawan sebagai dibaca.
router.get('/:lawanId', async (req, res) => {
  try {
    const lawan = await ambilLawan(req, res);
    if (!lawan) return;

    const me = req.user.id;
    const setelah = Number(req.query.setelah) || 0;
    const pasangan = `((pengirim_id = ? AND penerima_id = ?)
                    OR (pengirim_id = ? AND penerima_id = ?))`;
    const params = [me, lawan.id, lawan.id, me];

    let rows;
    if (setelah > 0) {
      [rows] = await pool.query(
        `SELECT ${KOLOM_PESAN} FROM pesan
         WHERE ${pasangan} AND id > ? ORDER BY id ASC LIMIT ?`,
        [...params, setelah, BATAS_POLLING]
      );
    } else {
      [rows] = await pool.query(
        `SELECT ${KOLOM_PESAN} FROM pesan
         WHERE ${pasangan} ORDER BY id DESC LIMIT ?`,
        [...params, BATAS_AWAL]
      );
      rows.reverse();
    }

    await pool.query(
      `UPDATE pesan SET dibaca = 1
       WHERE pengirim_id = ? AND penerima_id = ? AND dibaca = 0`,
      [lawan.id, me]
    );

    return res.json({
      lawan: {
        id: lawan.id,
        nama: lawan.nama,
        role: lawan.role,
        foto_url: fotoUrl(lawan.foto),
      },
      boleh_kirim: await bolehKirim(req.user, lawan),
      pesan: rows.map((r) => toPesan(r, me)),
    });
  } catch (err) {
    console.error(err);
    return res.status(500).json({ message: 'Terjadi kesalahan pada server' });
  }
});

// POST /chat/:lawanId  body: { isi }
router.post('/:lawanId', async (req, res) => {
  try {
    const lawan = await ambilLawan(req, res);
    if (!lawan) return;

    const isi = String(req.body.isi ?? '').trim();
    if (!isi) {
      return res.status(400).json({ message: 'Pesan tidak boleh kosong' });
    }
    if (isi.length > MAKS_PANJANG) {
      return res
        .status(400)
        .json({ message: `Pesan maksimal ${MAKS_PANJANG} karakter` });
    }
    if (!(await bolehKirim(req.user, lawan))) {
      return res.status(403).json({
        message: 'Kamu belum bisa mengirim pesan ke mahasiswa ini',
      });
    }

    const [hasil] = await pool.query(
      'INSERT INTO pesan (pengirim_id, penerima_id, isi) VALUES (?, ?, ?)',
      [req.user.id, lawan.id, isi]
    );
    const [rows] = await pool.query(
      `SELECT ${KOLOM_PESAN} FROM pesan WHERE id = ?`,
      [hasil.insertId]
    );
    return res.status(201).json({ pesan: toPesan(rows[0], req.user.id) });
  } catch (err) {
    console.error(err);
    return res.status(500).json({ message: 'Terjadi kesalahan pada server' });
  }
});

module.exports = router;