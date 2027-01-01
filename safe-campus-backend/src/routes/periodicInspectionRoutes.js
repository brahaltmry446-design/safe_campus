const express = require('express');
const { z } = require('zod');
const prisma = require('../prisma');
const { authorizeRoles } = require('../middleware/roleMiddleware');
const {
  FREQUENCIES, WorkflowError, parseDay, campusToday, nextOccurrence,
  scopeFor, validateResults, validPhoto,
} = require('../services/periodicInspection.service');

const router = express.Router();
const transactionOptions = { maxWait: 10000, timeout: 20000 };
router.use(authorizeRoles('supervisor', 'technician'));

const intId = z.number().int().positive().max(2147483647);
const routeId = z.coerce.number().int().positive().max(2147483647);
const text = max => z.string().trim().min(1).max(max);
const optionalNotes = z.string().trim().max(2000).optional().default('');
const assignmentSchema = z.object({ teamId: intId, employeeId: text(100) }).strict();
const createSchema = z.object({
  inspectionTitle: text(200),
  frequencyType: z.enum(FREQUENCIES),
  scheduledDate: z.string().refine(value => parseDay(value) !== null, 'Use YYYY-MM-DD'),
  locationId: intId.optional(),
  newLocation: z.object({
    buildingName: text(200), floorLevel: text(100), roomOrDetails: text(200),
  }).strict().optional(),
  teamId: intId,
  employeeId: text(100),
  checklistItems: z.array(z.object({ criteriaName: text(500) }).strict()).min(1).max(30),
}).strict().refine(data => (data.locationId !== undefined) !== (data.newLocation !== undefined), {
  message: 'Choose an existing location or enter a new location',
});
const submissionSchema = z.object({
  results: z.array(z.object({
    itemId: intId, result: z.enum(['Pass', 'Fail']), notes: optionalNotes,
  }).strict()).min(1).max(30),
  executionNotes: optionalNotes,
  evidence: z.object({
    mimeType: z.enum(['image/jpeg', 'image/png']),
    base64: z.string().max(1024000),
  }).strict().refine(validPhoto, 'A valid JPEG or PNG site photo is required'),
}).strict();
const reviewSchema = z.object({
  decision: z.enum(['Approved', 'Returned']), notes: optionalNotes,
}).strict().refine(data => data.decision !== 'Returned' || data.notes.length > 0,
  'Explain why the inspection is being returned');
const querySchema = z.object({
  supervisorId: text(100).optional(),
  locationId: routeId.optional(),
  status: text(100).optional(),
}).strict();

const teamSelect = { TeamID: true, TeamName: true };
const technicianSelect = {
  EmployeeID: true, FullName: true, TeamID: true, team: { select: teamSelect },
};
const include = {
  location: true,
  supervisor: { select: { SupervisorID: true, FullName: true } },
  team: { select: teamSelect },
  technician: { select: technicianSelect },
  checklistItems: { orderBy: { ItemID: 'asc' } },
  evidence: { select: { MimeType: true } },
  next: { select: { PeriodicID: true, ScheduledDate: true } },
};

function decode(schema, value) {
  const parsed = schema.safeParse(value);
  if (!parsed.success) throw new WorkflowError(400,
    'Invalid data: ' + parsed.error.issues[0].message);
  return parsed.data;
}

function handle(action) {
  return async (req, res) => {
    try {
      await action(req, res);
    } catch (error) {
      if (error instanceof WorkflowError) {
        return res.status(error.status).json({ message: error.message });
      }
      if (error?.code === 'P2002' || error?.code === 'P2034') {
        return res.status(409).json({ message: 'Inspection changed. Refresh and retry.' });
      }
      console.error('Periodic inspection error:', error.name, error.code || '');
      return res.status(500).json({ message: 'Failed to process periodic inspection' });
    }
  };
}

async function ensureAssignment(db, data) {
  const technician = await db.tECHNICIAN.findUnique({
    where: { EmployeeID: data.employeeId }, select: technicianSelect,
  });
  if (!technician || technician.TeamID !== data.teamId) {
    throw new WorkflowError(400, 'Technician is not a member of the selected team');
  }
  return technician;
}

async function owned(db, req, id) {
  const row = await db.pERIODIC_INSPECTION.findFirst({
    where: { PeriodicID: id, ...scopeFor(req.user) }, include,
  });
  if (!row) throw new WorkflowError(404, 'Inspection not found');
  return row;
}

