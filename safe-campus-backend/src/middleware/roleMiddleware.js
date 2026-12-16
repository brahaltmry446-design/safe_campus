// التحقق من أن المستخدم يملك دوراً مسموحاً به للمسار المطلوب
function authorizeRoles(...allowedRoles) {
  return (req, res, next) => {
    const userRole = (req.headers['x-user-role'] || req.body?.role || '').toLowerCase();

    if (!userRole) {
      return res.status(401).json({
        message: 'Role is missing. Provide x-user-role header.',
      });
    }

    if (!allowedRoles.includes(userRole)) {
      return res.status(403).json({
        message: `Access denied for role: ${userRole}`,
      });
    }

    req.userRole = userRole;
    next();
  };
}

module.exports = { authorizeRoles };