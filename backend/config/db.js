const mysql = require('mysql2/promise');

// Pool = kumpulan koneksi yang dipakai ulang, lebih efisien daripada
// membuka koneksi baru di setiap request.
const pool = mysql.createPool({
  host: process.env.DB_HOST,
  user: process.env.DB_USER,
  password: process.env.DB_PASS,
  database: process.env.DB_NAME,
  waitForConnections: true,
  connectionLimit: 10,
  // DATETIME dikembalikan sebagai string 'YYYY-MM-DD HH:mm:ss',
  // bukan objek Date, supaya jadwal tidak bergeser karena zona waktu.
  dateStrings: true,
});

module.exports = pool;