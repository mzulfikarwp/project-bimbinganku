const pool = require('../config/db');

// Catatan dan lampiran hanya boleh DITAMBAH pada sesi yang sudah disetujui / selesai
const STATUS_BOLEH_MENULIS = ['disetujui', 'selesai'];

// Cari sesi (booking) yang MILIK user ini. Baris slot ('tersedia') bukan
// booking, jadi tidak punya catatan/lampiran. Kalau bukan milik user ->
// undefined, dan endpoint membalas 404 (bukan 403) supaya keberadaan sesi
// orang lain tidak bocor.
async function cariSesiMilikku(sesiId, user) {
  const kolom = user.role === 'dosen' ? 'dosen_id' : 'mahasiswa_id';
  const [rows] = await pool.query(
    `SELECT id, status, judul, jadwal, mahasiswa_id, dosen_id FROM sesi
     WHERE id = ? AND status <> 'tersedia' AND ${kolom} = ?`,
    [sesiId, user.id]
  );
  return rows[0];
}

module.exports = { cariSesiMilikku, STATUS_BOLEH_MENULIS };