async function claim(db, req, row, data) {
  const where = {
    PeriodicID: row.PeriodicID, Status: row.Status,
    EmployeeID: row.EmployeeID, TeamID: row.TeamID, ...scopeFor(req.user),
  };
  const result = await db.pERIODIC_INSPECTION.updateMany({ where, data });
  if (result.count !== 1) throw new WorkflowError(409, 'Inspection changed. Refresh and retry.');
}

router.get('/options', authorizeRoles('supervisor'), handle(async (req, res) => {
  const [locations, teams, technicians] = await Promise.all([
    prisma.lOCATION.findMany({ orderBy: [{ BuildingName: 'asc' }, { LocationID: 'asc' }] }),
    prisma.mAINTENANCE_TEAM.findMany({ select: teamSelect, orderBy: { TeamName: 'asc' } }),
    prisma.tECHNICIAN.findMany({ select: technicianSelect, orderBy: { FullName: 'asc' } }),
  ]);
  res.json({ locations, teams, technicians });
}));

router.get('/', handle(async (req, res) => {
  const filters = decode(querySchema, req.query);
  const where = scopeFor(req.user);
  if (filters.supervisorId && req.user.role === 'supervisor' &&
      filters.supervisorId !== req.user.id) throw new WorkflowError(403, 'Access denied');
  if (filters.locationId !== undefined) where.LocationID = filters.locationId;
  if (filters.status) where.Status = filters.status;
  const rows = await prisma.pERIODIC_INSPECTION.findMany({
    where, include, orderBy: [{ ScheduledDate: 'asc' }, { PeriodicID: 'desc' }],
  });
  res.json(rows);
}));

router.post('/', authorizeRoles('supervisor'), handle(async (req, res) => {
  const data = decode(createSchema, req.body);
  if (data.scheduledDate < campusToday()) throw new WorkflowError(400, 'Choose today or a future date');
  const date = parseDay(data.scheduledDate);
  const inspection = await prisma.$transaction(async tx => {
    await ensureAssignment(tx, data);
    let location;
    if (data.locationId !== undefined) {
      location = await tx.lOCATION.findUnique({ where: { LocationID: data.locationId } });
      if (!location) throw new WorkflowError(404, 'Location not found');
    } else {
      const values = {
        BuildingName: data.newLocation.buildingName,
        FloorLevel: data.newLocation.floorLevel,
        RoomOrDetails: data.newLocation.roomOrDetails,
      };
      location = await tx.lOCATION.findFirst({ where: values }) ||
        await tx.lOCATION.create({ data: values });
    }
    return tx.pERIODIC_INSPECTION.create({
      data: {
        SupervisorID: req.user.id, LocationID: location.LocationID,
        InspectionTitle: data.inspectionTitle, FrequencyType: data.frequencyType,
        ScheduledDate: date, AnchorDate: date, Status: 'Scheduled',
        TeamID: data.teamId, EmployeeID: data.employeeId,
        checklistItems: { create: data.checklistItems.map(item => ({
          CriteriaName: item.criteriaName, CheckResult: 'Pending',
        })) },
      },
      include,
    });
  }, transactionOptions);
  res.status(201).json({ inspection });
}));

router.patch('/:id/assignment', authorizeRoles('supervisor'), handle(async (req, res) => {
  const id = decode(routeId, req.params.id);
  const data = decode(assignmentSchema, req.body);
  const inspection = await prisma.$transaction(async tx => {
    const row = await owned(tx, req, id);
    if (!['Scheduled', 'Returned'].includes(row.Status) || !FREQUENCIES.includes(row.FrequencyType) ||
        !row.checklistItems.length) throw new WorkflowError(409, 'Inspection cannot be reassigned');
    await ensureAssignment(tx, data);
    await claim(tx, req, row, { TeamID: data.teamId, EmployeeID: data.employeeId });
    return owned(tx, req, id);
  }, transactionOptions);
  res.json({ inspection });
}));

