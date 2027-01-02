 const express = require('express');
 const router = express.Router();

 const prisma = require('../prisma');

 const { z } = require('zod');
 const { Prisma } = require('@prisma/client');

 const { authorizeRoles } = require('../middleware/roleMiddleware');
 const { createCampusReport, studentReport, updateReportStatus, separateDuplicate } = require('../services/duplicateReport.service');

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
     description: optionalText(5000),

     riskLevel: z.enum(riskLevels).optional(),

     isEmergency: z.boolean().optional(),

     latitude: coordinate(-90, 90),

     longitude: coordinate(-180, 180),

     imageUrls: z.array(imageUrlSchema)
         .max(10)
         .optional(),
     photoUrls: z.array(imageUrlSchema).max(10).optional(),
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
                 where.DuplicateOfReportID = null;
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
                 where.DuplicateOfReportID = null;
                 // مسودة النداء الصوتي لا تظهر للمشرف قبل تأكيد المستخدم.
                 where.CurrentStatus = { not: 'PendingReview' };
                 if (studentId) {
                     where.OR = [
                         { StudentID: studentId },
                         { duplicateReports: { some: { StudentID: studentId } } },
                     ];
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
                             duplicateReports: {
                                 orderBy: [{ SubmissionDate: 'asc' }, { ReportID: 'asc' }],
                                 select: {
                                     ReportID: true, StudentID: true, ProblemDescription: true,
                                     SubmissionDate: true, DuplicateMatchMethod: true,
                                     student: { select: { StudentID: true, FullName: true } },
                                     photos: { select: { ImageURL: true } },
                                 },
                             },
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

             return res.status(200).json(req.user.role === 'student' ? reports.map(studentReport) : reports);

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

             // A catalog selection must reference both persisted records, never
             // silently fall back to an arbitrary location or category.
             if ((data.locationId == null) !== (data.categoryId == null)) {
                 return res.status(400).json({ message: 'Location and category must be provided together' });
             }
             // Support both Flutter API contracts without accepting ambiguous payloads.
             if ((data.description != null && data.problemDescription != null) ||
                 (data.photoUrls != null && data.imageUrls != null)) {
                 return res.status(400).json({ message: 'Provide only one description and photo field' });
             }
             data.problemDescription = data.problemDescription ?? data.description;
             data.imageUrls = data.imageUrls ?? data.photoUrls;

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

             const result = await createCampusReport(prisma, data, req.user.id);
             // The push middleware must not send a second new-incident alert.
             res.locals.groupedDuplicate = result.grouped;
             return res.status(201).json({
                 message: result.grouped ? 'Report linked to an existing incident' : 'Report submitted successfully',
                 isGroupedDuplicate: result.grouped,
                 report: studentReport(result.report),
             });

         } catch (error) {
             if (error.code === 'INVALID_REPORT_CATALOG') return res.status(400).json({ message: error.message });
             if (error.code === 'P2034') return res.status(409).json({ message: 'Concurrent report submission. Please retry.' });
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
                 if (report.DuplicateOfReportID) return { code: 409, message: 'Use the primary report or separate this submission first' };

                 if (report.CurrentStatus === status) {
                     return { report };
                 }
                 const task = await tx.mAINTENANCE_TASK.findFirst({
                     where: { ReportID: id }, select: { TaskID: true },
                 });
                 if (task || ['Awaiting Inspection', 'Resolved', 'Reopened'].includes(status)) {
                     return { code: 409, message: 'Use the maintenance assignment and inspection workflow to update this report' };
                 }
                 return { report: await updateReportStatus(tx, id, status, { statusHistory: true }) };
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

                 if (report.DuplicateOfReportID) return { code: 409, message: 'Use the primary report or separate this submission first' };
                 if (report.CurrentStatus === 'Resolved') {
                     return { report, alreadyApproved: true };
                 }

                 const updated = await updateReportStatus(tx, id, 'Resolved', { statusHistory: true });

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

 // Supervisor may undo an incorrect automatic association without deleting evidence.
 router.post('/:id/duplicates/:childId/separate', authorizeRoles('supervisor'), async (req, res) => {
     try {
         const { id, childId } = req.params;
         if (!id || !childId || id === childId || id.length > 100 || childId.length > 100) {
             return res.status(400).json({ message: 'Invalid report IDs' });
         }
         const outcome = await separateDuplicate(prisma, id, childId, req.user);
         if (outcome.code) return res.status(outcome.code).json({ message: outcome.message });
         return res.status(200).json({ message: 'Report separated successfully', report: outcome.report });
     } catch (error) {
         if (error.code === 'P2034') return res.status(409).json({ message: 'Concurrent update. Refresh and retry.' });
         console.error('Error separating report:', error.code || error.name);
         return res.status(500).json({ message: 'Failed to separate report' });
     }
 });

 // تقييم المشرف للبلاغ (يحدد احتساب نقاط المكافآت) مع إمكانية تصحيح الخطورة.
const reviewSchema = z.object({
    decision: z.enum(['accepted', 'duplicate', 'not_worthy', 'false']),
    riskLevel: z.enum(riskLevels).optional(),
}).strict();

router.patch('/:id/review', authorizeRoles('supervisor'), async (req, res) => {
    try {
        const data = validate(reviewSchema, req.body, res);
        if (!data) return;
        const { id } = req.params;
        if (!id || id.length > 100) return res.status(400).json({ message: 'Invalid report ID' });
        const report = await prisma.hAZARD_REPORT.findUnique({
            where: { ReportID: id },
            select: { RiskLevel: true, CurrentStatus: true, DuplicateOfReportID: true },
        });
        if (!report || report.CurrentStatus === 'PendingReview') {
            return res.status(404).json({ message: 'Report not found' });
        }
        if (report.DuplicateOfReportID) {
            return res.status(409).json({ message: 'Use the primary report or separate this submission first' });
        }
        const changes = { ReviewDecision: data.decision };
        // Critical and High weigh the same: do not downgrade a Critical report to High.
        if (data.riskLevel && !(data.riskLevel === 'High' && report.RiskLevel === 'Critical')) {
            changes.RiskLevel = data.riskLevel;
        }
        await prisma.hAZARD_REPORT.update({ where: { ReportID: id }, data: changes });
        return res.status(200).json({ message: 'Report reviewed successfully' });
    } catch (error) {
        console.error('Error reviewing report:', error.code || error.name);
        return res.status(500).json({ message: 'Failed to review report' });
    }
});

module.exports = router;