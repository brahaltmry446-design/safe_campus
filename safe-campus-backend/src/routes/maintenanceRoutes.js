const express = require('express');
const router = express.Router();
const prisma = require('../prisma');
const { randomUUID } = require('crypto');
const { Prisma } = require('@prisma/client');
const { z } = require('zod');
const { authorizeRoles } = require('../middleware/roleMiddleware');

// ==========================================
// Helpers
// ==========================================

function routeError(status, message) {
    const error = new Error(message);
    error.status = status;
    return error;
}

function handleError(res, error, message) {
    if (error.status) {
        return res.status(error.status).json({
            message: error.message,
        });
    }

    if (error.code === 'P2034') {
        return res.status(409).json({
            message: 'Concurrent update detected. Please try again.',
        });
    }

    console.error(message, error.name);

    return res.status(500).json({ message });
}

async function getTechnicianTeam(db, employeeId) {
    const technician = await db.tECHNICIAN.findUnique({
        where: { EmployeeID: employeeId },
        select: { TeamID: true },
    });

    if (!technician) {
        throw routeError(403, 'Technician account not found');
    }

    return technician.TeamID;
}

async function verifyTaskAccess(db, user, task) {
    if (user.role === 'supervisor') return;

    if (user.role !== 'technician') {
        throw routeError(403, 'Access denied');
    }

    const teamId = await getTechnicianTeam(db, user.id);

    if (task.technician.TeamID !== teamId) {
        throw routeError(
            403,
            'Access denied to this maintenance task'
        );
    }
}

// The Flutter client sends the full list, not an append-only delta.
// Keep matching records (including their verification status and PartID),
// remove only omitted records, and create only new or changed entries.
function planConsumedPartChanges(existing, desired) {
    if (desired === undefined) {
        return { removeIds: [], create: [], count: existing.length };
    }

    const unmatched = [...existing];
    const create = [];

    for (const part of desired) {
        const index = unmatched.findIndex(
            row => row.PartName === part.partName &&
                row.Quantity === part.quantity
        );

        if (index !== -1) {
            unmatched.splice(index, 1);
        } else {
            create.push({
                PartName: part.partName,
                Quantity: part.quantity,
                VerificationStatus: 'Pending',
            });
        }
    }

    return {
        removeIds: unmatched.map(row => row.PartID),
        create,
        count: desired.length,
    };
}

const transactionOptions = {
    isolationLevel: Prisma.TransactionIsolationLevel.Serializable,
};

const taskInclude = {
    report: {
        include: {
            location: true,
            category: true,
            student: {
                select: {
                    StudentID: true,
                    FullName: true,
                },
            },
        },
    },
    technician: {
        select: {
            EmployeeID: true,
            FullName: true,
            TeamID: true,
            CompletedTasksCount: true,
            team: true,
        },
    },
    supervisor: {
        select: {
            SupervisorID: true,
            FullName: true,
        },
    },
    consumedParts: true,
    taskPhotos: true,
    inspections: true,
};

// ==========================================
// Zod Validation
// ==========================================

const idSchema = z.string().trim().min(1).max(100);

const notesSchema = z.string()
    .trim()
    .max(5000)
    .optional();

const taskIdParamsSchema = z.object({
    taskId: idSchema,
}).strict();

const listTasksSchema = z.object({
    employeeId: idSchema.optional(),
    supervisorId: idSchema.optional(),
    reportId: idSchema.optional(),
    status: z.enum([
        'Assigned',
        'In Progress',
        'Reassigned',
        'Completed',
        'Verified',
    ]).optional(),
}).strict();

const assignTaskSchema = z.object({
    reportId: idSchema,
    employeeId: idSchema,
    deadline: z.string()
        .trim()
        .min(1)
        .max(100)
        .refine(
            value => !Number.isNaN(new Date(value).getTime()),
            { message: 'Invalid deadline date format' }
        ),
    maintenanceNotes: notesSchema,
}).strict();

