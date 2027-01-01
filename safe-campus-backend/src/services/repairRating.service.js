'use strict';

class RatingError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

const ratingSelect = {
  ReportID: true, TaskID: true, Stars: true, Comment: true, CreatedAt: true,
};

const reportSelect = {
  ReportID: true, StudentID: true, CurrentStatus: true, DuplicateOfReportID: true,
  repairRating: { select: ratingSelect },
  maintenanceTasks: {
    select: {
      TaskID: true, TaskStatus: true,
      inspections: {
        orderBy: [{ InspectionDate: 'desc' }, { InspectionID: 'desc' }],
        take: 1,
        select: { FinalDecision: true, InspectionDate: true },
      },
    },
  },
};

function assertAccess(report, user, write = false) {
  if (!user || !['student', 'supervisor'].includes(user.role) ||
      (write && user.role !== 'student')) {
    throw new RatingError(403, 'Access denied');
  }
  // Return 404 for someone else's report, without disclosing whether it exists.
  if (!report || (user.role === 'student' &&
      (!report.StudentID || report.StudentID !== user.id))) {
    throw new RatingError(404, 'Report not found');
  }
}

function approvedTask(report) {
  if (report.DuplicateOfReportID || report.CurrentStatus !== 'Resolved') return null;
  const tasks = report.maintenanceTasks || [];
  // An active or unknown task cannot be considered a final repair.
  if (tasks.some(task => task.TaskStatus !== 'Verified')) return null;
  return tasks.filter(task => task.inspections?.[0]?.FinalDecision === 'Approved')
    .sort((a, b) => new Date(b.inspections[0].InspectionDate) -
        new Date(a.inspections[0].InspectionDate) || b.TaskID.localeCompare(a.TaskID))[0] || null;
}

function validateRating(body) {
  if (!body || typeof body !== 'object' || Array.isArray(body) ||
      Object.keys(body).some(key => !['stars', 'comment'].includes(key)) ||
      !Number.isInteger(body.stars) || body.stars < 1 || body.stars > 5 ||
      (body.comment !== undefined && typeof body.comment !== 'string') ||
      (body.comment?.length || 0) > 1000) {
    throw new RatingError(400, 'Provide an integer rating from 1 to 5 and at most 1000 comment characters');
  }
  return { stars: body.stars, comment: body.comment?.trim() || null };
}

async function getRating(db, reportId, user) {
  const report = await db.hAZARD_REPORT.findUnique({
    where: { ReportID: reportId }, select: reportSelect,
  });
  assertAccess(report, user);
  const eligible = Boolean(approvedTask(report));
  return {
    rating: report.repairRating || null,
    canRate: user.role === 'student' && eligible && !report.repairRating,
    eligible,
  };
}

async function submitRating(db, reportId, user, body) {
  if (!user || user.role !== 'student') throw new RatingError(403, 'Access denied');
  const { stars, comment } = validateRating(body);
  try {
    return await db.$transaction(async tx => {
      const report = await tx.hAZARD_REPORT.findUnique({
        where: { ReportID: reportId }, select: reportSelect,
      });
      assertAccess(report, user, true);
      if (report.repairRating) throw new RatingError(409, 'This report has already been rated');
      const task = approvedTask(report);
      if (!task) throw new RatingError(409, 'Only supervisor-approved repairs can be rated');
      return tx.rEPAIR_RATING.create({
        data: { ReportID: report.ReportID, TaskID: task.TaskID, Stars: stars, Comment: comment },
        select: ratingSelect,
      });
    }, { isolationLevel: 'Serializable' });
  } catch (error) {
    if (error.code === 'P2002') throw new RatingError(409, 'This report has already been rated');
    if (error.code === 'P2034') throw new RatingError(409, 'The report changed; reload and try again');
    throw error;
  }
}

module.exports = { RatingError, approvedTask, validateRating, getRating, submitRating };
