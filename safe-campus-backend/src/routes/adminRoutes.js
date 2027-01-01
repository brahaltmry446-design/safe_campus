const express = require("express");
const { z } = require("zod");

const prisma = require("../prisma");
const {
  requireAdmin,
  requireSuperAdmin,
} = require("../middleware/adminMiddleware");
const { hashPassword } = require("../utils/password");

const router = express.Router();

// All routes in this file require an authenticated admin supervisor.
router.use(requireAdmin);

// Allowed fields for account updates.
const studentUpdateSchema = z
  .object({
    FullName: z.string().trim().min(1).max(150).optional(),
    ContactInfo: z.string().trim().min(1).max(100).optional(),
    LanguagePreference: z.string().trim().min(1).max(30).optional(),
  })
  .strict();

const supervisorUpdateSchema = z
  .object({
    FullName: z.string().trim().min(1).max(150).optional(),
    Username: z.string().trim().min(1).max(100).optional(),
  })
  .strict();

const technicianUpdateSchema = z
  .object({
    FullName: z.string().trim().min(1).max(150).optional(),
    TeamID: z.number().int().positive().optional(),
  })
  .strict();

const passwordSchema = z
  .object({
    password: z
      .string()
      .min(8)
      .max(72)
      .refine(
        (password) => Buffer.byteLength(password, "utf8") <= 72,
        "Password must not exceed 72 bytes",
      ),
  })
  .strict();

const locationSchema = z
  .object({
    BuildingName: z.string().trim().min(1).max(150),
  })
  .strict();

// -----------------------------------------------------------------------------
// Account creation schemas
// -----------------------------------------------------------------------------

const createStudentSchema = z
  .object({
    StudentID: z.string().trim().min(1).max(50),
    FullName: z.string().trim().min(1).max(150),
    Password: z
      .string()
      .min(8)
      .max(72)
      .refine(
        (password) => Buffer.byteLength(password, "utf8") <= 72,
        "Password must not exceed 72 bytes",
      ),
    ContactInfo: z.string().trim().min(1).max(100),
    LanguagePreference: z.string().trim().min(1).max(30).default("Arabic"),
  })
  .strict();

const createSupervisorSchema = z
  .object({
    SupervisorID: z.string().trim().min(1).max(50),
    FullName: z.string().trim().min(1).max(150),
    Username: z.string().trim().min(1).max(100),
    Password: z
      .string()
      .min(8)
      .max(72)
      .refine(
        (password) => Buffer.byteLength(password, "utf8") <= 72,
        "Password must not exceed 72 bytes",
      ),
    AdminLevel: z.enum(["supervisor", "admin"]).default("supervisor"),
  })
  .strict();

const createTechnicianSchema = z
  .object({
    EmployeeID: z.string().trim().min(1).max(50),
    FullName: z.string().trim().min(1).max(150),
    Password: z
      .string()
      .min(8)
      .max(72)
      .refine(
        (password) => Buffer.byteLength(password, "utf8") <= 72,
        "Password must not exceed 72 bytes",
      ),
    TeamID: z.number().int().positive(),
  })
  .strict();

function validationError(res, error) {
  return res.status(400).json({
    message: "Invalid request data",
    errors: error.issues.map((issue) => ({
      field: issue.path.join("."),
      message: issue.message,
    })),
  });
}

function handleDatabaseError(res, error) {
  if (error.code === "P2002") {
    return res
      .status(409)
      .json({ message: "A record with this value already exists" });
  }

  if (error.code === "P2003") {
    return res
      .status(409)
      .json({ message: "This record is linked to other records" });
  }

  if (error.code === "P2025") {
    return res.status(404).json({ message: "Record not found" });
  }

  console.error("Admin route database error:", error);
  return res
    .status(500)
    .json({ message: "An unexpected server error occurred" });
}

// -----------------------------------------------------------------------------
// Dashboard overview
// -----------------------------------------------------------------------------

router.get("/overview", async (req, res) => {
  try {
    const [students, supervisors, technicians, locations] = await Promise.all([
      prisma.sTUDENT.count(),
      prisma.sUPERVISOR.count(),
      prisma.tECHNICIAN.count(),
      prisma.lOCATION.count(),
    ]);

    return res.json({
      counts: { students, supervisors, technicians, locations },
      currentAdmin: {
        id: req.user.id,
        adminLevel: req.user.adminLevel,
      },
    });
  } catch (error) {
    return handleDatabaseError(res, error);
  }
});

