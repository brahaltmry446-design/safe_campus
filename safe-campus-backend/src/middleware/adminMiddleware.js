const prisma = require("../prisma");

// Verify that the authenticated user is an admin supervisor.
async function requireAdmin(req, res, next) {
  try {
    if (!req.user || req.user.role !== "supervisor") {
      return res.status(403).json({
        message: "Admin access is restricted to supervisors",
      });
    }

    const supervisor = await prisma.sUPERVISOR.findUnique({
      where: {
        SupervisorID: req.user.id,
      },
      select: {
        AdminLevel: true,
      },
    });

    if (
      !supervisor ||
      !["admin", "super_admin"].includes(supervisor.AdminLevel)
    ) {
      return res.status(403).json({
        message: "Admin privileges are required",
      });
    }

    req.user.adminLevel = supervisor.AdminLevel;
    next();
  } catch (error) {
    console.error("Admin authorization failed:", error);

    return res.status(500).json({
      message: "Failed to verify admin permissions",
    });
  }
}

// Verify that the authenticated user is the Super Admin.
async function requireSuperAdmin(req, res, next) {
  try {
    if (!req.user || req.user.role !== "supervisor") {
      return res.status(403).json({
        message: "Super Admin access is restricted to supervisors",
      });
    }

    const supervisor = await prisma.sUPERVISOR.findUnique({
      where: {
        SupervisorID: req.user.id,
      },
      select: {
        AdminLevel: true,
      },
    });

    if (
      !supervisor ||
      supervisor.AdminLevel !== "super_admin" ||
      req.user.id !== "1015"
    ) {
      return res.status(403).json({
        message: "Super Admin privileges are required",
      });
    }

    req.user.adminLevel = supervisor.AdminLevel;
    next();
  } catch (error) {
    console.error("Super Admin authorization failed:", error);

    return res.status(500).json({
      message: "Failed to verify Super Admin permissions",
    });
  }
}

module.exports = {
  requireAdmin,
  requireSuperAdmin,
};
