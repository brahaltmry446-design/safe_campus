const express = require('express');
const router = express.Router();
const prisma = require('../prisma');
const { z } = require('zod');

const { authorizeRoles } = require('../middleware/roleMiddleware');


// ==========================================
// Zod Validation
// ==========================================

const idSchema = z.string()
    .trim()
    .min(1)
    .max(100);

const getNotificationsSchema = z.object({
    reportId: idSchema.optional(),
    receiverId: idSchema.optional(),
    unreadOnly: z.enum([
        'true',
        'false',
    ]).optional(),
}).strict();

const createNotificationSchema = z.object({
    reportId: idSchema,

    receiverId: idSchema,

    receiverRole: z.string()
        .trim()
        .toLowerCase()
        .pipe(
            z.enum([
                'student',
                'technician',
                'supervisor',
            ])
        ),

    notificationType: z.string()
        .trim()
        .min(1)
        .max(100)
        .optional(),

    title: z.string()
        .trim()
        .min(1)
        .max(200),

    messageContent: z.string()
        .trim()
        .min(1)
        .max(5000),
}).strict();

const notificationIdSchema = z.object({
    id: z.coerce.number()
        .int()
        .positive()
        .max(2147483647),
}).strict();


function validate(schema, data, res) {
    const result = schema.safeParse(data);

    if (!result.success) {
        res.status(400).json({
            message: 'Invalid request data',

            errors: result.error.issues.map(
                (issue) => ({
                    field: issue.path.join('.'),
                    message: issue.message,
                })
            ),
        });

        return null;
    }

    return result.data;
}


// ==========================================
// 1. Get User Notifications
// ==========================================

router.get(
    '/',
    authorizeRoles('student', 'technician', 'supervisor'),
    async (req, res) => {
        try {
            const query = validate(
                getNotificationsSchema,
                req.query,
                res
            );

            if (!query) {
                return;
            }

            const { reportId, unreadOnly } = query;

            const where = {
                ReceiverID: req.user.role === 'supervisor'
                    ? { in: [req.user.id, 'SUPERVISOR'] }
                    : req.user.id,

                ReceiverRole: {
                    equals: req.user.role,
                    mode: 'insensitive',
                },
            };

            if (reportId) {
                where.ReportID = reportId;
            }

            if (unreadOnly === 'true') {
                where.IsRead = false;
            }

            const notifications =
                await prisma.nOTIFICATION.findMany({
                    where,

                    include: {
                        report: {
                            select: {
                                ReportID: true,
                                CurrentStatus: true,
                                location: true,
                                category: true,
                            },
                        },
                    },

                    orderBy: {
                        CreatedAt: 'desc',
                    },
                });

            return res.status(200).json(notifications);

        } catch (error) {
            console.error(
                'Error fetching notifications:',
                error.name
            );

            return res.status(500).json({
                message: 'Failed to fetch notifications',
            });
        }
    }
);


// ==========================================
// 2. Create Notification
// Supervisor Only
// ==========================================

router.post(
    '/',
    authorizeRoles('supervisor'),
    async (req, res) => {
        try {
            const data = validate(
                createNotificationSchema,
                req.body,
                res
            );

            if (!data) {
                return;
            }

            const {
                reportId,
                receiverId,
                receiverRole,
                notificationType,
                title,
                messageContent,
            } = data;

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
                    message: 'Report not found',
                });
            }

            let receiver;

            if (receiverRole === 'student') {
                receiver =
                    await prisma.sTUDENT.findUnique({
                        where: {
                            StudentID: receiverId,
                        },

                        select: {
                            StudentID: true,
                        },
                    });
            }

            if (receiverRole === 'technician') {
                receiver =
                    await prisma.tECHNICIAN.findUnique({
                        where: {
                            EmployeeID: receiverId,
                        },

                        select: {
                            EmployeeID: true,
                        },
                    });
            }

            if (receiverRole === 'supervisor') {
                receiver =
                    await prisma.sUPERVISOR.findUnique({
                        where: {
                            SupervisorID: receiverId,
                        },

                        select: {
                            SupervisorID: true,
                        },
                    });
            }

            if (!receiver) {
                return res.status(404).json({
                    message: 'Notification receiver not found',
                });
            }

            const notification =
                await prisma.nOTIFICATION.create({
                    data: {
                        ReportID: reportId,

                        ReceiverID: receiverId,

                        ReceiverRole: receiverRole,

                        NotificationType:
                            notificationType || 'StatusUpdate',

                        Title: title,

                        MessageContent: messageContent,

                        IsRead: false,
                    },
                });

            return res.status(201).json({
                message: 'Notification created successfully',
                notification,
            });

        } catch (error) {
            console.error(
                'Error creating notification:',
                error.name
            );

            return res.status(500).json({
                message: 'Failed to create notification',
            });
        }
    }
);


// ==========================================
// 3. Mark Notification as Read
// ==========================================

router.patch(
    '/:id/read',
    authorizeRoles('student', 'technician', 'supervisor'),
    async (req, res) => {
        try {
            const params = validate(
                notificationIdSchema,
                req.params,
                res
            );

            if (!params) {
                return;
            }

            const notificationId = params.id;

            const result =
                await prisma.nOTIFICATION.updateMany({
                    where: {
                        NotificationID: notificationId,

                        // قراءة SOS تعني تأكيد استلامه، ولها مسارها الخاص.
                        OR: [
                            { ReceiverID: req.user.id },
                            ...(req.user.role === 'supervisor'
                                ? [{ ReceiverID: 'SUPERVISOR', NotificationType: { not: 'SOS' } }]
                                : []),
                        ],

                        ReceiverRole: {
                            equals: req.user.role,
                            mode: 'insensitive',
                        },
                    },

                    data: {
                        IsRead: true,
                    },
                });

            if (result.count === 0) {
                return res.status(404).json({
                    message: 'Notification not found',
                });
            }

            return res.status(200).json({
                message: 'Notification marked as read',
            });

        } catch (error) {
            console.error(
                'Error updating notification:',
                error.name
            );

            return res.status(500).json({
                message: 'Failed to update notification',
            });
        }
    }
);

module.exports = router;