const express = require('express');
const router = express.Router();
const prisma = require('../prisma');

// 1. تسجيل دخول موحد لجميع الأدوار (student / supervisor / technician)
router.post('/login', async (req, res) => {
  try {
    const { identifier, password, role } = req.body;

    if (!identifier || !password) {
      return res.status(400).json({
        message: 'Identifier and password are required',
      });
    }

    // إذا تم تحديد الدور مسبقاً من التطبيق نبحث فيه مباشرة، وإلا نبحث في الأدوار الثلاثة
    if (!role || role === 'student') {
      const student = await prisma.sTUDENT.findUnique({
        where: { StudentID: String(identifier) },
      });

      if (student && student.Password === password) {
        return res.status(200).json({
          message: 'Login successful',
          role: 'student',
          user: {
            id: student.StudentID,
            fullName: student.FullName,
            contactInfo: student.ContactInfo,
            languagePreference: student.LanguagePreference,
          },
        });
      }
    }

    if (!role || role === 'supervisor') {
      const supervisor = await prisma.sUPERVISOR.findFirst({
        where: {
          OR: [
            { Username: String(identifier) },
            { SupervisorID: String(identifier) },
          ],
        },
      });

      if (supervisor && supervisor.Password === password) {
        return res.status(200).json({
          message: 'Login successful',
          role: 'supervisor',
          user: {
            id: supervisor.SupervisorID,
            username: supervisor.Username,
            fullName: supervisor.FullName,
          },
        });
      }
    }

    if (!role || role === 'technician') {
      const technician = await prisma.tECHNICIAN.findUnique({
        where: { EmployeeID: String(identifier) },
        include: { team: true },
      });

      if (technician && technician.Password === password) {
        return res.status(200).json({
          message: 'Login successful',
          role: 'technician',
          user: {
            id: technician.EmployeeID,
            fullName: technician.FullName,
            teamId: technician.TeamID,
            teamName: technician.team?.TeamName || null,
            completedTasksCount: technician.CompletedTasksCount,
          },
        });
      }
    }

    return res.status(401).json({
      message: 'Invalid credentials',
    });
  } catch (error) {
    console.error('Login error:', error);
    res.status(500).json({
      message: 'Failed to process login',
      error: error.message,
    });
  }
});

// 2. تسجيل حساب طالب جديد (اختياري لشاشة التسجيل)
router.post('/register-student', async (req, res) => {
  try {
    const { studentId, fullName, password, contactInfo, languagePreference } = req.body;

    if (!studentId || !fullName || !password || !contactInfo) {
      return res.status(400).json({
        message: 'studentId, fullName, password, and contactInfo are required',
      });
    }

    const existing = await prisma.sTUDENT.findUnique({
      where: { StudentID: String(studentId) },
    });

    if (existing) {
      return res.status(409).json({
        message: 'Student ID already exists',
      });
    }

    const newStudent = await prisma.sTUDENT.create({
      data: {
        StudentID: String(studentId),
        FullName: fullName,
        Password: password,
        ContactInfo: contactInfo,
        LanguagePreference: languagePreference || 'Arabic',
      },
    });

    res.status(201).json({
      message: 'Student registered successfully',
      role: 'student',
      user: {
        id: newStudent.StudentID,
        fullName: newStudent.FullName,
        contactInfo: newStudent.ContactInfo,
        languagePreference: newStudent.LanguagePreference,
      },
    });
  } catch (error) {
    console.error('Register student error:', error);
    res.status(500).json({
      message: 'Failed to register student',
      error: error.message,
    });
  }
});

module.exports = router;