const quantitySchema = z.union([
    z.number().int().positive().safe(),
    z.string()
        .regex(/^[1-9]\d*$/)
        .transform(Number)
        .pipe(z.number().int().positive().safe()),
]);

const consumedPartSchema = z.object({
    partName: z.string().trim().min(1).max(200),
    quantity: quantitySchema,
}).strict();

const completeTaskSchema = z.object({
    taskStatus: z.enum([
        'In Progress',
        'Completed',
    ]).optional(),

    noPartsUsed: z.boolean().optional(),

    maintenanceNotes: notesSchema,

    consumedParts: z.array(
        consumedPartSchema
    ).max(100).optional(),

    photoUrls: z.array(
        z.string().trim().min(1).max(2048)
    ).max(20).optional(),
}).strict();

const inspectTaskSchema = z.object({
    isSiteSafe: z.boolean(),
    isFullyRepaired: z.boolean(),
    noRemainingHazards: z.boolean(),
    photosMatch: z.boolean(),
    partsVerified: z.boolean(),

    finalDecision: z.enum([
        'Approved',
        'Rejected',
    ]),

    rejectionNotes: notesSchema,
}).strict().superRefine((data, ctx) => {
    const checks = [
        data.isSiteSafe,
        data.isFullyRepaired,
        data.noRemainingHazards,
        data.photosMatch,
        data.partsVerified,
    ];

    if (
        data.finalDecision === 'Approved' &&
        !checks.every(Boolean)
    ) {
        ctx.addIssue({
            code: 'custom',
            path: ['finalDecision'],
            message: 'All inspection checks must pass before approval',
        });
    }

    if (
        data.finalDecision === 'Rejected' &&
        !data.rejectionNotes?.trim()
    ) {
        ctx.addIssue({
            code: 'custom',
            path: ['rejectionNotes'],
            message: 'Rejection notes are required',
        });
    }
});

function parseInput(schema, value) {
    const result = schema.safeParse(value);

    if (result.success) {
        return result.data;
    }

    throw routeError(
        400,
        'Invalid request data: ' +
        result.error.issues.map(issue =>
            `${issue.path.join('.') || 'request'}: ${issue.message}`
        ).join('; ')
    );
}

// ==========================================
// 1. Get Maintenance Tasks
// ==========================================

router.get(
    '/tasks',
    authorizeRoles('technician', 'supervisor'),
    async (req, res) => {
        try {
            const {
                employeeId,
                supervisorId,
                reportId,
                status,
            } = parseInput(listTasksSchema, req.query);

            const where = {};

            if (req.user.role === 'technician') {
                const teamId = await getTechnicianTeam(
                    prisma,
                    req.user.id
                );

                where.technician = {
                    TeamID: teamId,
                };
            }

            if (employeeId) {
                where.EmployeeID = employeeId;
            }

            if (
                supervisorId &&
                req.user.role === 'supervisor'
            ) {
                where.SupervisorID = supervisorId;
            }

            if (reportId) {
                where.ReportID = reportId;
            }

            if (status) {
                where.TaskStatus = status;
            }

            const tasks = await prisma.mAINTENANCE_TASK.findMany({
                where,
                include: taskInclude,
                orderBy: {
                    Deadline: 'asc',
                },
            });

            return res.status(200).json(tasks);

        } catch (error) {
            return handleError(
                res,
                error,
                'Failed to fetch maintenance tasks'
            );
        }
    }
);

// ==========================================
// 2. Assign Maintenance Task
// Supervisor Only
// ==========================================

