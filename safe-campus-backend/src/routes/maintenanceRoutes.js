const express = require('express');
const router = express.Router();
const prisma = require('../prisma');

const { randomUUID } = require('crypto');
const { Prisma } = require('@prisma/client');
const { authorizeRoles } = require('../middleware/roleMiddleware');


// ==========================================
// Helper Functions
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

    return res.status(500).json({
        message,
    });
}

async function getTechnicianTeam(db, employeeId) {
    const technician = await db.tECHNICIAN.findUnique({
        where: {
            EmployeeID: employeeId,
        },
        select: {
            TeamID: true,
        },
    });

    if (!technician) {
        throw routeError(403, 'Technician account not found');
    }

    return technician.TeamID;
}

async function verifyTaskAccess(db, user, task) {
    if (user.role === 'supervisor') {
        return;
    }

    if (user.role !== 'technician') {
        throw routeError(403, 'Access denied');
    }

    const teamId = await getTechnicianTeam(db, user.id);

    if (task.technician.TeamID !== teamId) {
        throw routeError(403, 'Access denied to this maintenance task');
    }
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
            } = req.query;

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
                where.EmployeeID = String(employeeId);
            }

            if (
                supervisorId &&
                req.user.role === 'supervisor'
            ) {
                where.SupervisorID = String(supervisorId);
            }

            if (reportId) {
                where.ReportID = String(reportId);
            }

            if (status) {
                where.TaskStatus = String(status);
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
            } = req.body;

            if (!reportId || !employeeId || !deadline) {
                return res.status(400).json({
                    message:
                        'reportId, employeeId and deadline are required',
                });
            }

            const parsedDeadline = new Date(deadline);

            if (Number.isNaN(parsedDeadline.getTime())) {
                return res.status(400).json({
                    message: 'Invalid deadline date format',
                });
            }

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
                                EmployeeID: String(employeeId),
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
                                ReportID: String(reportId),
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
                                ReportID: String(reportId),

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

                                ReportID: String(reportId),

                                EmployeeID: String(employeeId),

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
                                ReportID: String(reportId),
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
            const { taskId } = req.params;

            const {
                taskStatus,
                noPartsUsed,
                maintenanceNotes,
                consumedParts,
                photoUrls,
            } = req.body;

            const finalStatus = taskStatus || 'Completed';

            const allowedStatuses = [
                'In Progress',
                'Completed',
            ];

            if (!allowedStatuses.includes(finalStatus)) {
                return res.status(400).json({
                    message: 'Invalid maintenance task status',
                });
            }

            if (
                noPartsUsed !== undefined &&
                typeof noPartsUsed !== 'boolean'
            ) {
                return res.status(400).json({
                    message: 'noPartsUsed must be a boolean',
                });
            }

            if (
                consumedParts !== undefined &&
                !Array.isArray(consumedParts)
            ) {
                return res.status(400).json({
                    message: 'consumedParts must be an array',
                });
            }

            if (
                photoUrls !== undefined &&
                !Array.isArray(photoUrls)
            ) {
                return res.status(400).json({
                    message: 'photoUrls must be an array',
                });
            }

            const parts = consumedParts || [];
            const photos = photoUrls || [];

            for (const part of parts) {
                if (
                    !part ||
                    typeof part.partName !== 'string' ||
                    !part.partName.trim() ||
                    !Number.isSafeInteger(Number(part.quantity)) ||
                    Number(part.quantity) <= 0
                ) {
                    return res.status(400).json({
                        message: 'Invalid spare part information',
                    });
                }
            }

            if (
                photos.some(
                    (url) =>
                        typeof url !== 'string' ||
                        !url.trim()
                )
            ) {
                return res.status(400).json({
                    message: 'Invalid photo URL',
                });
            }

            const updatedTask = await prisma.$transaction(
                async (tx) => {

                    const existingTask =
                        await tx.mAINTENANCE_TASK.findUnique({
                            where: {
                                TaskID: String(taskId),
                            },

                            include: {
                                report: true,
                                technician: {
                                    select: {
                                        TeamID: true,
                                    },
                                },
                                consumedParts: true,
                            },
                        });

                    if (!existingTask) {
                        throw routeError(
                            404,
                            'Maintenance task not found'
                        );
                    }

                    // Verify team ownership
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

                    const totalParts =
                        existingTask.consumedParts.length +
                        parts.length;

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
                            'Record used parts or confirm no parts were used'
                        );
                    }

                    const task =
                        await tx.mAINTENANCE_TASK.update({
                            where: {
                                TaskID: String(taskId),
                            },

                            data: {
                                TaskStatus: finalStatus,

                                NoPartsUsed: effectiveNoPartsUsed,

                                MaintenanceNotes:
                                    maintenanceNotes ??
                                    existingTask.MaintenanceNotes,

                                CompletionDate:
                                    finalStatus === 'Completed'
                                        ? new Date()
                                        : null,

                                ...(parts.length > 0
                                    ? {
                                        consumedParts: {
                                            create: parts.map(
                                                (part) => ({
                                                    PartName:
                                                        part.partName.trim(),

                                                    Quantity:
                                                        Number(part.quantity),

                                                    VerificationStatus:
                                                        'Pending',
                                                })
                                            ),
                                        },
                                    }
                                    : {}),

                                ...(photos.length > 0
                                    ? {
                                        taskPhotos: {
                                            create: photos.map(
                                                (url) => ({
                                                    ImageURL: url,
                                                })
                                            ),
                                        },
                                    }
                                    : {}),
                            },

                            include: taskInclude,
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

                    return task;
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
            const { taskId } = req.params;

            const {
                isSiteSafe,
                isFullyRepaired,
                noRemainingHazards,
                photosMatch,
                partsVerified,
                finalDecision,
                rejectionNotes,
            } = req.body;

            const allowedDecisions = [
                'Approved',
                'Rejected',
            ];

            if (!allowedDecisions.includes(finalDecision)) {
                return res.status(400).json({
                    message: 'Invalid inspection decision',
                });
            }

            const inspectionChecks = [
                isSiteSafe,
                isFullyRepaired,
                noRemainingHazards,
                photosMatch,
                partsVerified,
            ];

            if (
                inspectionChecks.some(
                    (value) => typeof value !== 'boolean'
                )
            ) {
                return res.status(400).json({
                    message: 'All inspection checks must be boolean',
                });
            }

            const isApproved = finalDecision === 'Approved';

            if (
                isApproved &&
                !inspectionChecks.every(
                    (value) => value === true
                )
            ) {
                return res.status(400).json({
                    message:
                        'All inspection checks must pass before approval',
                });
            }

            if (
                !isApproved &&
                (
                    typeof rejectionNotes !== 'string' ||
                    !rejectionNotes.trim()
                )
            ) {
                return res.status(400).json({
                    message: 'Rejection notes are required',
                });
            }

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
                                TaskID: String(taskId),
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
                                TaskID: String(taskId),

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

                    // Verify consumed spare parts
                    await tx.cONSUMED_PART.updateMany({
                        where: {
                            TaskID: String(taskId),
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
                            TaskID: String(taskId),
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