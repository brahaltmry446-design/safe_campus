const express = require('express');
const router = express.Router();
const prisma = require('../prisma');

const { authorizeRoles } = require('../middleware/roleMiddleware');


// ==========================================
// Protect All Operations Routes
// ==========================================

router.use(authorizeRoles('supervisor'));

const supervisorSelect = {
    SupervisorID: true,
    FullName: true,
};

function validText(value) {
    return typeof value === 'string' &&
        value.trim().length > 0;
}


// ==========================================
// 1. Get Incident Reports
// ==========================================

router.get('/incidents', async (req, res) => {
    try {
        const {
            reportId,
            supervisorId,
            status,
        } = req.query;

        const where = {};

        if (reportId) {
            where.ReportID = String(reportId);
        }

        if (supervisorId) {
            where.SupervisorID = String(supervisorId);
        }

        if (status) {
            where.ReportStatus = String(status);
        }

        const incidents = await prisma.iNCIDENT_REPORT.findMany({
            where,

            include: {
                report: {
                    include: {
                        location: true,
                        category: true,
                    },
                },

                supervisor: {
                    select: supervisorSelect,
                },
            },

            orderBy: {
                IncidentReportID: 'desc',
            },
        });

        return res.status(200).json(incidents);

    } catch (error) {
        console.error('Error fetching incidents:', error.name);

        return res.status(500).json({
            message: 'Failed to fetch incident reports',
        });
    }
});


// ==========================================
// 2. Create Incident Report
// ==========================================

router.post('/incidents', async (req, res) => {
    try {
        const {
            reportId,
            rootCause,
            actionsTaken,
            impactAssessment,
            preventiveRecommendations,
            reportStatus,
            supervisorSignature,
        } = req.body;

        const requiredFields = [
            reportId,
            rootCause,
            actionsTaken,
            impactAssessment,
            preventiveRecommendations,
        ];

        if (!requiredFields.every(validText)) {
            return res.status(400).json({
                message: 'Missing or invalid incident information',
            });
        }

        const status = reportStatus || 'Draft';

        if (!['Draft', 'Approved'].includes(status)) {
            return res.status(400).json({
                message: 'Invalid incident report status',
            });
        }

        if (
            supervisorSignature != null &&
            !validText(supervisorSignature)
        ) {
            return res.status(400).json({
                message: 'Invalid supervisor signature',
            });
        }

        if (
            status === 'Approved' &&
            !validText(supervisorSignature)
        ) {
            return res.status(400).json({
                message: 'Supervisor signature is required for approval',
            });
        }

        const supervisor = await prisma.sUPERVISOR.findUnique({
            where: {
                SupervisorID: req.user.id,
            },

            select: supervisorSelect,
        });

        if (!supervisor) {
            return res.status(403).json({
                message: 'Supervisor account not found',
            });
        }

        const report = await prisma.hAZARD_REPORT.findUnique({
            where: {
                ReportID: reportId,
            },

            select: {
                ReportID: true,
            },
        });

        if (!report) {
            return res.status(404).json({
                message: 'Hazard report not found',
            });
        }

        const incident = await prisma.iNCIDENT_REPORT.create({
            data: {
                ReportID: reportId,

                SupervisorID: req.user.id,

                RootCause: rootCause.trim(),

                ActionsTaken: actionsTaken.trim(),

                ImpactAssessment: impactAssessment.trim(),

                PreventiveRecommendations:
                    preventiveRecommendations.trim(),

                ReportStatus: status,

                SupervisorSignature:
                    supervisorSignature || null,

                ApprovedAt:
                    status === 'Approved'
                        ? new Date()
                        : null,
            },

            include: {
                supervisor: {
                    select: supervisorSelect,
                },

                report: {
                    include: {
                        location: true,
                        category: true,
                    },
                },
            },
        });

        return res.status(201).json({
            message: 'Incident report created successfully',
            incident,
        });

    } catch (error) {
        console.error('Error creating incident:', error.name);

        return res.status(500).json({
            message: 'Failed to create incident report',
        });
    }
});


// ==========================================
// 3. Get Periodic Inspections
// ==========================================