router.post(
    '/tasks',
    authorizeRoles('supervisor'),
    async (req, res) => {
        try {
            const {
                reportId,
                employeeId,
                deadline,
                maintenanceNotes,
            } = parseInput(assignTaskSchema, req.body);

            const parsedDeadline = new Date(deadline);

            const result = await prisma.$transaction(
                async (tx) => {
                    const supervisor =
                        await tx.sUPERVISOR.findUnique({
                            where: {
                                SupervisorID: req.user.id,
                            },
                            select: {
                                SupervisorID: true,
                            },
                        });

                    if (!supervisor) {
                        throw routeError(
                            403,
                            'Supervisor account not found'
                        );
                    }

                    const technician =
                        await tx.tECHNICIAN.findUnique({
                            where: {
                                EmployeeID: employeeId,
                            },
                            select: {
                                EmployeeID: true,
                            },
                        });

                    if (!technician) {
                        throw routeError(
                            404,
                            'Technician not found'
                        );
                    }

                    const report =
                        await tx.hAZARD_REPORT.findUnique({
                            where: {
                                ReportID: reportId,
                            },
                        });

                    if (!report) {
                        throw routeError(
                            404,
                            'Hazard report not found'
                        );
                    }

                    const existingTask =
                        await tx.mAINTENANCE_TASK.findFirst({
                            where: {
                                ReportID: reportId,
                                TaskStatus: {
                                    in: [
                                        'Assigned',
                                        'In Progress',
                                        'Reassigned',
                                        'Completed',
                                    ],
                                },
                            },
                            include: taskInclude,
                        });

                    if (existingTask) {
                        return {
                            task: existingTask,
                            alreadyExists: true,
                        };
                    }

                    if (report.CurrentStatus === 'Resolved') {
                        throw routeError(
                            409,
                            'Cannot assign a task to a resolved report'
                        );
                    }

                    const createdTask =
                        await tx.mAINTENANCE_TASK.create({
                            data: {
                                TaskID: `TSK-${randomUUID()}`,
                                ReportID: reportId,
                                EmployeeID: employeeId,
                                SupervisorID: req.user.id,
                                TaskStatus: 'Assigned',
                                MaintenanceNotes:
                                    maintenanceNotes || null,
                                Deadline: parsedDeadline,
                            },
                            include: taskInclude,
                        });

                    if (report.CurrentStatus !== 'In Progress') {
                        await tx.hAZARD_REPORT.update({
                            where: {
                                ReportID: reportId,
                            },
                            data: {
                                CurrentStatus: 'In Progress',
                                statusHistory: {
                                    create: {
                                        StatusName: 'In Progress',
                                    },
                                },
                            },
                        });
                    }

                    return {
                        task: createdTask,
                        alreadyExists: false,
                    };
                },
                transactionOptions
            );

            return res
                .status(result.alreadyExists ? 200 : 201)
                .json({
                    message: result.alreadyExists
                        ? 'An active maintenance task already exists'
                        : 'Maintenance task assigned successfully',
                    task: result.task,
                });

        } catch (error) {
            return handleError(
                res,
                error,
                'Failed to assign maintenance task'
            );
        }
    }
);

// ==========================================
// 3. Update or Complete Maintenance Task
// Technician Team or Supervisor
// ==========================================

