 const express = require('express');
 const router = express.Router();

 const prisma = require('../prisma');

 const { randomUUID } = require('crypto');
 const { z } = require('zod');
 const { Prisma } = require('@prisma/client');

 const { authorizeRoles } = require('../middleware/roleMiddleware');
 const { SUPERVISORS, entry } = require('../services/notify');

 // ==========================================
 // Validation Helpers
 // ==========================================

 const optionalText = (maxLength) =>
     z.string()
         .trim()
         .max(maxLength)
         .optional();

 const requiredText = (maxLength) =>
     z.string()
         .trim()
         .min(1)
         .max(maxLength);

 const reportStatuses = [
     'Pending',
     'In Progress',
     'Awaiting Inspection',
     'Resolved',
     'Reopened',
 ];

 const riskLevels = [
     'Low',
     'Medium',
     'High',
     'Critical',
 ];

 const coordinate = (min, max) =>
     z.number()
         .finite()
         .min(min)
         .max(max)
         .optional();

 const imageUrlSchema = z.string()
     .trim()
     .url()
     .max(2048)
     .refine(
         (value) => {
             try {
                 const url = new URL(value);

                 return (
                     url.protocol === 'https:' ||
                     url.protocol === 'http:'
                 );
             } catch {
                 return false;
             }
         },
         {
             message: 'Invalid image URL protocol',
         }
     );

 function validate(schema, data, res) {
     const result = schema.safeParse(data);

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
 // Zod Schemas
 // ==========================================

 // GET /api/reports
 const getReportsSchema = z.object({
     studentId: optionalText(100),

     status: z.enum(reportStatuses).optional(),

     isEmergency: z.enum([
         'true',
         'false',
     ]).optional(),
 }).strict();

 // POST /api/reports
 const createReportSchema = z.object({
     locationId: z.number().int().positive().optional(),

     categoryId: z.number().int().positive().optional(),

     buildingName: optionalText(150),

     floorLevel: optionalText(100),

     roomOrDetails: optionalText(250),

     categoryName: optionalText(150),

     problemDescription: optionalText(5000),

     riskLevel: z.enum(riskLevels).optional(),

     isEmergency: z.boolean().optional(),

     latitude: coordinate(-90, 90),

     longitude: coordinate(-180, 180),

     imageUrls: z.array(imageUrlSchema)
         .max(10)
         .optional(),
 }).strict();

 // PATCH /api/reports/:id/status
 const updateStatusSchema = z.object({
     status: z.enum(reportStatuses),
 }).strict();

 // ==========================================
 // 1. Get Reports
 // ==========================================

 router.get(
     '/',
     authorizeRoles('student', 'technician', 'supervisor'),
     async (req, res) => {
         try {
             const query = validate(
                 getReportsSchema,
                 req.query,
                 res
             );

             if (!query) {
                 return;
             }

             const {
                 studentId,
                 status,
                 isEmergency,
             } = query;

             const where = {};

             let taskWhere = {};

             // Student: only own reports
             if (req.user.role === 'student') {
                 where.StudentID = req.user.id;
             }

             // Technician: reports assigned to their team
             else if (req.user.role === 'technician') {
                 const technician =
                     await prisma.tECHNICIAN.findUnique({
                         where: {
                             EmployeeID: req.user.id,
                         },

                         select: {
                             TeamID: true,
                         },
                     });

                 if (
                     !technician ||
                     technician.TeamID == null
                 ) {
                     return res.status(403).json({
                         message:
                             'Technician account or team not found',
                     });
                 }

                 taskWhere = {
                     technician: {
                         TeamID: technician.TeamID,
                     },
                 };

                 where.maintenanceTasks = {
                     some: taskWhere,
                 };
             }

             // Supervisor: all reports, optional student filter
             else if (req.user.role === 'supervisor') {
                 if (studentId) {
                     where.StudentID = studentId;
                 }
             }

             if (status) {
                 where.CurrentStatus = status;
             }

             if (isEmergency !== undefined) {
                 where.IsEmergency =
                     isEmergency === 'true';
             }

             const reports =
                 await prisma.hAZARD_REPORT.findMany({
                     where,

                     include: {
                         location: true,

                         category: true,

                         student: {
                             select: {
                                 StudentID: true,
                                 FullName: true,
                             },
                         },

                         photos: true,

                         statusHistory: {
                             orderBy: {
                                 UpdatedAt: 'desc',
                             },
                         },

                         maintenanceTasks: {
                             where: taskWhere,

                             include: {
                                 technician: {
                                     select: {
                                         EmployeeID: true,
                                         FullName: true,
                                         TeamID: true,
                                         team: { select: { TeamName: true } },
                                     },
                                 },
                                 ...(req.user.role === 'supervisor' ? {
                                     consumedParts: true,
                                     inspections: {
                                         select: {
                                             InspectionID: true,
                                             SupervisorID: true,
                                             IsSiteSafe: true,
                                             IsFullyRepaired: true,
                                             NoRemainingHazards: true,
                                             PhotosMatch: true,
                                             PartsVerified: true,
                                             FinalDecision: true,
                                             RejectionNotes: true,
                                             InspectionNotes: true,
                                             InspectedEmployeeID: true,
                                             ReassignedEmployeeID: true,
                                             EvidenceMime: true,
                                             InspectionDate: true,
                                         },
                                         orderBy: { InspectionDate: 'desc' },
                                     },
                                 } : {}),
                             },

                             orderBy: {
                                 Deadline: 'desc',
                             },
                         },

                         ...(req.user.role === 'supervisor' ? {
                             incidentReports: {
                                 orderBy: { IncidentReportID: 'desc' },
                                 take: 1,
                                 include: {
                                     supervisor: {
                                         select: {
                                             SupervisorID: true,
                                             FullName: true,
                                         },
                                     },
                                 },
                             },
                         } : {}),
                     },

                     orderBy: {
                         SubmissionDate: 'desc',
                     },
                 });

             return res.status(200).json(reports);

         } catch (error) {
             console.error(
                 'Error fetching reports:',
                 error.name
             );

             return res.status(500).json({
                 message: 'Failed to fetch reports',
             });
         }
     }
 );

 // ==========================================
 // 2. Create Report
 // Student Only
 // ==========================================

 router.post(
     '/',
     authorizeRoles('student'),
     async (req, res) => {
         try {
             const data = validate(
                 createReportSchema,
                 req.body,
                 res
             );

             if (!data) {
                 return;
             }

             const {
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
             } = data;

             // Verify student account
             const student =
                 await prisma.sTUDENT.findUnique({
                     where: {
                         StudentID: req.user.id,
                     },

                     select: {
                         StudentID: true,
                     },
                 });

             if (!student) {
                 return res.status(403).json({
                     message: 'Student account not found',
                 });
             }

             const emergency = isEmergency === true;

             const locationData = {
                 BuildingName:
                     buildingName || 'غير محدد',

                 FloorLevel:
                     floorLevel || 'غير محدد',

                 RoomOrDetails:
                     roomOrDetails || 'موقع عام',
             };

             const categoryValue =
                 categoryName || 'عام';

             // Find existing location
             let location =
                 await prisma.lOCATION.findFirst({
                     where: locationData,
                 });

             // Create location if missing
             if (!location) {
                 location =
                     await prisma.lOCATION.create({
                         data: locationData,
                     });
             }

             // Find existing category
             let category =
                 await prisma.hAZARD_CATEGORY.findFirst({
                     where: {
                         CategoryName: categoryValue,
                     },
                 });

             // Create category if missing
             if (!category) {
                 category =
                     await prisma.hAZARD_CATEGORY.create({
                         data: {
                             CategoryName: categoryValue,
                         },
                     });
             }

             const reportId =
                 `REP-${randomUUID()}`;

             const newReport =
                 await prisma.hAZARD_REPORT.create({
                     data: {
                         ReportID: reportId,

                         // Never trust a StudentID from request body
                         StudentID: req.user.id,

                         LocationID: location.LocationID,

                         CategoryID: category.CategoryID,

                         ProblemDescription:
                             problemDescription ||
                             (
                                 emergency
                                     ? 'بلاغ طوارئ سريع'
                                     : 'بدون وصف'
                             ),

                         RiskLevel:
                             emergency
                                 ? 'Critical'
                                 : (riskLevel || 'Medium'),

                         IsEmergency: emergency,

                         Latitude: latitude ?? 0.0,

                         Longitude: longitude ?? 0.0,

                         CurrentStatus: 'Pending',

                         statusHistory: {
                             create: {
                                 StatusName: 'Pending',
                             },
                         },

                         notifications: {
                             create: entry(SUPERVISORS, 'NewReport', 'بلاغ جديد',
                                 emergency ? 'وصل بلاغ طوارئ جديد.' : 'وصل بلاغ جديد بانتظار المعالجة.'),
                         },

                         ...(imageUrls && imageUrls.length > 0
                             ? {
                                 photos: {
                                     create: imageUrls.map(
                                         (url) => ({
                                             ImageURL: url,
                                         })
                                     ),
                                 },
                             }
                             : {}),
                     },

                     include: {
                         location: true,

                         category: true,

                         student: {
                             select: {
                                 StudentID: true,
                                 FullName: true,
                             },
                         },

                         photos: true,

                         statusHistory: true,

                         maintenanceTasks: {
                             include: {
                                 technician: {
                                     select: {
                                         EmployeeID: true,
                                         FullName: true,
                                         TeamID: true,
                                     },
                                 },
                             },
                         },
                     },
                 });

             return res.status(201).json({
                 message:
                     'Report submitted successfully',

                 report: newReport,
             });

         } catch (error) {
             console.error(
                 'Error creating report:',
                 error.name
             );

             return res.status(500).json({
                 message: 'Failed to create report',
             });
         }
     }
 );

 // ==========================================
 // 3. Update Report Status
 // Supervisor Only
 // ==========================================

 router.patch(
     '/:id/status',
     authorizeRoles('supervisor'),
     async (req, res) => {
         try {
             const data = validate(
                 updateStatusSchema,
                 req.body,
                 res
             );

             if (!data) {
                 return;
             }

             const { id } = req.params;
             const { status } = data;

             if (
                 typeof id !== 'string' ||
                 id.length === 0 ||
                 id.length > 100
             ) {
                 return res.status(400).json({
                     message: 'Invalid report ID',
                 });
             }

             const outcome = await prisma.$transaction(async tx => {
                 const report = await tx.hAZARD_REPORT.findUnique({
                     where: { ReportID: id },
                     include: { statusHistory: true },
                 });
                 if (!report) return { code: 404, message: 'Report not found' };

                 if (report.CurrentStatus === status) {
                     return { report };
                 }
                 const task = await tx.mAINTENANCE_TASK.findFirst({
                     where: { ReportID: id }, select: { TaskID: true },
                 });
                 if (task || ['Awaiting Inspection', 'Resolved', 'Reopened'].includes(status)) {
                     return { code: 409, message: 'Use the maintenance assignment and inspection workflow to update this report' };
                 }
                 return { report: await tx.hAZARD_REPORT.update({
                     where: { ReportID: id },
                     data: {
                         CurrentStatus: status,
                         statusHistory: { create: { StatusName: status } },
                     },
                     include: { statusHistory: true },
                 }) };
             }, { isolationLevel: Prisma.TransactionIsolationLevel.Serializable });

             if (outcome.code) return res.status(outcome.code).json({ message: outcome.message });
             const updatedReport = outcome.report;

             return res.status(200).json({
                 message:
                     'Status updated successfully',

                 report: updatedReport,
             });

         } catch (error) {
             if (error.code === 'P2034') return res.status(409).json({ message: 'Concurrent update. Refresh and retry.' });
             console.error(
                 'Error updating report status:',
                 error.name
             );

             return res.status(500).json({
                 message: 'Failed to update status',
             });
         }
     }
 );

 // ==========================================
 // 4. Approve Report / Sync Certification
 // Supervisor Only
 // ==========================================

 router.post(
     '/:id/approve',
     authorizeRoles('supervisor'),
     async (req, res) => {
         try {
             const { id } = req.params;

             if (
                 typeof id !== 'string' ||
                 id.length === 0 ||
                 id.length > 100
             ) {
                 return res.status(400).json({
                     message: 'Invalid report ID',
                 });
             }

             const outcome = await prisma.$transaction(async tx => {
                 const report = await tx.hAZARD_REPORT.findUnique({
                     where: { ReportID: id },
                     include: { statusHistory: true },
                 });

                 if (!report) {
                     return { code: 404, message: 'Report not found' };
                 }

                 if (report.CurrentStatus === 'Resolved') {
                     return { report, alreadyApproved: true };
                 }

                 const updated = await tx.hAZARD_REPORT.update({
                     where: { ReportID: id },
                     data: {
                         CurrentStatus: 'Resolved',
                         statusHistory: {
                             create: { StatusName: 'Resolved' },
                         },
                     },
                     include: { statusHistory: true },
                 });

                 return { report: updated, alreadyApproved: false };
             }, { isolationLevel: Prisma.TransactionIsolationLevel.Serializable });

             if (outcome.code) {
                 return res.status(outcome.code).json({ message: outcome.message });
             }

             return res.status(200).json({
                 message: outcome.alreadyApproved
                     ? 'Report is already approved'
                     : 'Report approved successfully',
                 alreadyApproved: outcome.alreadyApproved,
                 report: outcome.report,
             });
         } catch (error) {
             if (error.code === 'P2034') {
                 return res.status(409).json({ message: 'Concurrent update. Refresh and retry.' });
             }
             console.error('Error approving report:', error.name);
             return res.status(500).json({
                 message: 'Failed to approve report',
             });
         }
     }
 );

 module.exports = router;