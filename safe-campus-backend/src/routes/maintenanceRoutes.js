 const express = require('express');
 const router = express.Router();
 const prisma = require('../prisma');
 const { randomUUID } = require('crypto');
 const { Prisma } = require('@prisma/client');
 const { z } = require('zod');
 const { authorizeRoles } = require('../middleware/roleMiddleware');
const { SUPERVISORS, notify } = require('../services/notify');

 // ==========================================
 // Helpers
 // ==========================================

 const transactionOptions = {
   isolationLevel: Prisma.TransactionIsolationLevel.Serializable,
   maxWait: 10000,
   timeout: 15000,
 };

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

     if (task.EmployeeID !== user.id || task.technician.TeamID !== teamId) {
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



 const inspectionSelect = {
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
     SupervisorSignature: true,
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
     inspections: { select: inspectionSelect, orderBy: { InspectionDate: 'desc' } },
 };

 // ==========================================
 // Zod Validation
 // ==========================================

 const idSchema = z.string().trim().min(1).max(100);

 const notesSchema = z.string()
     .trim()
     .max(5000)
     .nullable()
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
     assignmentNotes: notesSchema,
 }).strict();

 const editAssignmentSchema = z.object({
     employeeId: idSchema,
     deadline: z.string().trim().min(1).max(100)
         .refine(value => !Number.isNaN(new Date(value).getTime()), {
             message: 'Invalid deadline date format',
         }),
     assignmentNotes: notesSchema,
 }).strict();

 // JPEG/PNG evidence is limited to 750 KB decoded, allowing JSON requests
 // to stay below the app's existing 2 MB body limit.
 const evidenceSchema = z.object({
     mimeType: z.enum(['image/jpeg', 'image/png']),
     base64: z.string().min(4).max(1024000)
         .regex(/^[A-Za-z0-9+/]+={0,2}$/),
 }).strict().superRefine((value, ctx) => {
     const bytes = Buffer.from(value.base64, 'base64');
     const validEncoding = bytes.toString('base64') === value.base64;
     const isJpeg = bytes.length > 4 &&
         bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff &&
         bytes[bytes.length - 2] === 0xff && bytes[bytes.length - 1] === 0xd9;
     const isPng = bytes.length > 16 &&
         bytes.subarray(0, 8).equals(Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]));
     if (!validEncoding || bytes.length > 768000 ||
         (value.mimeType === 'image/jpeg' ? !isJpeg : !isPng)) {
         ctx.addIssue({ code: 'custom', path: ['base64'], message: 'Invalid or oversized image' });
     }
 });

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

     technicianSignature: z.string()
         .max(700000)
         .regex(/^[A-Za-z0-9+/]+={0,2}$/)
         .optional(),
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
     inspectionNotes: notesSchema,
     evidence: evidenceSchema,
     supervisorSignature: z.string()
         .max(700000)
         .regex(/^[A-Za-z0-9+/]+={0,2}$/)
         .optional(),
     reassignEmployeeId: idSchema.optional(),
     reassignmentDeadline: z.string().trim().min(1).max(100)
         .refine(value => !Number.isNaN(new Date(value).getTime())).optional(),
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
     if (data.finalDecision === 'Rejected' &&
         (!data.reassignEmployeeId || !data.reassignmentDeadline)) {
         ctx.addIssue({
             code: 'custom', path: ['reassignEmployeeId'],
             message: 'Choose a technician and deadline for reassignment',
         });
     }
     if (data.finalDecision === 'Approved' && !data.supervisorSignature) {
         ctx.addIssue({
             code: 'custom', path: ['supervisorSignature'],
             message: 'Supervisor signature is required for approval',
         });
     }
     if (data.finalDecision === 'Approved' &&
         (data.reassignEmployeeId || data.reassignmentDeadline || data.rejectionNotes)) {
         ctx.addIssue({ code: 'custom', path: ['finalDecision'], message: 'Approval cannot reassign a task' });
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
 // 0. Get Technicians List (Supervisor Only)
 // ==========================================

 router.get(
     '/technicians',
     authorizeRoles('supervisor'),
     async (req, res) => {
         try {
             const technicians = await prisma.tECHNICIAN.findMany({
                 select: {
                     EmployeeID: true,
                     FullName: true,
                     TeamID: true,
                     CompletedTasksCount: true,
                     team: {
                         select: {
                             TeamID: true,
                             TeamName: true,
                         },
                     },
                 },
                 orderBy: {
                     FullName: 'asc',
                 },
             });

             return res.status(200).json(technicians);
         } catch (error) {
             return handleError(
                 res,
                 error,
                 'Failed to fetch technicians'
             );
         }
     }
 );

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
                 assignmentNotes,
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
                         throw routeError(409, 'Task already assigned. Edit the existing assignment instead.');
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
                                 AssignmentNotes:
                                     assignmentNotes ?? maintenanceNotes ?? null,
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

                     await notify(tx, reportId, { id: employeeId, role: 'technician' },
                         'TaskAssigned', 'مهمة جديدة', 'تم تكليفك بمهمة صيانة جديدة.');
                     await notify(tx, reportId, { id: report.StudentID, role: 'student' },
                         'StatusUpdate', 'بلاغك قيد المعالجة', 'تم تكليف فني بمعالجة بلاغك.');

                     return {
                         task: await tx.mAINTENANCE_TASK.findUnique({
                             where: { TaskID: createdTask.TaskID },
                             include: taskInclude,
                         }),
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

 // Edit assignment without creating a new maintenance task or deleting parts.
 router.patch('/tasks/:taskId/assignment', authorizeRoles('supervisor'), async (req, res) => {
     try {
         const { taskId } = parseInput(taskIdParamsSchema, req.params);
         const { employeeId, deadline, assignmentNotes } =
             parseInput(editAssignmentSchema, req.body);
         const task = await prisma.$transaction(async tx => {
             const existing = await tx.mAINTENANCE_TASK.findUnique({
                 where: { TaskID: taskId },
                 include: { report: true },
             });
             if (!existing) throw routeError(404, 'Maintenance task not found');
             if (!['Assigned', 'In Progress', 'Reassigned'].includes(existing.TaskStatus)) {
                 throw routeError(409, 'Inspect the completed task before changing its assignment');
             }
             const technician = await tx.tECHNICIAN.findUnique({
                 where: { EmployeeID: employeeId }, select: { EmployeeID: true },
             });
             if (!technician) throw routeError(404, 'Technician not found');
             const changed = employeeId !== existing.EmployeeID;
             await tx.mAINTENANCE_TASK.update({
                 where: { TaskID: taskId },
                 data: {
                     EmployeeID: employeeId,
                     Deadline: new Date(deadline),
                     ...(assignmentNotes !== undefined ? { AssignmentNotes: assignmentNotes } : {}),
                     ...(changed ? { TaskStatus: 'Reassigned', CompletionDate: null, TechnicianSignature: null } : {}),
                 },
             });
             if (changed) {
                 await notify(tx, existing.ReportID, { id: employeeId, role: 'technician' },
                     'TaskAssigned', 'مهمة محوّلة إليك', 'تم تحويل مهمة صيانة إليك.');
             }
             // A rejected task remains Reopened until the new assignee accepts it.
             if (!['In Progress', 'Reopened'].includes(existing.report.CurrentStatus)) {
                 await tx.hAZARD_REPORT.update({
                     where: { ReportID: existing.ReportID },
                     data: {
                         CurrentStatus: 'In Progress',
                         statusHistory: {
                             create: { StatusName: 'In Progress' },
                         },
                     },
                 });
             }
             return tx.mAINTENANCE_TASK.findUnique({ where: { TaskID: taskId }, include: taskInclude });
         }, transactionOptions);
         return res.status(200).json({ message: 'Assignment updated', task });
     } catch (error) {
         return handleError(res, error, 'Failed to edit assignment');
     }
 });

 // ==========================================
 // 3. Update or Complete Maintenance Task
 // Assigned technician only
 // ==========================================

 router.patch(
     '/tasks/:taskId/complete',
     authorizeRoles('technician'),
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
                 technicianSignature,
             } = parseInput(completeTaskSchema, req.body);

             // Completion must be explicit. A draft update cannot close the task.
             const finalStatus = taskStatus || 'In Progress';
             const photos = [...new Set(photoUrls || [])];

             if (finalStatus === 'Completed' && photos.length === 0) {
               throw routeError(
                 400,
                 'An after-repair photo is required before completing the task',
               );
             }

             if (finalStatus === 'Completed' && !technicianSignature) {
                 throw routeError(400, 'Technician signature is required');
             }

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
                             TechnicianSignature:
                                 finalStatus === 'Completed' ? technicianSignature : null,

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

                     if (finalStatus === 'Completed') {
                         await notify(tx, existingTask.ReportID, SUPERVISORS,
                             'AwaitingInspection', 'إصلاح بانتظار الفحص', 'أنهى الفني الإصلاح وهو بانتظار اعتمادك.');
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
                 inspectionNotes,
                 evidence,
                 supervisorSignature,
                 reassignEmployeeId,
                 reassignmentDeadline,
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

                     if (!isApproved) {
                         const technician = await tx.tECHNICIAN.findUnique({
                             where: { EmployeeID: reassignEmployeeId },
                             select: { EmployeeID: true },
                         });
                         if (!technician) throw routeError(404, 'Technician not found');
                         if (new Date(reassignmentDeadline) <= new Date()) {
                             throw routeError(400, 'Reassignment deadline must be in the future');
                         }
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
                                 InspectionNotes: inspectionNotes || null,
                                 InspectedEmployeeID: task.EmployeeID,
                                 ReassignedEmployeeID: isApproved ? null : reassignEmployeeId,
                                 EvidenceMime: evidence.mimeType,
                                 SupervisorSignature: isApproved ? supervisorSignature : null,
                                 evidence: { create: { PhotoBase64: evidence.base64 } },
                             },
                             select: inspectionSelect,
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
                                 ? {
                                     CompletionDate: null,
                                     TechnicianSignature: null,
                                     EmployeeID: reassignEmployeeId,
                                     Deadline: new Date(reassignmentDeadline),
                                 }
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

                     const worker = { id: isApproved ? task.EmployeeID : reassignEmployeeId, role: 'technician' };
                     await notify(tx, task.ReportID, worker, isApproved ? 'RepairApproved' : 'TaskAssigned',
                         isApproved ? 'تم اعتماد الإصلاح' : 'مهمة أعيدت للإصلاح',
                         isApproved ? 'اعتمد المشرف إصلاحك.' : 'رُفض الإصلاح وأُسندت المهمة إليك.');
                     await notify(tx, task.ReportID, { id: task.report.StudentID, role: 'student' }, 'StatusUpdate',
                         isApproved ? 'تم إصلاح بلاغك' : 'أعيد فتح بلاغك',
                         isApproved ? 'اعتُمد الإصلاح. يمكنك الآن تقييمه.' : 'لم يُعتمد الإصلاح وسيعاد العمل عليه.');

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

 // Return one authenticated evidence image instead of embedding all images in lists.
 router.get('/tasks/:taskId/inspections/:inspectionId/photo',
     authorizeRoles('supervisor'), async (req, res) => {
         try {
             const { taskId } = parseInput(taskIdParamsSchema, { taskId: req.params.taskId });
             const inspectionId = Number(req.params.inspectionId);
             if (!Number.isInteger(inspectionId) || inspectionId <= 0 || inspectionId > 2147483647) {
                 throw routeError(400, 'Invalid inspection ID');
             }
             const inspection = await prisma.iNSPECTION.findFirst({
                 where: { TaskID: taskId, InspectionID: inspectionId },
                 select: { EvidenceMime: true, evidence: { select: { PhotoBase64: true } } },
             });
             if (!inspection?.evidence?.PhotoBase64) throw routeError(404, 'Inspection photo not found');
             return res.status(200).json({
                 mimeType: inspection.EvidenceMime, base64: inspection.evidence.PhotoBase64,
             });
         } catch (error) {
             return handleError(res, error, 'Failed to fetch inspection photo');
         }
     });

 module.exports = router;