router.patch(
    '/tasks/:taskId/complete',
    authorizeRoles('technician', 'supervisor'),
    async (req, res) => {
        try {
            const { taskId } = parseInput(
                taskIdParamsSchema,
                req.params
            );

            const {
                taskStatus,
                noPartsUsed,
                maintenanceNotes,
                consumedParts,
                photoUrls,
            } = parseInput(completeTaskSchema, req.body);

            // Completion must be explicit. A draft update cannot close the task.
            const finalStatus = taskStatus || 'In Progress';
            const photos = [...new Set(photoUrls || [])];

            const updatedTask = await prisma.$transaction(
                async (tx) => {
                    const existingTask =
                        await tx.mAINTENANCE_TASK.findUnique({
                            where: {
                                TaskID: taskId,
                            },
                            include: {
                                report: true,
                                technician: {
                                    select: {
                                        TeamID: true,
                                    },
                                },
                                consumedParts: true,
                                taskPhotos: {
                                    select: { ImageURL: true },
                                },
                            },
                        });

                    if (!existingTask) {
                        throw routeError(
                            404,
                            'Maintenance task not found'
                        );
                    }

                    await verifyTaskAccess(
                        tx,
                        req.user,
                        existingTask
                    );

                    const editableStatuses = [
                        'Assigned',
                        'In Progress',
                        'Reassigned',
                    ];

                    if (
                        !editableStatuses.includes(
                            existingTask.TaskStatus
                        )
                    ) {
                        throw routeError(
                            409,
                            'This maintenance task cannot be modified'
                        );
                    }

                    const effectiveNoPartsUsed =
                        noPartsUsed ?? existingTask.NoPartsUsed;

                    const partChanges = planConsumedPartChanges(
                        existingTask.consumedParts,
                        consumedParts
                    );
                    const totalParts = partChanges.count;
                    const existingPhotoUrls = new Set(
                        existingTask.taskPhotos.map(photo => photo.ImageURL)
                    );
                    const newPhotos = photos.filter(
                        url => !existingPhotoUrls.has(url)
                    );

                    if (
                        effectiveNoPartsUsed &&
                        totalParts > 0
                    ) {
                        throw routeError(
                            400,
                            'Cannot mark no parts used when parts exist'
                        );
                    }

                    if (
                        finalStatus === 'Completed' &&
                        !effectiveNoPartsUsed &&
                        totalParts === 0
                    ) {
                        throw routeError(
                            400,
                            'Specify consumed parts or confirm no parts were used'
                        );
                    }

                    // Reconcile the submitted snapshot within the same transaction.
                    // Unchanged parts keep their IDs and verification status.
                    if (partChanges.removeIds.length > 0) {
                        await tx.cONSUMED_PART.deleteMany({
                            where: {
                                TaskID: taskId,
                                PartID: { in: partChanges.removeIds },
                            },
                        });
                    }

                    await tx.mAINTENANCE_TASK.update({
                        where: { TaskID: taskId },
                        data: {
                            TaskStatus: finalStatus,
                            NoPartsUsed: effectiveNoPartsUsed,
                            MaintenanceNotes:
                                maintenanceNotes ?? existingTask.MaintenanceNotes,
                            CompletionDate:
                                finalStatus === 'Completed' ? new Date() : null,

                            ...(partChanges.create.length > 0
                                ? {
                                    consumedParts: {
                                        create: partChanges.create,
                                    },
                                }
                                : {}),

                            ...(newPhotos.length > 0
                                ? {
                                    taskPhotos: {
                                        create: newPhotos.map(
                                            url => ({ ImageURL: url })
                                        ),
                                    },
                                }
                                : {}),
                        },
                    });

                    if (finalStatus === 'Completed') {
                        await tx.tECHNICIAN.update({
                            where: {
                                EmployeeID:
                                    existingTask.EmployeeID,
                            },
                            data: {
                                CompletedTasksCount: {
                                    increment: 1,
                                },
                            },
                        });
                    }

                    const nextReportStatus =
                        finalStatus === 'Completed'
                            ? 'Awaiting Inspection'
                            : 'In Progress';

                    if (
                        existingTask.report.CurrentStatus !==
                        nextReportStatus
                    ) {
                        await tx.hAZARD_REPORT.update({
                            where: {
                                ReportID: existingTask.ReportID,
                            },
                            data: {
                                CurrentStatus: nextReportStatus,
                                statusHistory: {
                                    create: {
                                        StatusName: nextReportStatus,
                                    },
                                },
                            },
                        });
                    }

                    // Fetch after updating the report, so the nested report status
                    // and the task status in the response agree.
                    return tx.mAINTENANCE_TASK.findUnique({
                        where: { TaskID: taskId },
                        include: taskInclude,
                    });
                },
                transactionOptions
            );

            return res.status(200).json({
                message: 'Maintenance task updated successfully',
                task: updatedTask,
            });

        } catch (error) {
            return handleError(
                res,
                error,
                'Failed to update maintenance task'
            );
        }
    }
);

