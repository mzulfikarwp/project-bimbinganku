const pool = require('../config/db');

const BULAN = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];

// 'YYYY-MM-DD HH:mm:ss' -> '17 Des 2026 • 14:00'
function formatJadwal(jadwal) {
  const m = /^(\d{4})-(\d{2})-(\d{2})[ T](\d{2}):(\d{2})/.exec(String(jadwal));
  if (!m) return String(jadwal);
  return `${Number(m[3])} ${BULAN[Number(m[2]) - 1]} ${m[1]} • ${m[4]}:${m[5]}`;
}

function potong(teks, maks) {
  const s = String(teks ?? '');
  return s.length > maks ? `${s.slice(0, maks - 1)}…` : s;
}

// Best effort: kalau gagal, hanya dicatat di log. Notifikasi tidak boleh
// membuat aksi utamanya (pesan slot, setujui, dll.) ikut gagal.
async function buatNotifikasi({ userId, tipe, judul, isi, sesiId = null }) {
  try {
    if (!userId) return;
    await pool.query(
      `INSERT INTO notifikasi (user_id, tipe, judul, isi, sesi_id)
       VALUES (?, ?, ?, ?, ?)`,
      [userId, tipe, potong(judul, 200), potong(isi, 300), sesiId]
    );
  } catch (err) {
    console.error('Gagal membuat notifikasi:', err.message);
  }
}

module.exports = { buatNotifikasi, formatJadwal };