// -----------------------------------------------------------------------------
// Students
// -----------------------------------------------------------------------------

router.get("/students", async (req, res) => {
  try {
    const students = await prisma.sTUDENT.findMany({
      orderBy: { FullName: "asc" },
      select: {
        StudentID: true,
        FullName: true,
        ContactInfo: true,
        LanguagePreference: true,
      },
    });

    return res.json({ students });
  } catch (error) {
    return handleDatabaseError(res, error);
  }
});

router.put("/students/:id", async (req, res) => {
  const parsed = studentUpdateSchema.safeParse(req.body);

  if (!parsed.success) {
    return validationError(res, parsed.error);
  }

  if (Object.keys(parsed.data).length === 0) {
    return res.status(400).json({ message: "No update fields provided" });
  }

  try {
    const student = await prisma.sTUDENT.update({
      where: { StudentID: req.params.id },
      data: parsed.data,
      select: {
        StudentID: true,
        FullName: true,
        ContactInfo: true,
        LanguagePreference: true,
      },
    });

    return res.json({ message: "Student updated successfully", student });
  } catch (error) {
    return handleDatabaseError(res, error);
  }
});

router.patch("/students/:id/password", async (req, res) => {
  const parsed = passwordSchema.safeParse(req.body);

  if (!parsed.success) {
    return validationError(res, parsed.error);
  }

  try {
    const Password = await hashPassword(parsed.data.password);

    await prisma.sTUDENT.update({
      where: { StudentID: req.params.id },
      data: { Password },
    });

    return res.json({ message: "Student password updated successfully" });
  } catch (error) {
    return handleDatabaseError(res, error);
  }
});

// Create student account
router.post("/students", async (req, res) => {
  const parsed = createStudentSchema.safeParse(req.body);

  if (!parsed.success) {
    return validationError(res, parsed.error);
  }

  try {
    const Password = await hashPassword(parsed.data.Password);

    const student = await prisma.sTUDENT.create({
      data: {
        ...parsed.data,
        Password,
      },
      select: {
        StudentID: true,
        FullName: true,
        ContactInfo: true,
        LanguagePreference: true,
      },
    });

    return res.status(201).json({
      message: "Student created successfully",
      student,
    });
  } catch (error) {
    return handleDatabaseError(res, error);
  }
});

// Delete student account
router.delete("/students/:id", async (req, res) => {
  try {
    const student = await prisma.sTUDENT.findUnique({
      where: { StudentID: req.params.id },
      select: {
        StudentID: true,
        _count: {
          select: {
            reports: true,
          },
        },
      },
    });

    if (!student) {
      return res.status(404).json({ message: "Student not found" });
    }

    if (student._count.reports > 0) {
      return res.status(409).json({
        message:
          "Student cannot be deleted because the account is linked to hazard reports",
        linkedReports: student._count.reports,
      });
    }

    await prisma.sTUDENT.delete({
      where: { StudentID: req.params.id },
    });

    return res.json({ message: "Student deleted successfully" });
  } catch (error) {
    return handleDatabaseError(res, error);
  }
});

// -----------------------------------------------------------------------------
// Supervisors
// -----------------------------------------------------------------------------

router.get("/supervisors", async (req, res) => {
  try {
    const supervisors = await prisma.sUPERVISOR.findMany({
      orderBy: { FullName: "asc" },
      select: {
        SupervisorID: true,
        FullName: true,
        Username: true,
        AdminLevel: true,
      },
    });

    return res.json({ supervisors });
  } catch (error) {
    return handleDatabaseError(res, error);
  }
});

router.put("/supervisors/:id", async (req, res) => {
  const parsed = supervisorUpdateSchema.safeParse(req.body);

  if (!parsed.success) {
    return validationError(res, parsed.error);
  }

  if (Object.keys(parsed.data).length === 0) {
    return res.status(400).json({
      message: "No update fields provided",
    });
  }

  // Protect the Super Admin account (ID: 1015).
  if (req.params.id === "1015") {
    return res.status(403).json({
      message: "The Super Admin account cannot be modified",
    });
  }

  try {
    const supervisor = await prisma.sUPERVISOR.update({
      where: {
        SupervisorID: req.params.id,
      },
      data: parsed.data,
      select: {
        SupervisorID: true,
        FullName: true,
        Username: true,
        AdminLevel: true,
      },
    });

    return res.json({
      message: "Supervisor updated successfully",
      supervisor,
    });
  } catch (error) {
    return handleDatabaseError(res, error);
  }
});