// ==========================================
// 4. Inspect Completed Maintenance Task
// Supervisor Only
// ==========================================

router.post(
    '/tasks/:taskId/inspect',
    authorizeRoles('supervisor'),
    async (req, res) => {
        try {
            const { taskId } = parseInput(
                taskIdParamsSchema,
                req.params
            );

            const {
                isSiteSafe,
                isFullyRepaired,
                noRemainingHazards,
                photosMatch,
                partsVerified,
                finalDecision,
                rejectionNotes,
            } = parseInput(inspectTaskSchema, req.body);

            const isApproved =
                finalDecision === 'Approved';

            const inspection = await prisma.$transaction(
                async (tx) => {
                    const supervisor =
                        await tx.sUPERVISOR.findUnique({
                            where: {
                                SupervisorID: req.user.id,
                            },
                            select: {
                                SupervisorID: true,
                            },
                        });

                    if (!supervisor) {
                        throw routeError(
                            403,
                            'Supervisor account not found'
                        );
                    }

                    const task =
                        await tx.mAINTENANCE_TASK.findUnique({
                            where: {
                                TaskID: taskId,
                            },
                            include: {
                                report: true,
                            },
                        });

                    if (!task) {
                        throw routeError(
                            404,
                            'Maintenance task not found'
                        );
                    }

                    if (task.TaskStatus !== 'Completed') {
                        throw routeError(
                            409,
                            'Only completed tasks can be inspected'
                        );
                    }

                    const createdInspection =
                        await tx.iNSPECTION.create({
                            data: {
                                TaskID: taskId,
                                SupervisorID: req.user.id,
                                IsSiteSafe: isSiteSafe,
                                IsFullyRepaired: isFullyRepaired,
                                NoRemainingHazards:
                                    noRemainingHazards,
                                PhotosMatch: photosMatch,
                                PartsVerified: partsVerified,
                                FinalDecision: finalDecision,
                                RejectionNotes: isApproved
                                    ? null
                                    : rejectionNotes.trim(),
                            },
                        });

                    await tx.cONSUMED_PART.updateMany({
                        where: {
                            TaskID: taskId,
                        },
                        data: {
                            VerificationStatus: partsVerified
                                ? 'Verified'
                                : 'Pending',
                        },
                    });

                    const nextTaskStatus = isApproved
                        ? 'Verified'
                        : 'Reassigned';

                    const nextReportStatus = isApproved
                        ? 'Resolved'
                        : 'Reopened';

                    await tx.mAINTENANCE_TASK.update({
                        where: {
                            TaskID: taskId,
                        },
                        data: {
                            TaskStatus: nextTaskStatus,
                            ...(!isApproved
                                ? { CompletionDate: null }
                                : {}),
                        },
                    });

                    if (!isApproved) {
                        await tx.tECHNICIAN.updateMany({
                            where: {
                                EmployeeID: task.EmployeeID,
                                CompletedTasksCount: {
                                    gt: 0,
                                },
                            },
                            data: {
                                CompletedTasksCount: {
                                    decrement: 1,
                                },
                            },
                        });
                    }

                    if (
                        task.report.CurrentStatus !==
                        nextReportStatus
                    ) {
                        await tx.hAZARD_REPORT.update({
                            where: {
                                ReportID: task.ReportID,
                            },
                            data: {
                                CurrentStatus: nextReportStatus,
                                statusHistory: {
                                    create: {
                                        StatusName: nextReportStatus,
                                    },
                                },
                            },
                        });
                    }

                    return createdInspection;
                },
                transactionOptions
            );

            return res.status(201).json({
                message: 'Inspection recorded successfully',
                inspection,
            });

        } catch (error) {
            return handleError(
                res,
                error,
                'Failed to record inspection'
            );
        }
    }
);

module.exports = router;
