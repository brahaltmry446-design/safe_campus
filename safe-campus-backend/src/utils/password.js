const bcrypt = require('bcryptjs');

const SALT_ROUNDS = 12;

async function hashPassword(password) {
  if (
    typeof password !== 'string' ||
    password.length === 0 ||
    Buffer.byteLength(password, 'utf8') > 72
  ) {
    throw new Error('Invalid password');
  }

  return bcrypt.hash(password, SALT_ROUNDS);
}

async function comparePassword(password, hashedPassword) {
  if (
    typeof password !== 'string' ||
    typeof hashedPassword !== 'string' ||
    Buffer.byteLength(password, 'utf8') > 72
  ) {
    return false;
  }

  return bcrypt.compare(password, hashedPassword);
}

module.exports = {
  hashPassword,
  comparePassword,
};