router.patch('/:id/submit', authorizeRoles('technician'), handle(async (req, res) => {
  const id = decode(routeId, req.params.id);
  const data = decode(submissionSchema, req.body);
  const inspection = await prisma.$transaction(async tx => {
    const row = await owned(tx, req, id);
    if (!['Scheduled', 'Returned'].includes(row.Status) || !FREQUENCIES.includes(row.FrequencyType)) {
      throw new WorkflowError(409, 'Inspection is not open for submission');
    }
    validateResults(row.checklistItems, data.results);
    await claim(tx, req, row, {
      Status: 'Submitted', SubmittedDate: new Date(),
      ExecutionNotes: data.executionNotes || null,
      ReviewedDate: null, ReviewNotes: null,
    });
    for (const item of data.results) {
      await tx.iNSPECTION_CHECKLIST_ITEM.update({
        where: { ItemID: item.itemId },
        data: { CheckResult: item.result, FindingNotes: item.notes || null },
      });
    }
    const evidence = { MimeType: data.evidence.mimeType, PhotoBase64: data.evidence.base64 };
    await tx.pERIODIC_INSPECTION_EVIDENCE.upsert({
      where: { PeriodicID: id },
      create: { PeriodicID: id, ...evidence }, update: evidence,
    });
    return owned(tx, req, id);
  }, transactionOptions);
  res.json({ inspection });
}));

router.patch('/:id/review', authorizeRoles('supervisor'), handle(async (req, res) => {
  const id = decode(routeId, req.params.id);
  const data = decode(reviewSchema, req.body);
  const result = await prisma.$transaction(async tx => {
    const row = await owned(tx, req, id);
    if (row.Status !== 'Submitted' || !row.evidence || !FREQUENCIES.includes(row.FrequencyType) ||
        !row.checklistItems.length || row.checklistItems.some(item =>
          !['Pass', 'Fail'].includes(item.CheckResult) ||
          (item.CheckResult === 'Fail' && !item.FindingNotes?.trim()))) {
      throw new WorkflowError(409, 'Inspection has not been fully submitted');
    }
    const now = new Date();
    const approved = data.decision === 'Approved';
    await claim(tx, req, row, {
      Status: data.decision, ReviewedDate: now, ReviewNotes: data.notes || null,
      ApprovedDate: approved ? now : null,
    });
    let next = null;
    if (approved) {
      // Do not silently assign a technician who has moved to another team.
      const technician = row.EmployeeID ? await tx.tECHNICIAN.findUnique({
        where: { EmployeeID: row.EmployeeID }, select: { TeamID: true },
      }) : null;
      const employeeId = technician && technician.TeamID === row.TeamID ? row.EmployeeID : null;
      next = await tx.pERIODIC_INSPECTION.create({
        data: {
          SupervisorID: row.SupervisorID, LocationID: row.LocationID,
          InspectionTitle: row.InspectionTitle, FrequencyType: row.FrequencyType,
          AnchorDate: row.AnchorDate || row.ScheduledDate,
          ScheduledDate: nextOccurrence(row.ScheduledDate, row.AnchorDate, row.FrequencyType),
          PreviousPeriodicID: id, Status: 'Scheduled',
          TeamID: row.TeamID, EmployeeID: employeeId,
          checklistItems: { create: row.checklistItems.map(item => ({
            CriteriaName: item.CriteriaName, CheckResult: 'Pending',
          })) },
        }, select: { PeriodicID: true, ScheduledDate: true, EmployeeID: true },
      });
    }
    return { inspection: await owned(tx, req, id), next };
  }, transactionOptions);
  res.json(result);
}));

router.patch('/:id/cancel', authorizeRoles('supervisor'), handle(async (req, res) => {
  const id = decode(routeId, req.params.id);
  const notes = decode(z.object({ notes: text(2000) }).strict(), req.body).notes;
  const inspection = await prisma.$transaction(async tx => {
    const row = await owned(tx, req, id);
    if (!['Scheduled', 'Returned'].includes(row.Status)) throw new WorkflowError(409, 'Inspection is not cancellable');
    await claim(tx, req, row, { Status: 'Cancelled', ReviewNotes: notes, ReviewedDate: new Date() });
    return owned(tx, req, id);
  }, transactionOptions);
  res.json({ inspection });
}));

router.get('/:id/photo', handle(async (req, res) => {
  const id = decode(routeId, req.params.id);
  // One scoped query so a reassignment cannot expose evidence to another technician.
  const row = await prisma.pERIODIC_INSPECTION.findFirst({
    where: { PeriodicID: id, ...scopeFor(req.user) },
    select: { evidence: { select: { MimeType: true, PhotoBase64: true } } },
  });
  if (!row?.evidence) throw new WorkflowError(404, 'Photo not found');
  res.set('Cache-Control', 'no-store');
  res.json({ mimeType: row.evidence.MimeType, base64: row.evidence.PhotoBase64 });
}));

module.exports = router;
