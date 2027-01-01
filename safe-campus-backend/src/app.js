<<<<<<< HEAD
const express = require('express');
const fs = require('fs');
const path = require('path');
const cors = require('cors');
const helmet = require('helmet');
const prisma = require('./prisma');
=======
const express = require("express");
const cors = require("cors");
const helmet = require("helmet");
const prisma = require("./prisma");
>>>>>>> main

const { authenticateToken } = require("./middleware/authMiddleware");

<<<<<<< Updated upstream
const authRoutes = require("./routes/authRoutes");
const reportRoutes = require("./routes/reportRoutes");
const maintenanceRoutes = require("./routes/maintenanceRoutes");
const notificationRoutes = require("./routes/notificationRoutes");
const operationsRoutes = require("./routes/operationsRoutes");
const periodicInspectionRoutes = require("./routes/periodicInspectionRoutes");
const repairRatingRoutes = require("./routes/repairRatingRoutes");
const supervisorStatisticsRoutes = require("./routes/supervisorStatisticsRoutes");
const uploadRoutes = require("./routes/uploadRoutes");
const sosRoutes = require("./routes/sosRoutes");
const adminRoutes = require("./routes/adminRoutes");

=======
const authRoutes = require('./routes/authRoutes');
const reportRoutes = require('./routes/reportRoutes');
const maintenanceRoutes = require('./routes/maintenanceRoutes');
const notificationRoutes = require('./routes/notificationRoutes');
const operationsRoutes = require('./routes/operationsRoutes');
const sosRoutes = require('./routes/sosRoutes');
>>>>>>> Stashed changes
const app = express();
<<<<<<< HEAD

const SOS_AUDIO_DIR = path.join(process.cwd(), 'uploads', 'sos-audio');
fs.mkdirSync(SOS_AUDIO_DIR, { recursive: true });

=======
const catalogRoutes = require("./routes/catalogRoutes");
>>>>>>> main

// ==========================================
// Security Middleware
// ==========================================

// Hide Express information
app.disable("x-powered-by");

// Security HTTP headers
app.use(helmet());

// ==========================================
// CORS Configuration
// ==========================================

const allowedOrigins = (process.env.CORS_ORIGINS || "")
  .split(",")
  .map((origin) => origin.trim())
  .filter(Boolean);

app.use(
  cors({
    origin(origin, callback) {
      // Allow requests without an Origin header
      // (e.g. native Flutter apps and PowerShell)
      if (!origin) {
        return callback(null, true);
      }

      // Allow configured web origins
      if (allowedOrigins.includes(origin)) {
        return callback(null, true);
      }

      // Do not grant CORS permission
      return callback(null, false);
    },
  }),
);

// ==========================================
// JSON Body Parser
// ==========================================

app.use(
  express.json({
    limit: "2mb",
  }),
);

// ==========================================
// Protected SOS Audio Storage (Supervisor / Admin)
// ==========================================

app.use(
    '/uploads/sos-audio',
    authenticateToken,
    (req, res, next) => {
        const role = String(req.user?.role || '').toLowerCase();
        if (role !== 'supervisor' && role !== 'admin') {
            return res.status(403).json({
                message: 'Access denied: supervisor role required',
            });
        }
        return next();
    },
    express.static(SOS_AUDIO_DIR, {
        dotfiles: 'deny',
        index: false,
    })
);


// ==========================================
// Public Health Check
// ==========================================

app.get("/api/health", async (req, res) => {
  try {
    await prisma.$queryRaw`SELECT 1`;

    return res.status(200).json({
      status: "ok",
      database: "connected",
      message: "Safe Campus backend and PostgreSQL are running",
    });
  } catch (error) {
    console.error("Database health check failed:", error.name);

    return res.status(500).json({
      status: "error",
      database: "disconnected",
      message: "Database connection failed",
    });
  }
});

// ==========================================
// Public Authentication Routes
// ==========================================

// Login does not require a JWT
const push = require("./services/push");
app.use(push.watch);
app.use("/api/push", authenticateToken, push.router);

app.use("/api/auth", authRoutes);
app.use("/api", authenticateToken, catalogRoutes);

// ==========================================
// Protected Routes
// ==========================================

// Admin Dashboard
app.use("/api/admin", authenticateToken, adminRoutes);

// Reports
app.use("/api/reports", authenticateToken, reportRoutes);

// Maintenance
app.use("/api/maintenance", authenticateToken, maintenanceRoutes);

// Notifications
app.use("/api/notifications", authenticateToken, notificationRoutes);

// Operations
app.use("/api/operations", authenticateToken, operationsRoutes);
app.use(
  "/api/periodic-inspections",
  authenticateToken,
  periodicInspectionRoutes,
);
app.use("/api/repair-ratings", authenticateToken, repairRatingRoutes);
// Supervisor-only analytics; optional sections report availability separately.
app.use(
  "/api/supervisor-statistics",
  authenticateToken,
  supervisorStatisticsRoutes,
);

<<<<<<< Updated upstream
// Image Upload
app.use("/api/upload", authenticateToken, uploadRoutes);

// SOS Emergency Alerts
app.use("/api/sos", authenticateToken, sosRoutes);
=======
// Emergency SOS
app.use(
    '/api/sos',
    authenticateToken,
    sosRoutes
);

>>>>>>> Stashed changes

// ==========================================
// Route Not Found
// ==========================================

app.use((req, res) => {
  return res.status(404).json({
    message: "Route not found",
  });
});

// ==========================================
// Global Error Handler
// ==========================================

app.use((error, req, res, next) => {
  console.error("Server error:", error.name);

  if (res.headersSent) {
    return next(error);
  }

  const status = error.status === 400 ? 400 : error.status === 413 ? 413 : 500;

  return res.status(status).json({
    message:
      status === 400
        ? "Invalid request"
        : status === 413
          ? "Request is too large"
          : "Internal server error",
  });
});

<<<<<<< Updated upstream
=======

<<<<<<< HEAD
=======
>>>>>>> Stashed changes
>>>>>>> main
module.exports = app;