router.get('/periodic-inspections', async (req, res) => {
    try {
        const {
            supervisorId,
            locationId,
            status,
        } = req.query;

        const where = {};

        if (supervisorId) {
            where.SupervisorID = String(supervisorId);
        }

        if (locationId !== undefined) {
            const id = Number(locationId);

            if (
                !Number.isSafeInteger(id) ||
                id <= 0 ||
                id > 2147483647
            ) {
                return res.status(400).json({
                    message: 'Invalid location ID',
                });
            }

            where.LocationID = id;
        }

        if (status) {
            where.Status = String(status);
        }

        const inspections =
            await prisma.pERIODIC_INSPECTION.findMany({
                where,

                include: {
                    supervisor: {
                        select: supervisorSelect,
                    },

                    location: true,

                    checklistItems: true,
                },

                orderBy: {
                    ScheduledDate: 'asc',
                },
            });

        return res.status(200).json(inspections);

    } catch (error) {
        console.error(
            'Error fetching periodic inspections:',
            error.name
        );

        return res.status(500).json({
            message: 'Failed to fetch periodic inspections',
        });
    }
});


// ==========================================
// 4. Create Periodic Inspection
// ==========================================

router.post('/periodic-inspections', async (req, res) => {
    try {
        const {
            locationId,
            inspectionTitle,
            frequencyType,
            scheduledDate,
            checklistItems,
        } = req.body;

        const requiredFields = [
            inspectionTitle,
            frequencyType,
            scheduledDate,
        ];

        if (!requiredFields.every(validText)) {
            return res.status(400).json({
                message: 'Missing or invalid inspection information',
            });
        }

        const parsedLocationId = Number(locationId);

        if (
            !Number.isSafeInteger(parsedLocationId) ||
            parsedLocationId <= 0 ||
            parsedLocationId > 2147483647
        ) {
            return res.status(400).json({
                message: 'Invalid location ID',
            });
        }

        const parsedDate = new Date(scheduledDate);

        if (Number.isNaN(parsedDate.getTime())) {
            return res.status(400).json({
                message: 'Invalid scheduled date',
            });
        }

        if (
            checklistItems !== undefined &&
            !Array.isArray(checklistItems)
        ) {
            return res.status(400).json({
                message: 'checklistItems must be an array',
            });
        }

        const items = checklistItems || [];

        for (const item of items) {
            if (!item || !validText(item.criteriaName)) {
                return res.status(400).json({
                    message: 'Invalid checklist item',
                });
            }
        }

        const supervisor = await prisma.sUPERVISOR.findUnique({
            where: {
                SupervisorID: req.user.id,
            },

            select: supervisorSelect,
        });

        if (!supervisor) {
            return res.status(403).json({
                message: 'Supervisor account not found',
            });
        }

        const location = await prisma.lOCATION.findUnique({
            where: {
                LocationID: parsedLocationId,
            },
        });

        if (!location) {
            return res.status(404).json({
                message: 'Location not found',
            });
        }

        const inspection =
            await prisma.pERIODIC_INSPECTION.create({
                data: {
                    SupervisorID: req.user.id,

                    LocationID: parsedLocationId,

                    InspectionTitle: inspectionTitle.trim(),

                    FrequencyType: frequencyType.trim(),

                    Status: 'Scheduled',

                    ScheduledDate: parsedDate,

                    ...(items.length > 0
                        ? {
                            checklistItems: {
                                create: items.map((item) => ({
                                    CriteriaName:
                                        item.criteriaName.trim(),

                                    CheckResult: 'Pending',

                                    ConvertedToReport: false,
                                })),
                            },
                        }
                        : {}),
                },

                include: {
                    supervisor: {
                        select: supervisorSelect,
                    },

                    location: true,

                    checklistItems: true,
                },
            });

        return res.status(201).json({
            message: 'Periodic inspection created successfully',
            inspection,
        });

    } catch (error) {
        console.error(
            'Error creating periodic inspection:',
            error.name
        );

        return res.status(500).json({
            message: 'Failed to create periodic inspection',
        });
    }
});

module.exports = router;