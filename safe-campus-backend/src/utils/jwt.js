 const jwt = require('jsonwebtoken');

 const MIN_SECRET_LENGTH = 32;

 function getSecret() {
   const secret = process.env.JWT_SECRET;

   if (!secret || secret.trim().length < MIN_SECRET_LENGTH) {
     throw new Error('JWT_SECRET is missing or too short');
   }

   return secret.trim();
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