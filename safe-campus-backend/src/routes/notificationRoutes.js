const express = require('express');
const router = express.Router();
const prisma = require('../prisma');

// 1. جلب إشعارات مستخدم معين (حسب ReceiverID أو الدور أو البلاغ)
router.get('/', async (req, res) => {
  try {
    const { receiverId, receiverRole, reportId, unreadOnly } = req.query;

    const where = {};
    if (receiverId) where.ReceiverID = String(receiverId);
    if (receiverRole) where.ReceiverRole = String(receiverRole);
    if (reportId) where.ReportID = String(reportId);
    if (unreadOnly === 'true') where.IsRead = false;

    const notifications = await prisma.nOTIFICATION.findMany({
      where,
      include: {
        report: {
          include: {
            location: true,
            category: true,
          },
        },
      },
      orderBy: { CreatedAt: 'desc' },
    });

    res.status(200).json(notifications);
  } catch (error) {
    console.error('Error fetching notifications:', error);
    res.status(500).json({
      message: 'Failed to fetch notifications',
      error: error.message,
    });
  }
});

// 2. إنشاء إشعار جديد مرتبط ببلاغ معين
router.post('/', async (req, res) => {
  try {
    const {
      reportId,
      receiverId,
      receiverRole,
      notificationType,
      title,
      messageContent,
    } = req.body;

    if (!reportId || !receiverId || !receiverRole || !title || !messageContent) {
      return res.status(400).json({
        message: 'reportId, receiverId, receiverRole, title, and messageContent are required',
      });
    }

    const notification = await prisma.nOTIFICATION.create({
      data: {
        ReportID: String(reportId),
        ReceiverID: String(receiverId),
        ReceiverRole: String(receiverRole),
        NotificationType: notificationType || 'StatusUpdate',
        Title: String(title),
        MessageContent: String(messageContent),
        IsRead: false,
      },
    });

    res.status(201).json({
      message: 'Notification created successfully',
      notification,
    });
  } catch (error) {
    console.error('Error creating notification:', error);
    res.status(500).json({
      message: 'Failed to create notification',
      error: error.message,
    });
  }
});

// 3. تعليم إشعار كمقروء (IsRead = true)
router.patch('/:id/read', async (req, res) => {
  try {
    const notificationId = Number(req.params.id);

    if (Number.isNaN(notificationId)) {
      return res.status(400).json({ message: 'Invalid notification ID' });
    }

    const updated = await prisma.nOTIFICATION.update({
      where: { NotificationID: notificationId },
      data: { IsRead: true },
    });

    res.status(200).json({
      message: 'Notification marked as read',
      notification: updated,
    });
  } catch (error) {
    console.error('Error updating notification:', error);
    res.status(500).json({
      message: 'Failed to mark notification as read',
      error: error.message,
    });
  }
});

module.exports = router;