router.patch("/supervisors/:id/password", async (req, res) => {
  const parsed = passwordSchema.safeParse(req.body);

  if (!parsed.success) {
    return validationError(res, parsed.error);
  }

  // Protect the Super Admin password (ID: 1015).
  if (req.params.id === "1015") {
    return res.status(403).json({
      message:
        "The Super Admin password cannot be changed through this endpoint",
    });
  }

  try {
    const Password = await hashPassword(parsed.data.password);

    await prisma.sUPERVISOR.update({
      where: {
        SupervisorID: req.params.id,
      },
      data: {
        Password,
      },
    });

    return res.json({
      message: "Supervisor password updated successfully",
    });
  } catch (error) {
    return handleDatabaseError(res, error);
  }
});

// Only the Super Admin can grant or revoke admin privileges.
// The Super Admin account itself cannot be modified through these endpoints.
router.patch(
  "/supervisors/:id/admin-level",
  requireSuperAdmin,
  async (req, res) => {
    const targetId = req.params.id;

    if (targetId === "1015") {
      return res.status(403).json({
        message: "The Super Admin account cannot be modified",
      });
    }

    const schema = z
      .object({
        adminLevel: z.enum(["supervisor", "admin"]),
      })
      .strict();

    const parsed = schema.safeParse(req.body);

    if (!parsed.success) {
      return validationError(res, parsed.error);
    }

    try {
      const supervisor = await prisma.sUPERVISOR.update({
        where: { SupervisorID: targetId },
        data: { AdminLevel: parsed.data.adminLevel },
        select: {
          SupervisorID: true,
          FullName: true,
          Username: true,
          AdminLevel: true,
        },
      });

      return res.json({
        message: "Supervisor admin privileges updated successfully",
        supervisor,
      });
    } catch (error) {
      return handleDatabaseError(res, error);
    }
  },
);

// Create supervisor account
router.post("/supervisors", async (req, res) => {
  const parsed = createSupervisorSchema.safeParse(req.body);

  if (!parsed.success) {
    return validationError(res, parsed.error);
  }

  // Only Super Admin can create another admin.
  if (
    parsed.data.AdminLevel === "admin" &&
    req.user.adminLevel !== "super_admin"
  ) {
    return res.status(403).json({
      message: "Only the Super Admin can create admin accounts",
    });
  }

  try {
    const Password = await hashPassword(parsed.data.Password);

    const supervisor = await prisma.sUPERVISOR.create({
      data: {
        ...parsed.data,
        Password,
      },
      select: {
        SupervisorID: true,
        FullName: true,
        Username: true,
        AdminLevel: true,
      },
    });

    return res.status(201).json({
      message: "Supervisor created successfully",
      supervisor,
    });
  } catch (error) {
    return handleDatabaseError(res, error);
  }
});

// Delete supervisor account
router.delete("/supervisors/:id", async (req, res) => {
  const supervisorId = req.params.id;

  if (supervisorId === "1015") {
    return res.status(403).json({
      message: "The Super Admin account cannot be deleted",
    });
  }

  try {
    const supervisor = await prisma.sUPERVISOR.findUnique({
      where: { SupervisorID: supervisorId },
      select: {
        SupervisorID: true,
        _count: {
          select: {
            periodicInspections: true,
            incidentReports: true,
            maintenanceTasks: true,
            inspections: true,
          },
        },
      },
    });

    if (!supervisor) {
      return res.status(404).json({
        message: "Supervisor not found",
      });
    }

    const linkedRecords = supervisor._count;
    const hasLinkedRecords = Object.values(linkedRecords).some(
      (count) => count > 0,
    );

    if (hasLinkedRecords) {
      return res.status(409).json({
        message:
          "Supervisor cannot be deleted because the account is linked to existing records",
        linkedRecords,
      });
    }

    await prisma.sUPERVISOR.delete({
      where: { SupervisorID: supervisorId },
    });

    return res.json({
      message: "Supervisor deleted successfully",
    });
  } catch (error) {
    return handleDatabaseError(res, error);
  }
});

// -----------------------------------------------------------------------------
// Technicians
// -----------------------------------------------------------------------------

router.get("/technicians", async (req, res) => {
  try {
    const technicians = await prisma.tECHNICIAN.findMany({
      orderBy: { FullName: "asc" },
      select: {
        EmployeeID: true,
        FullName: true,
        TeamID: true,
        CompletedTasksCount: true,
        team: {
          select: { TeamName: true },
        },
      },
    });

    return res.json({ technicians });
  } catch (error) {
    return handleDatabaseError(res, error);
  }
});

