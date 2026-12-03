const jwt = require('jsonwebtoken');

// Memastikan request membawa header: Authorization: Bearer <token>
function verifyToken(req, res, next) {
  const header = req.headers.authorization || '';
  const [scheme, token] = header.split(' ');

  if (scheme !== 'Bearer' || !token) {
    return res.status(401).json({ message: 'Token tidak ada' });
  }

  try {
    req.user = jwt.verify(token, process.env.JWT_SECRET); // { id, role, nama }
    next();
  } catch (err) {
    return res
      .status(401)
      .json({ message: 'Token tidak valid atau sudah kedaluwarsa' });
  }
}

// Contoh pemakaian: router.get('/x', verifyToken, requireRole('dosen'), handler)
function requireRole(...roles) {
  return (req, res, next) => {
    if (!req.user || !roles.includes(req.user.role)) {
      return res.status(403).json({ message: 'Akses ditolak' });
    }
    next();
  };
}

module.exports = { verifyToken, requireRole };