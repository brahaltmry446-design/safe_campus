const express = require('express');
const router = express.Router();
const prisma = require('../prisma');
const { z } = require('zod');
const { rateLimit } = require('express-rate-limit');

const { comparePassword } = require('../utils/password');
const { generateToken } = require('../utils/jwt');

// Login rate limiter
const loginLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  limit: 10,
  standardHeaders: true,
  legacyHeaders: false,
  skipSuccessfulRequests: true,
  message: {
    message: 'Too many login attempts. Try again later.',
  },
});

// Login input validation
const loginSchema = z.object({
  identifier: z.string().trim().min(1).max(100),
  password: z.string().min(1).refine(
    (value) => Buffer.byteLength(value, 'utf8') <= 72,
    { message: 'Invalid password length' }
  ),
  role: z.enum([
    'student',
    'supervisor',
    'technician',
  ]).optional(),
});

// Successful login response
function loginSuccess(res, role, user) {
  const token = generateToken({
    id: user.id,
    role,
  });

  return res.status(200).json({
    message: 'Login successful',
    role,
    token,
    user,
  });
}

// Unified login
router.post('/login', loginLimiter, async (req, res) => {
  try {
    const validation = loginSchema.safeParse(req.body);

    if (!validation.success) {
      return res.status(400).json({
        message: 'Invalid login information',
      });
    }

    const { identifier, password, role } = validation.data;

    // Find student
    if (!role || role === 'student') {
      const student = await prisma.sTUDENT.findUnique({
          where: { StudentID: identifier },
          omit: { Password: false },
      });

      if (
        student &&
        await comparePassword(password, student.Password)
      ) {
        return loginSuccess(res, 'student', {
          id: student.StudentID,
          fullName: student.FullName,
          contactInfo: student.ContactInfo,
          languagePreference: student.LanguagePreference,
        });
      }
    }

    // Find supervisor
    if (!role || role === 'supervisor') {
      const supervisor = await prisma.sUPERVISOR.findUnique({
          where: { SupervisorID: identifier },
          omit: { Password: false },
      });

      if (
        supervisor &&
        await comparePassword(password, supervisor.Password)
      ) {
        return loginSuccess(res, 'supervisor', {
          id: supervisor.SupervisorID,
          fullName: supervisor.FullName,
          username: supervisor.Username,
        });
      }
    }

    // Find technician
    if (!role || role === 'technician') {
      const technician = await prisma.tECHNICIAN.findUnique({
          where: { EmployeeID: identifier },
          omit: { Password: false },
          include: { team: true },
      });

      if (
        technician &&
        await comparePassword(password, technician.Password)
      ) {
        return loginSuccess(res, 'technician', {
          id: technician.EmployeeID,
          fullName: technician.FullName,
          teamId: technician.TeamID,
          teamName: technician.team?.TeamName || null,
          completedTasksCount: technician.CompletedTasksCount,
        });
      }
    }

    return res.status(401).json({
      message: 'Invalid credentials',
    });

  } catch (error) {
    console.error('Login failed:', error.name);

    return res.status(500).json({
      message: 'Failed to process login',
    });
  }
});

module.exports = router;