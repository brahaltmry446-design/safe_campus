const express = require('express');
const crypto = require('crypto');
const router = express.Router();
const prisma = require('../prisma');

async function ensureSosLocationAndCategory() {
  let location = await prisma.lOCATION.findFirst({
    where: { BuildingName: 'SOS Emergency' },
  });
  if (!location) {
    location = await prisma.lOCATION.create({
      data: {
        BuildingName: 'SOS Emergency',
        FloorLevel: 'N/A',
        RoomOrDetails: 'GPS Alert',
      },
    });
  }

  let category = await prisma.hAZARD_CATEGORY.findFirst({
    where: { CategoryName: 'SOS Emergency' },
  });
  if (!category) {
    category = await prisma.hAZARD_CATEGORY.create({
      data: { CategoryName: 'SOS Emergency' },
    });
  }

  return { locationId: location.LocationID, categoryId: category.CategoryID };
}

// إرسال نداء طوارئ SOS
router.post('/', async (req, res) => {
  try {
    const { alertType, latitude, longitude } = req.body || {};
    if (!['medical', 'security', 'fire'].includes(alertType)) {
      return res.status(400).json({ message: 'Invalid alertType' });
    }

    const { locationId, categoryId } = await ensureSosLocationAndCategory();
    const reportId = `SOS-${Date.now()}-${crypto.randomBytes(2).toString('hex')}`;
    const senderId = req.user?.id ? String(req.user.id) : 'unknown';

    const lat = Number.isFinite(Number(latitude)) ? Number(latitude) : 0;
    const lng = Number.isFinite(Number(longitude)) ? Number(longitude) : 0;

    const payload = {
      type: 'SOS',
      alertType,
      latitude: latitude ?? null,
      longitude: longitude ?? null,
      senderId,
      status: 'OPEN',
    };

    const result = await prisma.$transaction(async (tx) => {
      await tx.hAZARD_REPORT.create({
        data: {
          ReportID: reportId,
          LocationID: locationId,
          CategoryID: categoryId,
          ProblemDescription: `SOS Emergency (${alertType})`,
          RiskLevel: 'High',
          IsEmergency: true,
          Latitude: lat,
          Longitude: lng,
          CurrentStatus: 'Pending',
        },
      });

      return tx.nOTIFICATION.create({
        data: {
          ReportID: reportId,
          ReceiverID: 'SUPERVISOR',
          ReceiverRole: 'supervisor',
          NotificationType: 'SOS',
          Title: `SOS: ${alertType.toUpperCase()}`,
          MessageContent: JSON.stringify(payload),
          IsRead: false,
        },
      });
    });

    return res.status(201).json({
      alert: {
        id: result.NotificationID,
        reportId: result.ReportID,
        alertType,
        latitude: payload.latitude,
        longitude: payload.longitude,
        senderId,
        createdAt: result.CreatedAt,
        isRead: result.IsRead,
      },
    });
  } catch (err) {
    console.error('SOS create error:', err);
    return res.status(500).json({ message: 'Failed to save SOS alert' });
  }
});

// جلب نداءات SOS النشطة للمشرف
router.get('/', async (req, res) => {
  try {
    const rows = await prisma.nOTIFICATION.findMany({
      where: {
        NotificationType: 'SOS',
        IsRead: false,
      },
      orderBy: { CreatedAt: 'desc' },
      take: 20,
    });

    const alerts = rows.map((r) => {
      let parsed = {};
      try {
        parsed = JSON.parse(r.MessageContent || '{}');
      } catch (_) {}
      return {
        id: r.NotificationID,
        reportId: r.ReportID,
        alertType: parsed.alertType ?? 'security',
        latitude: parsed.latitude ?? null,
        longitude: parsed.longitude ?? null,
        senderId: parsed.senderId ?? null,
        createdAt: r.CreatedAt,
        isRead: r.IsRead,
      };
    });

    return res.json({ alerts });
  } catch (err) {
    console.error('SOS fetch error:', err);
    return res.status(500).json({ message: 'Failed to fetch SOS alerts' });
  }
});

// تأكيد/إغلاق نداء SOS
router.patch('/:id/acknowledge', async (req, res) => {
  try {
    const id = Number(req.params.id);
    if (!Number.isInteger(id)) {
      return res.status(400).json({ message: 'Invalid id' });
    }

    await prisma.nOTIFICATION.update({
      where: { NotificationID: id },
      data: { IsRead: true },
    });

    return res.json({ ok: true });
  } catch (err) {
    console.error('SOS acknowledge error:', err);
    return res.status(500).json({ message: 'Failed to acknowledge SOS' });
  }
});

module.exports = router;