router.put("/technicians/:id", async (req, res) => {
  const parsed = technicianUpdateSchema.safeParse(req.body);

  if (!parsed.success) {
    return validationError(res, parsed.error);
  }

  if (Object.keys(parsed.data).length === 0) {
    return res.status(400).json({ message: "No update fields provided" });
  }

  try {
    const technician = await prisma.tECHNICIAN.update({
      where: { EmployeeID: req.params.id },
      data: parsed.data,
      select: {
        EmployeeID: true,
        FullName: true,
        TeamID: true,
        CompletedTasksCount: true,
        team: {
          select: { TeamName: true },
        },
      },
    });

    return res.json({ message: "Technician updated successfully", technician });
  } catch (error) {
    return handleDatabaseError(res, error);
  }
});

router.patch("/technicians/:id/password", async (req, res) => {
  const parsed = passwordSchema.safeParse(req.body);

  if (!parsed.success) {
    return validationError(res, parsed.error);
  }

  try {
    const Password = await hashPassword(parsed.data.password);

    await prisma.tECHNICIAN.update({
      where: { EmployeeID: req.params.id },
      data: { Password },
    });

    return res.json({ message: "Technician password updated successfully" });
  } catch (error) {
    return handleDatabaseError(res, error);
  }
});

// Create technician account
router.post("/technicians", async (req, res) => {
  const parsed = createTechnicianSchema.safeParse(req.body);

  if (!parsed.success) {
    return validationError(res, parsed.error);
  }

  try {
    const Password = await hashPassword(parsed.data.Password);

    const technician = await prisma.tECHNICIAN.create({
      data: {
        ...parsed.data,
        Password,
      },
      select: {
        EmployeeID: true,
        FullName: true,
        TeamID: true,
        CompletedTasksCount: true,
        team: {
          select: { TeamName: true },
        },
      },
    });

    return res.status(201).json({
      message: "Technician created successfully",
      technician,
    });
  } catch (error) {
    return handleDatabaseError(res, error);
  }
});

// Delete technician account
router.delete("/technicians/:id", async (req, res) => {
  try {
    const technician = await prisma.tECHNICIAN.findUnique({
      where: { EmployeeID: req.params.id },
      select: {
        EmployeeID: true,
        _count: {
          select: {
            maintenanceTasks: true,
            periodicInspections: true,
          },
        },
      },
    });

    if (!technician) {
      return res.status(404).json({
        message: "Technician not found",
      });
    }

    if (
      technician._count.maintenanceTasks > 0 ||
      technician._count.periodicInspections > 0
    ) {
      return res.status(409).json({
        message:
          "Technician cannot be deleted because the account is linked to existing tasks or inspections",
        linkedRecords: technician._count,
      });
    }

    await prisma.tECHNICIAN.delete({
      where: { EmployeeID: req.params.id },
    });

    return res.json({
      message: "Technician deleted successfully",
    });
  } catch (error) {
    return handleDatabaseError(res, error);
  }
});

// -----------------------------------------------------------------------------
// Locations
// -----------------------------------------------------------------------------

router.get("/locations", async (req, res) => {
  try {
    const locations = await prisma.lOCATION.findMany({
      orderBy: [{ BuildingName: "asc" }, { FloorLevel: "asc" }],
    });

    return res.json({ locations });
  } catch (error) {
    return handleDatabaseError(res, error);
  }
});

router.post("/locations", async (req, res) => {
  const parsed = locationSchema.safeParse(req.body);

  if (!parsed.success) {
    return validationError(res, parsed.error);
  }

  try {
    const location = await prisma.lOCATION.create({
      data: {
        BuildingName: parsed.data.BuildingName,
        FloorLevel: "",
        RoomOrDetails: "",
      },
    });

    return res.status(201).json({
      message: "Location created successfully",
      location,
    });
  } catch (error) {
    return handleDatabaseError(res, error);
  }
});

router.put("/locations/:id", async (req, res) => {
  const locationId = Number(req.params.id);

  if (!Number.isSafeInteger(locationId) || locationId <= 0) {
    return res.status(400).json({ message: "Invalid location ID" });
  }

  const parsed = locationSchema.safeParse(req.body);

  if (!parsed.success) {
    return validationError(res, parsed.error);
  }

  if (Object.keys(parsed.data).length === 0) {
    return res.status(400).json({ message: "No update fields provided" });
  }

  try {
    const location = await prisma.lOCATION.update({
      where: { LocationID: locationId },
      data: parsed.data,
    });

    return res.json({ message: "Location updated successfully", location });
  } catch (error) {
    return handleDatabaseError(res, error);
  }
});

