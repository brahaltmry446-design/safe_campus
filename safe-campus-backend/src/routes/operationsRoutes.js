const express = require('express');
const router = express.Router();
const prisma = require('../prisma');
const { z } = require('zod');

const { authorizeRoles } = require('../middleware/roleMiddleware');


// ==========================================
// Protect All Operations Routes
// ==========================================

router.use(authorizeRoles('supervisor'));

const supervisorSelect = {
    SupervisorID: true,
    FullName: true,
};


// ==========================================
// Zod Validation Schemas
// ==========================================

const idSchema = z.string()
    .trim()
    .min(1)
    .max(100);

const textSchema = z.string()
    .trim()
    .min(1)
    .max(5000);

const statusSchema = z.enum([
    'Draft',
    'Approved',
]);

const locationIdSchema = z.coerce.number()
    .int()
    .positive()
    .max(2147483647);

const dateSchema = z.string()
    .trim()
    .min(1)
    .max(100)
    .refine(
        (value) => !Number.isNaN(new Date(value).getTime()),
        { message: 'Invalid scheduled date' }
    );


// ==========================================
// Incident Report Validation
// ==========================================

const incidentQuerySchema = z.object({
    reportId: idSchema.optional(),

    supervisorId: idSchema.optional(),

    status: statusSchema.optional(),
}).strict();


const incidentCreateSchema = z.object({
    reportId: idSchema,

    rootCause: textSchema,

    actionsTaken: textSchema,

    impactAssessment: textSchema,

    preventiveRecommendations: textSchema,

    reportStatus: statusSchema
        .optional()
        .default('Draft'),

    supervisorSignature: z.string()
        .trim()
        .min(1)
        .max(500)
        .nullable()
        .optional(),
}).strict().superRefine((data, ctx) => {

    if (
        data.reportStatus === 'Approved' &&
        !data.supervisorSignature
    ) {
        ctx.addIssue({
            code: 'custom',
            path: ['supervisorSignature'],
            message: 'Supervisor signature is required for approval',
        });
    }
});


// ==========================================
// Periodic Inspection Validation
// ==========================================

const inspectionQuerySchema = z.object({
    supervisorId: idSchema.optional(),

    locationId: locationIdSchema.optional(),

    status: z.string()
        .trim()
        .min(1)
        .max(100)
        .optional(),
}).strict();


const inspectionCreateSchema = z.object({
    locationId: locationIdSchema,

    inspectionTitle: z.string()
        .trim()
        .min(1)
        .max(200),

    frequencyType: z.string()
        .trim()
        .min(1)
        .max(100),

    scheduledDate: dateSchema,

    checklistItems: z.array(
        z.object({
            criteriaName: z.string()
                .trim()
                .min(1)
                .max(500),
        }).strict()
    ).max(200).optional().default([]),
}).strict();


// ==========================================
// Validation Helper
// ==========================================

function validate(schema, value, res) {

    const result = schema.safeParse(value);

    if (!result.success) {

        res.status(400).json({
            message: 'Invalid request data',

            errors: result.error.issues.map((issue) => ({
                field: issue.path.join('.'),
                message: issue.message,
            })),
        });

        return null;
    }

    return result.data;
}


// ==========================================
// 1. Get Incident Reports
// ==========================================

router.get('/incidents', async (req, res) => {

    try {

        const query = validate(
            incidentQuerySchema,
            req.query,
            res
        );

        if (!query) return;

        const {
            reportId,
            supervisorId,
            status,
        } = query;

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

        const incidents =
            await prisma.iNCIDENT_REPORT.findMany({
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

        console.error(
            'Error fetching incidents:',
            error.name
        );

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

        const data = validate(
            incidentCreateSchema,
            req.body,
            res
        );

        if (!data) return;

        const {
            reportId,
            rootCause,
            actionsTaken,
            impactAssessment,
            preventiveRecommendations,
            reportStatus: status,
            supervisorSignature,
        } = data;

        const supervisor =
            await prisma.sUPERVISOR.findUnique({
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

        const report =
            await prisma.hAZARD_REPORT.findUnique({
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

        const incident =
            await prisma.iNCIDENT_REPORT.create({
                data: {
                    ReportID: reportId,

                    SupervisorID: req.user.id,

                    RootCause: rootCause,

                    ActionsTaken: actionsTaken,

                    ImpactAssessment: impactAssessment,

                    PreventiveRecommendations:
                        preventiveRecommendations,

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

        console.error(
            'Error creating incident:',
            error.name
        );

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

        const query = validate(
            inspectionQuerySchema,
            req.query,
            res
        );

        if (!query) return;

        const {
            supervisorId,
            locationId,
            status,
        } = query;

        const where = {};

        if (supervisorId) {
            where.SupervisorID = String(supervisorId);
        }

        if (locationId !== undefined) {
            where.LocationID = locationId;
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

        const data = validate(
            inspectionCreateSchema,
            req.body,
            res
        );

        if (!data) return;

        const {
            locationId: parsedLocationId,
            inspectionTitle,
            frequencyType,
            scheduledDate,
            checklistItems: items,
        } = data;

        const parsedDate = new Date(scheduledDate);

        const supervisor =
            await prisma.sUPERVISOR.findUnique({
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

        const location =
            await prisma.lOCATION.findUnique({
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

                    InspectionTitle: inspectionTitle,

                    FrequencyType: frequencyType,

                    Status: 'Scheduled',

                    ScheduledDate: parsedDate,

                    ...(items.length > 0
                        ? {
                            checklistItems: {
                                create: items.map((item) => ({
                                    CriteriaName:
                                        item.criteriaName,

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