const express = require('express');
const router = express.Router();
const prisma = require('../prisma');
const { authorizeRoles } = require('../middleware/roleMiddleware');

// --- تقارير الحوادث (INCIDENT_REPORT) ---

// جلب تقارير الحوادث
router.get('/incidents', async (req, res) => {
  try {
    const { reportId, supervisorId, status } = req.query;

    const where = {};
    if (reportId) where.ReportID = String(reportId);
    if (supervisorId) where.SupervisorID = String(supervisorId);
    if (status) where.ReportStatus = String(status);

    const incidents = await prisma.iNCIDENT_REPORT.findMany({
      where,
      include: {
        report: {
          include: {
            location: true,
            category: true,
          },
        },
        supervisor: true,
      },
      orderBy: { IncidentReportID: 'desc' },
    });

    res.status(200).json(incidents);
  } catch (error) {
    console.error('Error fetching incident reports:', error);
    res.status(500).json({
      message: 'Failed to fetch incident reports',
      error: error.message,
    });
  }
});

// إنشاء تقرير حادث جديد من قبل المشرف
router.post('/incidents', authorizeRoles('supervisor'), async (req, res) => {
  try {
    const {
      reportId,
      supervisorId,
      rootCause,
      actionsTaken,
      impactAssessment,
      preventiveRecommendations,
      reportStatus,
      supervisorSignature,
    } = req.body;

    if (
      !reportId ||
      !supervisorId ||
      !rootCause ||
      !actionsTaken ||
      !impactAssessment ||
      !preventiveRecommendations
    ) {
      return res.status(400).json({
        message:
          'reportId, supervisorId, rootCause, actionsTaken, impactAssessment, and preventiveRecommendations are required',
      });
    }

    const incident = await prisma.iNCIDENT_REPORT.create({
      data: {
        ReportID: String(reportId),
        SupervisorID: String(supervisorId),
        RootCause: String(rootCause),
        ActionsTaken: String(actionsTaken),
        ImpactAssessment: String(impactAssessment),
        PreventiveRecommendations: String(preventiveRecommendations),
        ReportStatus: reportStatus || 'Draft',
        SupervisorSignature: supervisorSignature || null,
        ApprovedAt: reportStatus === 'Approved' ? new Date() : null,
      },
    });

    res.status(201).json({
      message: 'Incident report created successfully',
      incident,
    });
  } catch (error) {
    console.error('Error creating incident report:', error);
    res.status(500).json({
      message: 'Failed to create incident report',
      error: error.message,
    });
  }
});

// --- الفحص الدوري (PERIODIC_INSPECTION) ---

// جلب الفحوصات الدورية مع بنود القائمة
router.get('/periodic-inspections', async (req, res) => {
  try {
    const { supervisorId, locationId, status } = req.query;

    const where = {};
    if (supervisorId) where.SupervisorID = String(supervisorId);
    if (locationId) where.LocationID = Number(locationId);
    if (status) where.Status = String(status);

    const inspections = await prisma.pERIODIC_INSPECTION.findMany({
      where,
      include: {
        supervisor: true,
        location: true,
        checklistItems: true,
      },
      orderBy: { ScheduledDate: 'asc' },
    });

    res.status(200).json(inspections);
  } catch (error) {
    console.error('Error fetching periodic inspections:', error);
    res.status(500).json({
      message: 'Failed to fetch periodic inspections',
      error: error.message,
    });
  }
});

// جدولة فحص دوري جديد مع بنود الفحص
router.post('/periodic-inspections', authorizeRoles('supervisor'), async (req, res) => {
  try {
    const {
      supervisorId,
      locationId,
      inspectionTitle,
      frequencyType,
      scheduledDate,
      checklistItems,
    } = req.body;

    if (!supervisorId || !locationId || !inspectionTitle || !frequencyType || !scheduledDate) {
      return res.status(400).json({
        message:
          'supervisorId, locationId, inspectionTitle, frequencyType, and scheduledDate are required',
      });
    }

    const parsedDate = new Date(scheduledDate);
    if (Number.isNaN(parsedDate.getTime())) {
      return res.status(400).json({ message: 'Invalid scheduledDate format' });
    }

    const inspection = await prisma.pERIODIC_INSPECTION.create({
      data: {
        SupervisorID: String(supervisorId),
        LocationID: Number(locationId),
        InspectionTitle: String(inspectionTitle),
        FrequencyType: String(frequencyType),
        Status: 'Scheduled',
        ScheduledDate: parsedDate,
        ...(Array.isArray(checklistItems) && checklistItems.length > 0
          ? {
              checklistItems: {
                create: checklistItems.map((item) => ({
                  CriteriaName: item.criteriaName,
                  CheckResult: item.checkResult || 'Pending',
                  ConvertedToReport: false,
                })),
              },
            }
          : {}),
      },
      include: {
        checklistItems: true,
        location: true,
      },
    });

    res.status(201).json({
      message: 'Periodic inspection created successfully',
      inspection,
    });
  } catch (error) {
    console.error('Error creating periodic inspection:', error);
    res.status(500).json({
      message: 'Failed to create periodic inspection',
      error: error.message,
    });
  }
});

module.exports = router;