router.delete("/locations/:id", async (req, res) => {
  const locationId = Number(req.params.id);

  if (!Number.isSafeInteger(locationId) || locationId <= 0) {
    return res.status(400).json({ message: "Invalid location ID" });
  }

  try {
    const [reportCount, inspectionCount] = await Promise.all([
      prisma.hAZARD_REPORT.count({ where: { LocationID: locationId } }),
      prisma.pERIODIC_INSPECTION.count({ where: { LocationID: locationId } }),
    ]);

    if (reportCount > 0 || inspectionCount > 0) {
      return res.status(409).json({
        message:
          "Location cannot be deleted because it is linked to existing reports or inspections",
        linkedRecords: {
          reports: reportCount,
          periodicInspections: inspectionCount,
        },
      });
    }

    await prisma.lOCATION.delete({
      where: { LocationID: locationId },
    });

    return res.json({ message: "Location deleted successfully" });
  } catch (error) {
    return handleDatabaseError(res, error);
  }
});

// -----------------------------------------------------------------------------
// Maintenance teams (read-only for team selection)
// -----------------------------------------------------------------------------

router.get("/maintenance-teams", async (req, res) => {
  try {
    const teams = await prisma.mAINTENANCE_TEAM.findMany({
      orderBy: { TeamName: "asc" },
      select: {
        TeamID: true,
        TeamName: true,
      },
    });

    return res.json({ teams });
  } catch (error) {
    return handleDatabaseError(res, error);
  }
});

const maintenanceTeamSchema = z
  .object({
    TeamName: z.string().trim().min(1).max(100),
  })
  .strict();

// Create maintenance team
router.post("/maintenance-teams", async (req, res) => {
  const parsed = maintenanceTeamSchema.safeParse(req.body);

  if (!parsed.success) {
    return validationError(res, parsed.error);
  }

  try {
    const team = await prisma.mAINTENANCE_TEAM.create({
      data: {
        TeamName: parsed.data.TeamName,
      },
      select: {
        TeamID: true,
        TeamName: true,
      },
    });

    return res.status(201).json({ team });
  } catch (error) {
    return handleDatabaseError(res, error);
  }
});

// Update maintenance team
router.put("/maintenance-teams/:id", async (req, res) => {
  const teamId = Number(req.params.id);

  if (!Number.isSafeInteger(teamId) || teamId <= 0) {
    return res.status(400).json({
      error: "Invalid maintenance team ID",
    });
  }

  const parsed = maintenanceTeamSchema.safeParse(req.body);

  if (!parsed.success) {
    return validationError(res, parsed.error);
  }

  try {
    const team = await prisma.mAINTENANCE_TEAM.update({
      where: {
        TeamID: teamId,
      },
      data: {
        TeamName: parsed.data.TeamName,
      },
      select: {
        TeamID: true,
        TeamName: true,
      },
    });

    return res.json({ team });
  } catch (error) {
    return handleDatabaseError(res, error);
  }
});

// Delete maintenance team
router.delete("/maintenance-teams/:id", async (req, res) => {
  const teamId = Number(req.params.id);

  if (!Number.isSafeInteger(teamId) || teamId <= 0) {
    return res.status(400).json({
      error: "Invalid maintenance team ID",
    });
  }

  try {
    const team = await prisma.mAINTENANCE_TEAM.findUnique({
      where: {
        TeamID: teamId,
      },
      select: {
        TeamID: true,
        _count: {
          select: {
            technicians: true,
            periodicInspections: true,
          },
        },
      },
    });

    if (!team) {
      return res.status(404).json({
        error: "Maintenance team not found",
      });
    }

    if (team._count.technicians > 0 || team._count.periodicInspections > 0) {
      return res.status(409).json({
        error:
          "Cannot delete a maintenance team assigned to technicians or periodic inspections.",
      });
    }

    await prisma.mAINTENANCE_TEAM.delete({
      where: {
        TeamID: teamId,
      },
    });

    return res.json({
      message: "Maintenance team deleted successfully",
    });
  } catch (error) {
    return handleDatabaseError(res, error);
  }
});

module.exports = router;
