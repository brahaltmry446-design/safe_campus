const express = require('express');
const router = express.Router();
const prisma = require('../prisma');
const { authorizeRoles } = require('../middleware/roleMiddleware');

// 1. جلب مهام الصيانة (حسب الفني أو المشرف أو البلاغ أو الحالة)
router.get('/tasks', async (req, res) => {
  try {
    const { employeeId, supervisorId, reportId, status } = req.query;

    const where = {};
    if (employeeId) where.EmployeeID = String(employeeId);
    if (supervisorId) where.SupervisorID = String(supervisorId);
    if (reportId) where.ReportID = String(reportId);
    if (status) where.TaskStatus = String(status);

    const tasks = await prisma.mAINTENANCE_TASK.findMany({
      where,
      include: {
        report: {
          include: {
            location: true,
            category: true,
          },
        },
        technician: {
          include: { team: true },
        },
        supervisor: true,
        consumedParts: true,
        taskPhotos: true,
        inspections: true,
      },
      orderBy: { Deadline: 'asc' },
    });

    res.status(200).json(tasks);
  } catch (error) {
    console.error('Error fetching maintenance tasks:', error);
    res.status(500).json({
      message: 'Failed to fetch maintenance tasks',
      error: error.message,
    });
  }
});

// 2. إسناد مهمة صيانة جديدة من قبل المشرف لبلاغ محدد
router.post('/tasks', authorizeRoles('supervisor'), async (req, res) => {
  try {
    const { reportId, employeeId, supervisorId, deadline, maintenanceNotes } = req.body;

    if (!reportId || !employeeId || !supervisorId || !deadline) {
      return res.status(400).json({
        message: 'reportId, employeeId, supervisorId, and deadline are required',
      });
    }

    const parsedDeadline = new Date(deadline);
    if (Number.isNaN(parsedDeadline.getTime())) {
      return res.status(400).json({
        message: 'Invalid deadline date format',
      });
    }

    const taskId = `TSK-${Date.now()}`;

    const result = await prisma.$transaction(async (tx) => {
      const createdTask = await tx.mAINTENANCE_TASK.create({
        data: {
          TaskID: taskId,
          ReportID: String(reportId),
          EmployeeID: String(employeeId),
          SupervisorID: String(supervisorId),
          TaskStatus: 'Assigned',
          MaintenanceNotes: maintenanceNotes || null,
          Deadline: parsedDeadline,
        },
        include: {
          technician: true,
          supervisor: true,
          report: true,
        },
      });

      await tx.hAZARD_REPORT.update({
        where: { ReportID: String(reportId) },
        data: {
          CurrentStatus: 'In Progress',
          statusHistory: {
            create: { StatusName: 'In Progress' },
          },
        },
      });

      return createdTask;
    });

    res.status(201).json({
      message: 'Maintenance task assigned successfully',
      task: result,
    });
  } catch (error) {
    console.error('Error creating maintenance task:', error);
    res.status(500).json({
      message: 'Failed to create maintenance task',
      error: error.message,
    });
  }
});

