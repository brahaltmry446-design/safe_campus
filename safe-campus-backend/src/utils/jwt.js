const jwt = require('jsonwebtoken');

function getSecret() {
  const secret = process.env.JWT_SECRET;

  if (!secret || secret.length < 64) {
    throw new Error('JWT_SECRET is missing or too short');
  }

  return secret;
}

function generateToken(user) {
  return jwt.sign(
    {
      id: String(user.id),
      role: user.role,
    },
    getSecret(),
    {
      algorithm: 'HS256',
      expiresIn: process.env.JWT_EXPIRES_IN || '24h',
      issuer: 'safe-campus-backend',
      audience: 'safe-campus-app',
    }
  );
}

function verifyToken(token) {
  return jwt.verify(token, getSecret(), {
    algorithms: ['HS256'],
    issuer: 'safe-campus-backend',
    audience: 'safe-campus-app',
  });
}

module.exports = {
  generateToken,
  verifyToken,
};