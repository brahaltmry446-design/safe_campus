 const express = require('express');
 const router = express.Router();
 const prisma = require('../prisma');

 // 1. جلب جميع البلاغات (للوحة المشرف أو الطالب)
 router.get('/', async (req, res) => {
   try {
     const { studentId, status, isEmergency } = req.query;

     const where = {};
     if (studentId) where.StudentID = studentId;
     if (status) where.CurrentStatus = status;
     if (isEmergency !== undefined) where.IsEmergency = isEmergency === 'true';

     const reports = await prisma.hAZARD_REPORT.findMany({
       where,
       include: {
         location: true,
         category: true,
         student: true,
         photos: true,
         statusHistory: {
           orderBy: { UpdatedAt: 'desc' },
         },
         maintenanceTasks: {
           include: {
             technician: true,
           },
           orderBy: { Deadline: 'desc' },
         },
       },
       orderBy: { SubmissionDate: 'desc' },
     });

     res.status(200).json(reports);
   } catch (error) {
     console.error('Error fetching reports:', error);
     res.status(500).json({ message: 'Failed to fetch reports', error: error.message });
   }
 });

 // 2. إنشاء بلاغ جديد (عادي أو طوارئ سريع)
 router.post('/', async (req, res) => {
   try {
     const {
       studentId,
       buildingName,
       floorLevel,
       roomOrDetails,
       categoryName,
       problemDescription,
       riskLevel,
       isEmergency,
       latitude,
       longitude,
       imageUrls,
     } = req.body;

     // البحث عن الموقع أو إنشاؤه تلقائياً في جدول LOCATION
     let location = await prisma.lOCATION.findFirst({
       where: {
         BuildingName: buildingName || 'غير محدد',
         FloorLevel: floorLevel || 'غير محدد',
         RoomOrDetails: roomOrDetails || 'موقع عام',
       },
     });

     if (!location) {
       location = await prisma.lOCATION.create({
         data: {
           BuildingName: buildingName || 'غير محدد',
           FloorLevel: floorLevel || 'غير محدد',
           RoomOrDetails: roomOrDetails || 'موقع عام',
         },
       });
     }

     // البحث عن التصنيف أو إنشاؤه تلقائياً في جدول HAZARD_CATEGORY
     let category = await prisma.hAZARD_CATEGORY.findFirst({
       where: { CategoryName: categoryName || 'عام' },
     });

     if (!category) {
       category = await prisma.hAZARD_CATEGORY.create({
         data: { CategoryName: categoryName || 'عام' },
       });
     }

     // توليد ReportID فريد بصيغة نصية (String) كما في Schema
     const reportId = `REP-${Date.now()}`;

     const newReport = await prisma.hAZARD_REPORT.create({
       data: {
         ReportID: reportId,
         StudentID: studentId || null,
         LocationID: location.LocationID,
         CategoryID: category.CategoryID,
         ProblemDescription: problemDescription || (isEmergency ? 'بلاغ طوارئ سريع' : 'بدون وصف'),
         RiskLevel: isEmergency ? 'Critical' : (riskLevel || 'Medium'),
         IsEmergency: Boolean(isEmergency),
         Latitude: latitude ?? 0.0,
         Longitude: longitude ?? 0.0,
         CurrentStatus: 'Pending',
         statusHistory: {
           create: {
             StatusName: 'Pending',
           },
         },
         ...(Array.isArray(imageUrls) && imageUrls.length > 0
           ? {
               photos: {
                 create: imageUrls.map((url) => ({ ImageURL: url })),
               },
             }
           : {}),
       },
       include: {
         location: true,
         category: true,
         student: true,
         photos: true,
         statusHistory: true,
         maintenanceTasks: {
           include: {
             technician: true,
           },
         },
       },
     });

     res.status(201).json({
       message: 'Report submitted successfully',
       report: newReport,
     });
   } catch (error) {
     console.error('Error creating report:', error);
     res.status(500).json({ message: 'Failed to create report', error: error.message });
   }
 });

 // 3. تحديث حالة البلاغ وإضافتها لسجل التتبع STATUS_TRACKING
 router.patch('/:id/status', async (req, res) => {
   try {
     const { id } = req.params;
     const { status } = req.body;

     const existingReport = await prisma.hAZARD_REPORT.findUnique({
       where: { ReportID: id },
     });

     if (!existingReport) {
       return res.status(404).json({ message: 'Report not found' });
     }

     const shouldAddHistory = existingReport.CurrentStatus !== status;

     const updatedReport = await prisma.hAZARD_REPORT.update({
       where: { ReportID: id },
       data: {
         CurrentStatus: status,
         ...(shouldAddHistory
           ? {
               statusHistory: {
                 create: { StatusName: status },
               },
             }
           : {}),
       },
       include: {
         statusHistory: true,
       },
     });

     res.status(200).json({
       message: 'Status updated successfully',
       report: updatedReport,
     });
   } catch (error) {
     console.error('Error updating report status:', error);
     res.status(500).json({ message: 'Failed to update status', error: error.message });
   }
 });

 module.exports = router;