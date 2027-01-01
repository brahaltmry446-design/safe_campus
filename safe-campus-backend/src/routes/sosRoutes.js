<<<<<<< Updated upstream
 const express = require('express');
 const crypto = require('crypto');
 const multer = require('multer');
 const router = express.Router();
 const prisma = require('../prisma');
 const { authorizeRoles } = require('../middleware/roleMiddleware');
 const {
   analyzeSosAudio,
   normalizeCategory,
 } = require('../services/geminiSos.service');

 const upload = multer({
   storage: multer.memoryStorage(),
   limits: { fileSize: 15 * 1024 * 1024 },
 });

 function uploadSingleAudio(req, res, next) {
   upload.single('audio')(req, res, (err) => {
     if (!err) return next();
     if (err instanceof multer.MulterError && err.code === 'LIMIT_FILE_SIZE') {
       return res.status(413).json({ message: 'Audio file exceeds 15MB limit' });
     }
     return res.status(400).json({ message: 'Invalid audio upload' });
   });
 }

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

 function toAlertType(category) {
   const normalized = normalizeCategory(category).toLowerCase();
   if (normalized === 'fire') return 'fire';
   if (normalized === 'medical') return 'medical';
   return 'security';
 }

 // إرسال نداء طوارئ SOS (كما هو بدون تغيير)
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
           StudentID: req.user.role === 'student' ? req.user.id : null,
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

 // إرسال نداء طوارئ صوتي SOS عبر Gemini
 router.post('/voice', uploadSingleAudio, async (req, res) => {
   try {
     if (!req.file) {
       return res.status(400).json({ message: 'Audio file is required' });
     }

     const { latitude, longitude, fallbackCategory } = req.body || {};
     const { locationId, categoryId } = await ensureSosLocationAndCategory();
     const reportId = `SOS-${Date.now()}-${crypto.randomBytes(2).toString('hex')}`;
     const senderId = req.user?.id ? String(req.user.id) : 'unknown';

     const lat = Number.isFinite(Number(latitude)) ? Number(latitude) : 0;
     const lng = Number.isFinite(Number(longitude)) ? Number(longitude) : 0;

     const ai = await analyzeSosAudio({
       buffer: req.file.buffer,
       mimeType: req.file.mimetype || 'audio/mp4',
       fallbackCategory: fallbackCategory || 'Security',
     });

     const alertType = toAlertType(ai.category);

     const payload = {
       type: 'SOS',
       alertType,
       category: ai.category,
       transcript: ai.transcript,
       aiConfidence: ai.confidence,
       triageSource: ai.triageSource,
       latitude: latitude ?? null,
       longitude: longitude ?? null,
       senderId,
       status: 'OPEN',
     };

     const result = await prisma.$transaction(async (tx) => {
       await tx.hAZARD_REPORT.create({
         data: {
           ReportID: reportId,
           StudentID: req.user.role === 'student' ? req.user.id : null,
           LocationID: locationId,
           CategoryID: categoryId,
           ProblemDescription: ai.transcript
             ? `SOS Voice (${ai.category}): ${ai.transcript}`
             : `SOS Voice (${ai.category})`,
           RiskLevel: 'High',
           IsEmergency: true,
           Latitude: lat,
           Longitude: lng,
           CurrentStatus: 'Pending',
           Transcript: ai.transcript || null,
           AiConfidence: ai.confidence,
           TriageSource: ai.triageSource,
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
         category: ai.category,
         transcript: ai.transcript,
         aiConfidence: ai.confidence,
         triageSource: ai.triageSource,
         latitude: payload.latitude,
         longitude: payload.longitude,
         senderId,
         createdAt: result.CreatedAt,
         isRead: result.IsRead,
       },
     });
   } catch (err) {
     console.error('SOS voice error:', err);
     return res.status(500).json({ message: 'Failed to process voice SOS' });
   }
 });

 // جلب نداءات SOS النشطة للمشرف
 router.get('/', authorizeRoles('supervisor'), async (req, res) => {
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
         category: parsed.category ?? null,
         transcript: parsed.transcript ?? null,
         aiConfidence: parsed.aiConfidence ?? null,
         triageSource: parsed.triageSource ?? null,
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
 router.patch('/:id/acknowledge', authorizeRoles('supervisor'), async (req, res) => {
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
=======
const express = require('express');
<<<<<<< HEAD
const crypto = require('crypto');
const fs = require('fs');
const path = require('path');
const multer = require('multer');
const router = express.Router();
=======
>>>>>>> main
const prisma = require('../prisma');

<<<<<<< HEAD
const AUDIO_UPLOAD_DIR = path.join(process.cwd(), 'uploads', 'sos-audio');
fs.mkdirSync(AUDIO_UPLOAD_DIR, { recursive: true });

const storage = multer.diskStorage({
  destination: (_req, _file, cb) => cb(null, AUDIO_UPLOAD_DIR),
  filename: (_req, file, cb) => {
    const ext = path.extname(file.originalname || '').toLowerCase() || '.m4a';
    const safeExt = ['.m4a', '.mp4', '.wav', '.ogg', '.webm', '.mp3'].includes(ext)
      ? ext
      : '.m4a';
    cb(null, `sos_${Date.now()}_${crypto.randomBytes(4).toString('hex')}${safeExt}`);
  },
});

const upload = multer({
  storage,
  limits: { fileSize: 15 * 1024 * 1024 },
});
=======
const router = express.Router();
>>>>>>> main

const ALLOWED_TYPES = new Set(['medical', 'security', 'fire']);

function isValidCoord(lat, lng) {
  if (lat === undefined && lng === undefined) return true;
  if (typeof lat !== 'number' || typeof lng !== 'number') return false;
  return lat >= -90 && lat <= 90 && lng >= -180 && lng <= 180;
}

<<<<<<< HEAD
function safeUnlink(filePath) {
  if (!filePath) return;
  fs.unlink(filePath, () => {});
}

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

function toAlertType(category) {
  const normalized = normalizeCategory(category).toLowerCase();
  if (normalized === 'fire') return 'fire';
  if (normalized === 'medical') return 'medical';
  return 'security';
}

function buildAudioUrl(req, filename) {
  const base = process.env.PUBLIC_BASE_URL || `${req.protocol}://${req.get('host')}`;
  return `${base.replace(/\/$/, '')}/uploads/sos-audio/${filename}`;
}

// إرسال نداء طوارئ SOS (كما هو بدون تغيير)
router.post('/', async (req, res) => {
=======
router.post('/', async (req, res, next) => {
>>>>>>> main
  try {
    const rawType = String(req.body?.alertType || '').trim().toLowerCase();
    if (!ALLOWED_TYPES.has(rawType)) {
      return res.status(400).json({ message: 'Invalid alertType' });
    }

<<<<<<< HEAD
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

// المرحلة 1: رفع الصوت، حفظ رابطه، وتحليله بالذكاء الاصطناعي للمراجعة قبل الإرسال
router.post('/voice', uploadSingleAudio, async (req, res) => {
  try {
    if (!req.file) {
      return res.status(400).json({ message: 'Audio file is required' });
    }

    const { latitude, longitude, fallbackCategory, durationSec } = req.body || {};
    const { locationId, categoryId } = await ensureSosLocationAndCategory();
    const reportId = `SOS-${Date.now()}-${crypto.randomBytes(2).toString('hex')}`;
    const senderId = req.user?.id ? String(req.user.id) : 'unknown';

    const lat = Number.isFinite(Number(latitude)) ? Number(latitude) : 0;
    const lng = Number.isFinite(Number(longitude)) ? Number(longitude) : 0;
    const parsedDuration = Number.isFinite(Number(durationSec))
      ? Math.max(0, Math.round(Number(durationSec)))
      : null;

    const audioBuffer = await fs.promises.readFile(req.file.path);
    const audioUrl = buildAudioUrl(req, req.file.filename);

    const ai = await analyzeSosAudio({
      buffer: audioBuffer,
      mimeType: req.file.mimetype || 'audio/mp4',
      fallbackCategory: fallbackCategory || 'Security',
    });

    const alertType = toAlertType(ai.category);

    await prisma.hAZARD_REPORT.create({
      data: {
        ReportID: reportId,
        LocationID: locationId,
        CategoryID: categoryId,
        ProblemDescription: ai.transcript
          ? `SOS Voice (${ai.category}): ${ai.transcript}`
          : `SOS Voice (${ai.category})`,
        RiskLevel: ai.severity || 'High',
        IsEmergency: true,
        AudioURL: audioUrl,
        Transcript: ai.transcript || null,
        AiConfidence: ai.confidence ?? null,
        TriageSource: ai.triageSource || 'GEMINI',
        Latitude: lat,
        Longitude: lng,
        CurrentStatus: 'PendingReview',
      },
    });

    return res.status(201).json({
      requiresConfirmation: true,
      alert: {
        reportId,
        alertType,
        category: ai.category,
        severity: ai.severity || 'High',
        location: ai.location || '',
        summary: ai.summary || ai.transcript || '',
        transcript: ai.transcript || '',
        aiConfidence: ai.confidence ?? null,
        triageSource: ai.triageSource || 'GEMINI',
        audioUrl,
        audioDurationSec: parsedDuration,
        latitude: latitude ?? null,
        longitude: longitude ?? null,
        senderId,
        userConfirmed: false,
      },
    });
  } catch (err) {
    if (req.file?.path) safeUnlink(req.file.path);
    console.error('SOS voice error:', err);
    return res.status(500).json({ message: 'Failed to process voice SOS' });
  }
});

// المرحلة 2: تأكيد المستخدم للبيانات الكتابية ورفع البلاغ للمشرف مع الإبقاء على الصوت
router.post('/voice/:reportId/confirm', async (req, res) => {
  try {
    const { reportId } = req.params;
    const {
      category,
      severity,
      location,
      summary,
      audioDurationSec,
    } = req.body || {};

    const report = await prisma.hAZARD_REPORT.findUnique({
      where: { ReportID: reportId },
    });

    if (!report) {
      return res.status(404).json({ message: 'Voice SOS draft not found' });
    }

    const finalCategory = (category || 'Security').toString().trim();
    const finalSeverity = (severity || report.RiskLevel || 'High').toString().trim();
    const finalLocation = (location || '').toString().trim();
    const finalSummary = (summary || report.Transcript || `SOS Voice (${finalCategory})`).toString().trim();
    const alertType = toAlertType(finalCategory);
    const senderId = req.user?.id ? String(req.user.id) : 'unknown';
    const finalDuration = Number.isFinite(Number(audioDurationSec))
      ? Math.round(Number(audioDurationSec))
      : null;

    const payload = {
      type: 'SOS',
      alertType,
      category: finalCategory,
      severity: finalSeverity,
      location: finalLocation,
      summary: finalSummary,
      transcript: report.Transcript,
      audioUrl: report.AudioURL,
      audioDurationSec: finalDuration,
      aiConfidence: report.AiConfidence,
      triageSource: report.TriageSource,
      latitude: Number(report.Latitude),
      longitude: Number(report.Longitude),
      senderId,
      userConfirmed: true,
      status: 'OPEN',
    };

    const notification = await prisma.$transaction(async (tx) => {
      await tx.hAZARD_REPORT.update({
        where: { ReportID: reportId },
        data: {
          ProblemDescription: finalLocation
            ? `[${finalLocation}] ${finalSummary}`
            : finalSummary,
          RiskLevel: finalSeverity,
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

    return res.status(200).json({
      confirmed: true,
      alert: {
        id: notification.NotificationID,
        reportId,
        alertType,
        category: finalCategory,
        severity: finalSeverity,
        location: finalLocation,
        summary: finalSummary,
        transcript: report.Transcript,
        audioUrl: report.AudioURL,
        audioDurationSec: finalDuration,
        aiConfidence: report.AiConfidence,
        triageSource: report.TriageSource,
        userConfirmed: true,
        createdAt: notification.CreatedAt,
        isRead: notification.IsRead,
      },
    });
  } catch (err) {
    console.error('SOS voice confirm error:', err);
    return res.status(500).json({ message: 'Failed to confirm voice SOS' });
  }
});

// حذف مسودة التسجيل عند إعادة التسجيل
router.delete('/voice/:reportId/draft', async (req, res) => {
  try {
    const { reportId } = req.params;
    const report = await prisma.hAZARD_REPORT.findUnique({
      where: { ReportID: reportId },
    });

    if (!report) {
      return res.status(404).json({ message: 'Draft not found' });
    }

    if (report.CurrentStatus !== 'PendingReview') {
      return res.status(400).json({ message: 'Cannot delete confirmed report' });
    }

    if (report.AudioURL) {
      const filename = path.basename(report.AudioURL);
      safeUnlink(path.join(AUDIO_UPLOAD_DIR, filename));
    }

    await prisma.hAZARD_REPORT.delete({
      where: { ReportID: reportId },
    });

    return res.json({ deleted: true });
  } catch (err) {
    console.error('SOS draft delete error:', err);
    return res.status(500).json({ message: 'Failed to delete draft' });
  }
});

// جلب نداءات SOS النشطة للمشرف (مع رابط الصوت)
router.get('/', async (req, res) => {
=======
    const latitude = req.body?.latitude;
    const longitude = req.body?.longitude;
    if (!isValidCoord(latitude, longitude)) {
      return res.status(400).json({ message: 'Invalid coordinates' });
    }

    const location = await prisma.lOCATION.findFirst({ orderBy: { LocationID: 'asc' } });
    const category = await prisma.hAZARD_CATEGORY.findFirst({ orderBy: { CategoryID: 'asc' } });
    if (!location || !category) {
      return res.status(400).json({ message: 'Missing default location or category' });
    }

    const role = String(req.user?.role || '').toLowerCase();
    const studentId = role === 'student' ? String(req.user.id) : null;
    const reportId = `SOS-${Date.now()}`;

    const report = await prisma.hAZARD_REPORT.create({
      data: {
        ReportID: reportId,
        StudentID: studentId,
        LocationID: location.LocationID,
        CategoryID: category.CategoryID,
        ProblemDescription: `SOS (${rawType.toUpperCase()})`,
        RiskLevel: 'High',
        IsEmergency: true,
        Latitude: latitude ?? 0,
        Longitude: longitude ?? 0,
        CurrentStatus: 'Pending',
      },
    });

    const supervisors = await prisma.sUPERVISOR.findMany({
      select: { SupervisorID: true },
    });

    if (supervisors.length > 0) {
      await prisma.nOTIFICATION.createMany({
        data: supervisors.map((s) => ({
          ReportID: report.ReportID,
          ReceiverID: s.SupervisorID,
          ReceiverRole: 'supervisor',
          NotificationType: 'SOS',
          Title: `SOS: ${rawType.toUpperCase()}`,
          MessageContent:
            latitude != null && longitude != null
              ? `Emergency ${rawType} alert at (${latitude}, ${longitude})`
              : `Emergency ${rawType} alert triggered`,
        })),
      });
    }

    return res.status(201).json({
      id: report.ReportID,
      alertType: rawType,
      report,
    });
  } catch (error) {
    return next(error);
  }
});

router.get('/', async (req, res, next) => {
>>>>>>> main
  try {
    const activeOnly = String(req.query?.activeOnly || 'true') === 'true';
    const alerts = await prisma.hAZARD_REPORT.findMany({
      where: {
        IsEmergency: true,
        ...(activeOnly ? { CurrentStatus: { notIn: ['Resolved', 'Closed'] } } : {}),
      },
      orderBy: { SubmissionDate: 'desc' },
      include: {
        location: true,
        student: { select: { StudentID: true, FullName: true, ContactInfo: true } },
      },
    });
<<<<<<< HEAD

    const reportIds = rows.map((r) => r.ReportID);
    const reports = await prisma.hAZARD_REPORT.findMany({
      where: { ReportID: { in: reportIds } },
      select: {
        ReportID: true,
        AudioURL: true,
        Transcript: true,
      },
    });
    const reportMap = new Map(reports.map((rep) => [rep.ReportID, rep]));

    const alerts = rows.map((r) => {
      let parsed = {};
      try {
        parsed = JSON.parse(r.MessageContent || '{}');
      } catch (_) {}
      const rep = reportMap.get(r.ReportID);
      return {
        id: r.NotificationID,
        reportId: r.ReportID,
        alertType: parsed.alertType ?? 'security',
        category: parsed.category ?? null,
        severity: parsed.severity ?? null,
        location: parsed.location ?? null,
        summary: parsed.summary ?? null,
        transcript: rep?.Transcript ?? parsed.transcript ?? null,
        audioUrl: rep?.AudioURL ?? parsed.audioUrl ?? null,
        audioDurationSec: parsed.audioDurationSec ?? null,
        userConfirmed: parsed.userConfirmed ?? false,
        aiConfidence: parsed.aiConfidence ?? null,
        triageSource: parsed.triageSource ?? null,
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
=======
    return res.status(200).json({ items: alerts });
  } catch (error) {
    return next(error);
>>>>>>> main
  }
});

module.exports = router;
<<<<<<< HEAD
=======
>>>>>>> Stashed changes
>>>>>>> main
