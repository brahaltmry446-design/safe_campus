const { verifyToken } = require('../utils/jwt');

function authenticateToken(req, res, next) {
  const authorization = req.headers.authorization;

  if (!authorization) {
    return res.status(401).json({
      message: 'Authentication token is required',
    });
  }

  const match = authorization.match(/^Bearer\s+(\S+)$/i);

  if (!match) {
    return res.status(401).json({
      message: 'Invalid authorization format',
    });
  }

  try {
    const decoded = verifyToken(match[1]);

    if (
      typeof decoded.id !== 'string' ||
      !decoded.id ||
      !['student', 'technician', 'supervisor'].includes(decoded.role)
    ) {
      return res.status(401).json({
        message: 'Invalid token payload',
      });
    }

    req.user = {
      id: decoded.id,
      role: decoded.role,
    };

    next();
  } catch (error) {
    if (error.name === 'TokenExpiredError') {
      return res.status(401).json({
        message: 'Token has expired',
      });
    }

    return res.status(401).json({
      message: 'Invalid authentication token',
    });
  }
}

module.exports = {
  authenticateToken,
};