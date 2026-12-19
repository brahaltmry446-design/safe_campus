function authorizeRoles(...allowedRoles) {
    return (req, res, next) => {

        if (!req.user || !req.user.role) {
            return res.status(401).json({
                message: 'Authentication required'
            });
        }

        if (!allowedRoles.includes(req.user.role)) {
            return res.status(403).json({
                message: 'Access denied'
            });
        }

        req.userRole = req.user.role;

        next();
    };
}

module.exports = { authorizeRoles };