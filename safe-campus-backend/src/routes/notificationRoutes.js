const express = require('express');
const router = express.Router();
const prisma = require('../prisma');

const { authorizeRoles } = require('../middleware/roleMiddleware');


// ==========================================
// 1. Get User Notifications
// ==========================================

router.get(
    '/',
    authorizeRoles('student', 'technician', 'supervisor'),
    async (req, res) => {
        try {
            const { reportId, unreadOnly } = req.query;

            const where = {
                ReceiverID: req.user.id,
                ReceiverRole: {
                    equals: req.user.role,
                    mode: 'insensitive',
                },
            };

            if (reportId) {
                where.ReportID = String(reportId);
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
            const {
                reportId,
                receiverId,
                receiverRole,
                notificationType,
                title,
                messageContent,
            } = req.body;

            const requiredFields = [
                reportId,
                receiverId,
                receiverRole,
                title,
                messageContent,
            ];

            if (
                requiredFields.some(
                    (value) =>
                        typeof value !== 'string' ||
                        !value.trim()
                )
            ) {
                return res.status(400).json({
                    message: 'Missing or invalid notification information',
                });
            }

            const role = receiverRole.trim().toLowerCase();

            if (
                !['student', 'technician', 'supervisor']
                    .includes(role)
            ) {
                return res.status(400).json({
                    message: 'Invalid receiver role',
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
                    message: 'Report not found',
                });
            }

            let receiver;

            if (role === 'student') {
                receiver = await prisma.sTUDENT.findUnique({
                    where: {
                        StudentID: receiverId,
                    },
                    select: {
                        StudentID: true,
                    },
                });
            }

            if (role === 'technician') {
                receiver = await prisma.tECHNICIAN.findUnique({
                    where: {
                        EmployeeID: receiverId,
                    },
                    select: {
                        EmployeeID: true,
                    },
                });
            }

            if (role === 'supervisor') {
                receiver = await prisma.sUPERVISOR.findUnique({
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

            if (
                notificationType !== undefined &&
                (
                    typeof notificationType !== 'string' ||
                    !notificationType.trim()
                )
            ) {
                return res.status(400).json({
                    message: 'Invalid notification type',
                });
            }

            const notification =
                await prisma.nOTIFICATION.create({
                    data: {
                        ReportID: reportId,

                        ReceiverID: receiverId,

                        ReceiverRole: role,

                        NotificationType:
                            notificationType || 'StatusUpdate',

                        Title: title.trim(),

                        MessageContent: messageContent.trim(),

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
            const notificationId = Number(req.params.id);

            if (
                !Number.isSafeInteger(notificationId) ||
                notificationId <= 0 ||
                notificationId > 2147483647
            ) {
                return res.status(400).json({
                    message: 'Invalid notification ID',
                });
            }

            const result =
                await prisma.nOTIFICATION.updateMany({
                    where: {
                        NotificationID: notificationId,

                        ReceiverID: req.user.id,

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