// 3. تحديث حالة المهمة وتسجيل قطع الغيار أو إتمام التنفيذ (للفني أو المشرف)
router.patch('/tasks/:taskId/complete', authorizeRoles('technician', 'supervisor'), async (req, res) => {
  try {
    const { taskId } = req.params;
    const {
      taskStatus,
      noPartsUsed,
      maintenanceNotes,
      consumedParts,
      photoUrls,
    } = req.body;

    const finalStatus = taskStatus || 'Completed';

    const updatedTask = await prisma.$transaction(async (tx) => {
      const existingTask = await tx.mAINTENANCE_TASK.findUnique({
        where: { TaskID: String(taskId) },
      });

      if (!existingTask) {
        throw new Error('TASK_NOT_FOUND');
      }

      const task = await tx.mAINTENANCE_TASK.update({
        where: { TaskID: String(taskId) },
        data: {
          TaskStatus: finalStatus,
          NoPartsUsed: Boolean(noPartsUsed),
          MaintenanceNotes: maintenanceNotes ?? existingTask.MaintenanceNotes,
          CompletionDate: finalStatus === 'Completed' ? new Date() : existingTask.CompletionDate,
          ...(Array.isArray(consumedParts) && consumedParts.length > 0
            ? {
                consumedParts: {
                  create: consumedParts.map((part) => ({
                    PartName: part.partName,
                    Quantity: Number(part.quantity || 1),
                    VerificationStatus: part.verificationStatus || 'Pending',
                  })),
                },
              }
            : {}),
          ...(Array.isArray(photoUrls) && photoUrls.length > 0
            ? {
                taskPhotos: {
                  create: photoUrls.map((url) => ({ ImageURL: url })),
                },
              }
            : {}),
        },
        include: {
          consumedParts: true,
          taskPhotos: true,
        },
      });

      if (finalStatus === 'Completed' && existingTask.TaskStatus !== 'Completed') {
        await tx.tECHNICIAN.update({
          where: { EmployeeID: existingTask.EmployeeID },
          data: {
            CompletedTasksCount: { increment: 1 },
          },
        });

        await tx.hAZARD_REPORT.update({
          where: { ReportID: existingTask.ReportID },
          data: {
            CurrentStatus: 'Awaiting Inspection',
            statusHistory: {
              create: { StatusName: 'Awaiting Inspection' },
            },
          },
        });
      }

      return task;
    });

    res.status(200).json({
      message: 'Maintenance task updated successfully',
      task: updatedTask,
    });
  } catch (error) {
    if (error.message === 'TASK_NOT_FOUND') {
      return res.status(404).json({ message: 'Maintenance task not found' });
    }
    console.error('Error completing maintenance task:', error);
    res.status(500).json({
      message: 'Failed to update maintenance task',
      error: error.message,
    });
  }
});

// 4. تسجيل فحص ما بعد الصيانة من قبل المشرف (INSPECTION)
router.post('/tasks/:taskId/inspect', authorizeRoles('supervisor'), async (req, res) => {
  try {
    const { taskId } = req.params;
    const {
      supervisorId,
      isSiteSafe,
      isFullyRepaired,
      noRemainingHazards,
      photosMatch,
      partsVerified,
      finalDecision,
      rejectionNotes,
    } = req.body;

    if (!supervisorId || !finalDecision) {
      return res.status(400).json({
        message: 'supervisorId and finalDecision are required',
      });
    }

    const inspection = await prisma.$transaction(async (tx) => {
      const task = await tx.mAINTENANCE_TASK.findUnique({
        where: { TaskID: String(taskId) },
      });

      if (!task) {
        throw new Error('TASK_NOT_FOUND');
      }

      const createdInspection = await tx.iNSPECTION.create({
        data: {
          TaskID: String(taskId),
          SupervisorID: String(supervisorId),
          IsSiteSafe: Boolean(isSiteSafe),
          IsFullyRepaired: Boolean(isFullyRepaired),
          NoRemainingHazards: Boolean(noRemainingHazards),
          PhotosMatch: Boolean(photosMatch),
          PartsVerified: Boolean(partsVerified),
          FinalDecision: String(finalDecision),
          RejectionNotes: rejectionNotes || null,
        },
      });

      const isApproved = String(finalDecision).toLowerCase() === 'approved';
      const nextReportStatus = isApproved ? 'Resolved' : 'Reopened';
      const nextTaskStatus = isApproved ? 'Verified' : 'Reassigned';

      await tx.mAINTENANCE_TASK.update({
        where: { TaskID: String(taskId) },
        data: { TaskStatus: nextTaskStatus },
      });

      await tx.hAZARD_REPORT.update({
        where: { ReportID: task.ReportID },
        data: {
          CurrentStatus: nextReportStatus,
          statusHistory: {
            create: { StatusName: nextReportStatus },
          },
        },
      });

      return createdInspection;
    });

    res.status(201).json({
      message: 'Inspection recorded successfully',
      inspection,
    });
  } catch (error) {
    if (error.message === 'TASK_NOT_FOUND') {
      return res.status(404).json({ message: 'Maintenance task not found' });
    }
    console.error('Error creating inspection:', error);
    res.status(500).json({
      message: 'Failed to record inspection',
      error: error.message,
    });
  }
});

module.exports = router;