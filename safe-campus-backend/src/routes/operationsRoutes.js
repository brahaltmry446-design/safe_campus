 const express = require('express');
  const router = express.Router();
  const prisma = require('../prisma');
  const { z } = require('zod');
  const { Prisma } = require('@prisma/client');

  const { authorizeRoles } = require('../middleware/roleMiddleware');

  // ==========================================
  // Protect All Operations Routes
  // ==========================================
  router.use(authorizeRoles('supervisor'));

  const supervisorSelect = {
      SupervisorID: true,
      FullName: true,
  };

  // ==========================================
  // Zod Validation Schemas
  // ==========================================
  const idSchema = z.string().trim().min(1).max(100);
  const textSchema = z.string().trim().min(1).max(5000);
  const statusSchema = z.enum(['Draft', 'Approved']);
  const signatureSchema = z.string().trim().min(1).max(500000).nullable().optional();

  // ==========================================
  // Incident Report Validation
  // ==========================================
  const incidentQuerySchema = z.object({
      reportId: idSchema.optional(),
      supervisorId: idSchema.optional(),
      status: statusSchema.optional(),
  }).strict();

  const incidentCreateSchema = z.object({
      reportId: idSchema,
      rootCause: textSchema,
      actionsTaken: textSchema,
      impactAssessment: textSchema,
      preventiveRecommendations: textSchema,
      reportStatus: statusSchema.optional().default('Draft'),
      technicianSignature: signatureSchema,
      supervisorSignature: signatureSchema,
  }).strict().superRefine((data, ctx) => {
      if (data.reportStatus === 'Approved' && !data.supervisorSignature) {
          ctx.addIssue({
              code: 'custom',
              path: ['supervisorSignature'],
              message: 'Supervisor signature is required for approval',
          });
      }
  });

  const incidentApproveSchema = z.object({
      supervisorId: idSchema.optional(),
      technicianSignature: signatureSchema,
      supervisorSignature: signatureSchema,
  }).strict();

  // ==========================================
  // Validation Helper
  // ==========================================
  function validate(schema, value, res) {
      const result = schema.safeParse(value);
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

  function dedupeIncidentsByReportId(incidents) {
      const map = new Map();
      for (const item of incidents) {
          const key = String(item.ReportID);
          const existing = map.get(key);
          if (!existing) {
              map.set(key, item);
              continue;
          }
          const existingApproved = existing.ReportStatus === 'Approved';
          const currentApproved = item.ReportStatus === 'Approved';
          if (currentApproved && !existingApproved) {
              map.set(key, {
                  ...item,
                  TechnicianSignature: item.TechnicianSignature ?? existing.TechnicianSignature ?? null,
                  SupervisorSignature: item.SupervisorSignature ?? existing.SupervisorSignature ?? null,
              });
          } else {
              map.set(key, {
                  ...existing,
                  TechnicianSignature: existing.TechnicianSignature ?? item.TechnicianSignature ?? null,
                  SupervisorSignature: existing.SupervisorSignature ?? item.SupervisorSignature ?? null,
              });
          }
      }
      return Array.from(map.values());
  }

  // ==========================================
  // 1. Get Incident Reports (Deduplicated)
  // ==========================================
  router.get('/incidents', async (req, res) => {
      try {
          const query = validate(incidentQuerySchema, req.query, res);
          if (!query) return;

          const { reportId, supervisorId, status } = query;
          const where = {};
          if (reportId) where.ReportID = String(reportId);
          if (supervisorId) where.SupervisorID = String(supervisorId);
          if (status) where.ReportStatus = String(status);

          const incidents = await prisma.iNCIDENT_REPORT.findMany({
              where,
              include: {
                  report: {
                      include: {
                          location: true,
                          category: true,
                          maintenanceTasks: {
                              orderBy: { Deadline: 'desc' },
                              take: 1,
                              include: {
                                  consumedParts: true,
                                  inspections: {
                                      where: { FinalDecision: 'Approved' },
                                      orderBy: { InspectionDate: 'desc' },
                                      take: 1,
                                      select: { SupervisorSignature: true },
                                  },
                                  technician: {
                                      select: {
                                          EmployeeID: true,
                                          FullName: true,
                                      },
                                  },
                              },
                          },
                      },
                  },
                  supervisor: {
                      select: supervisorSelect,
                  },
              },
              orderBy: {
                  IncidentReportID: 'desc',
              },
          });

          const deduped = dedupeIncidentsByReportId(incidents);

          const formatted = deduped.map((item) => {
              const latestTask = item.report?.maintenanceTasks?.[0] ?? null;
              return {
                  ...item,
                  TechnicianSignature:
                      item.TechnicianSignature ?? latestTask?.TechnicianSignature ?? null,
                  assignedWorker: latestTask?.technician?.FullName ?? 'غير محدد',
                  SupervisorSignature:
                      latestTask?.inspections?.[0]?.SupervisorSignature ??
                      (item.SupervisorSignature?.startsWith('iVBOR') ? item.SupervisorSignature : null),
                  CategoryName: item.report?.category?.CategoryName ?? null,
                  SubmissionDate: item.report?.SubmissionDate ?? null,
                  closingDate: item.ApprovedAt ?? item.report?.SubmissionDate ?? null,
              };
          });

          return res.status(200).json(formatted);
      } catch (error) {
          console.error('Error fetching incidents:', error.name);
          return res.status(500).json({
              message: 'Failed to fetch incident reports',
          });
      }
  });

  // ==========================================
  // 2. Create or Update Incident Report (No Duplicates)
  // ==========================================
  router.post('/incidents', async (req, res) => {
      try {
          const data = validate(incidentCreateSchema, req.body, res);
          if (!data) return;

          const {
              reportId,
              rootCause,
              actionsTaken,
              impactAssessment,
              preventiveRecommendations,
              reportStatus: status,
              technicianSignature,
              supervisorSignature,
          } = data;

          const supervisor = await prisma.sUPERVISOR.findUnique({
              where: { SupervisorID: req.user.id },
              select: supervisorSelect,
          });
          if (!supervisor) {
              return res.status(403).json({ message: 'Supervisor account not found' });
          }

          const report = await prisma.hAZARD_REPORT.findUnique({
              where: { ReportID: reportId },
              select: { ReportID: true, DuplicateOfReportID: true },
          });
          if (!report) {
              return res.status(404).json({ message: 'Hazard report not found' });
          }
          if (report.DuplicateOfReportID) {
              return res.status(409).json({ message: 'Use the primary report or separate this submission first' });
          }

          const incident = await prisma.$transaction(async (tx) => {
              const existingList = await tx.iNCIDENT_REPORT.findMany({
                  where: { ReportID: reportId },
                  orderBy: { IncidentReportID: 'desc' },
              });

              const approvedExisting = existingList.find((r) => r.ReportStatus === 'Approved');
              if (approvedExisting) {
                  const err = new Error('Incident report is already approved');
                  err.status = 409;
                  throw err;
              }

              const latestExisting = existingList[0];
              const nextApprovedAt = status === 'Approved' ? new Date() : null;

              const includeClause = {
                  supervisor: { select: supervisorSelect },
                  report: {
                      include: {
                          location: true,
                          category: true,
                          maintenanceTasks: {
                              orderBy: { Deadline: 'desc' },
                              take: 1,
                              include: {
                                  consumedParts: true,
                                  inspections: {
                                      where: { FinalDecision: 'Approved' },
                                      orderBy: { InspectionDate: 'desc' },
                                      take: 1,
                                      select: { SupervisorSignature: true },
                                  },
                                  technician: {
                                      select: {
                                          EmployeeID: true,
                                          FullName: true,
                                      },
                                  },
                              },
                          },
                      },
                  },
              };

              if (latestExisting) {
                  return tx.iNCIDENT_REPORT.update({
                      where: { IncidentReportID: latestExisting.IncidentReportID },
                      data: {
                          SupervisorID: req.user.id,
                          RootCause: rootCause,
                          ActionsTaken: actionsTaken,
                          ImpactAssessment: impactAssessment,
                          PreventiveRecommendations: preventiveRecommendations,
                          ReportStatus: status,
                          SupervisorSignature:
                              supervisorSignature ?? latestExisting.SupervisorSignature ?? null,
                          ApprovedAt: nextApprovedAt,
                      },
                      include: includeClause,
                  });
              }

              return tx.iNCIDENT_REPORT.create({
                  data: {
                      ReportID: reportId,
                      SupervisorID: req.user.id,
                      RootCause: rootCause,
                      ActionsTaken: actionsTaken,
                      ImpactAssessment: impactAssessment,
                      PreventiveRecommendations: preventiveRecommendations,
                      ReportStatus: status,
                      SupervisorSignature: supervisorSignature || null,
                      ApprovedAt: nextApprovedAt,
                  },
                  include: includeClause,
              });
          }, { isolationLevel: Prisma.TransactionIsolationLevel.Serializable });

          const latestTask = incident.report?.maintenanceTasks?.[0] ?? null;

          return res.status(201).json({
              message: 'Incident report saved successfully',
              incident: {
                  ...incident,
                  TechnicianSignature:
                      incident.TechnicianSignature ?? latestTask?.TechnicianSignature ?? null,
                  assignedWorker: latestTask?.technician?.FullName ?? 'غير محدد',
                  CategoryName: incident.report?.category?.CategoryName ?? null,
                  SubmissionDate: incident.report?.SubmissionDate ?? null,
                  closingDate: incident.ApprovedAt ?? incident.report?.SubmissionDate ?? null,
              },
          });
      } catch (error) {
          if (error.status === 409 || error.code === 'P2034') {
              return res.status(409).json({
                  message: error.message || 'Concurrent update. Refresh and retry.',
              });
          }
          console.error('Error creating incident:', error.name);
          return res.status(500).json({
              message: 'Failed to create incident report',
          });
      }
  });

  // ==========================================
  // 2b. Approve Incident Report
  // ==========================================
  router.patch('/incidents/:id/approve', async (req, res) => {
      try {
          const idResult = idSchema.safeParse(req.params.id);
          if (!idResult.success) {
              return res.status(400).json({ message: 'Invalid report ID' });
          }

          const body = validate(incidentApproveSchema, req.body ?? {}, res);
          if (!body) return;

          const reportId = idResult.data;

          const supervisor = await prisma.sUPERVISOR.findUnique({
              where: { SupervisorID: req.user.id },
              select: supervisorSelect,
          });
          if (!supervisor) {
              return res.status(403).json({ message: 'Supervisor account not found' });
          }

          const outcome = await prisma.$transaction(async (tx) => {
              const existing = await tx.iNCIDENT_REPORT.findFirst({
                  where: { ReportID: reportId },
                  orderBy: { IncidentReportID: 'desc' },
                  include: {
                      supervisor: { select: supervisorSelect },
                      report: {
                          include: {
                              location: true,
                              category: true,
                              maintenanceTasks: {
                                  orderBy: { Deadline: 'desc' },
                                  take: 1,
                                  include: {
                                      consumedParts: true,
                                      inspections: {
                                          where: { FinalDecision: 'Approved' },
                                          orderBy: { InspectionDate: 'desc' },
                                          take: 1,
                                          select: { SupervisorSignature: true },
                                      },
                                      technician: {
                                          select: {
                                              EmployeeID: true,
                                              FullName: true,
                                          },
                                      },
                                  },
                              },
                          },
                      },
                  },
              });

              if (!existing) {
                  return { code: 404, message: 'Incident report not found' };
              }

              const latestTask = existing.report?.maintenanceTasks?.[0] ?? null;
              const resolvedTechSig =
                  body.technicianSignature ??
                  existing.TechnicianSignature ??
                  latestTask?.TechnicianSignature ??
                  null;

              if (existing.ReportStatus === 'Approved') {
                  return {
                      incident: {
                          ...existing,
                          TechnicianSignature: resolvedTechSig,
                          assignedWorker: latestTask?.technician?.FullName ?? 'غير محدد',
                          ApprovedAt: existing.ApprovedAt ?? new Date(),
                          CategoryName: existing.report?.category?.CategoryName ?? null,
                          SubmissionDate: existing.report?.SubmissionDate ?? null,
                          closingDate: existing.ApprovedAt ?? existing.report?.SubmissionDate ?? null,
                      },
                  };
              }

              const approvedAt = new Date();
              const updated = await tx.iNCIDENT_REPORT.update({
                  where: { IncidentReportID: existing.IncidentReportID },
                  data: {
                      ReportStatus: 'Approved',
                      SupervisorID: req.user.id,
                      SupervisorSignature:
                          latestTask?.inspections?.[0]?.SupervisorSignature ||
                          body.supervisorSignature ||
                          existing.SupervisorSignature ||
                          null,
                      ApprovedAt: approvedAt,
                  },
                  include: {
                      supervisor: { select: supervisorSelect },
                      report: {
                          include: {
                              location: true,
                              category: true,
                              maintenanceTasks: {
                                  orderBy: { Deadline: 'desc' },
                                  take: 1,
                                  include: {
                                      consumedParts: true,
                                      inspections: {
                                          where: { FinalDecision: 'Approved' },
                                          orderBy: { InspectionDate: 'desc' },
                                          take: 1,
                                          select: { SupervisorSignature: true },
                                      },
                                      technician: {
                                          select: {
                                              EmployeeID: true,
                                              FullName: true,
                                          },
                                      },
                                  },
                              },
                          },
                      },
                  },
              });

              const updatedTask = updated.report?.maintenanceTasks?.[0] ?? null;

              return {
                  incident: {
                      ...updated,
                      TechnicianSignature:
                          updated.TechnicianSignature ?? updatedTask?.TechnicianSignature ?? null,
                      assignedWorker: updatedTask?.technician?.FullName ?? 'غير محدد',
                      CategoryName: updated.report?.category?.CategoryName ?? null,
                      SubmissionDate: updated.report?.SubmissionDate ?? null,
                      closingDate: updated.ApprovedAt ?? updated.report?.SubmissionDate ?? null,
                  },
              };
          }, { isolationLevel: Prisma.TransactionIsolationLevel.Serializable });

          if (outcome.code) {
              return res.status(outcome.code).json({ message: outcome.message });
          }

          return res.status(200).json({
              message: 'Incident report approved successfully',
              incident: outcome.incident,
          });
      } catch (error) {
          if (error.code === 'P2034') {
              return res.status(409).json({ message: 'Concurrent update. Refresh and retry.' });
          }
          console.error('Error approving incident:', error.name);
          return res.status(500).json({ message: 'Failed to approve incident report' });
      }
  });

  // The former supervisor-only endpoint uses the same validated workflow.
  router.use('/periodic-inspections', require('./periodicInspectionRoutes'));

  module.exports = router;
