'use strict';
const { campusToday, FREQUENCIES } = require('./periodicInspection.service');
const { approvedTask } = require('./repairRating.service');

const DAYS = Object.freeze([7, 30, 90, 365]);
const DAY = 86400000;
const MAX_ROWS = 20000;
const statusNames = ['Pending', 'In Progress', 'Awaiting Inspection', 'Resolved', 'Reopened', 'Other'];
const periodicNames = ['Scheduled', 'Returned', 'Submitted', 'Approved', 'Cancelled', 'Other'];
const risks = ['Low', 'Medium', 'High', 'Critical', 'Other'];

class StatisticsError extends Error {
  constructor(status, message) { super(message); this.status = status; }
}

const dayOf = date => new Date(date).toISOString().slice(0, 10);
const asDay = day => new Date(day + 'T00:00:00.000Z');
const offsetDay = (day, days) => dayOf(asDay(day).getTime() + days * DAY);
const parts = new Intl.DateTimeFormat('en-CA', {
  timeZone: 'Asia/Amman', year: 'numeric', month: '2-digit', day: '2-digit',
  hour: '2-digit', minute: '2-digit', second: '2-digit', hourCycle: 'h23',
});

// Convert a Jordan calendar midnight to its UTC instant without assuming a fixed offset.
function midnight(day) {
  const target = asDay(day).getTime();
  let guess = target;
  for (let i = 0; i < 3; i++) {
    const p = Object.fromEntries(parts.formatToParts(new Date(guess)).map(x => [x.type, x.value]));
    const local = Date.UTC(+p.year, +p.month - 1, +p.day, +p.hour, +p.minute, +p.second);
    guess += target - local;
  }
  return new Date(guess);
}

function dateWindow(days, now = new Date()) {
  if (!DAYS.includes(days)) throw new StatisticsError(400, 'Choose 7, 30, 90 or 365 days');
  const end = campusToday(now);
  const start = offsetDay(end, 1 - days);
  return { days, start, end, now, reportStart: midnight(start),
    reportEnd: now, periodicStart: asDay(start), periodicEnd: asDay(offsetDay(end, 1)) };
}

const counts = names => Object.fromEntries(names.map(name => [name, 0]));
const increment = (counter, name) => { counter[Object.hasOwn(counter, name) ? name : 'Other']++; };
const rows = counter => Object.entries(counter).map(([label, count]) => ({ label, count }));
const average = (sum, n) => n ? Math.round(sum / n * 10) / 10 : null;
const ratio = (n, total) => total ? Math.round(n * 1000 / total) / 10 : null;
function top(map, n = 6) {
  return [...map.entries()].map(([label, count]) => ({ label, count }))
    .sort((a, b) => b.count - a.count || a.label.localeCompare(b.label)).slice(0, n);
}
function bump(map, value) {
  const label = typeof value === 'string' ? value.trim() : '';
  if (label) map.set(label, (map.get(label) || 0) + 1);
}
function buckets(window) {
  const width = window.days === 7 ? 1 : window.days === 365 ? 30 : 7;
  return Array.from({ length: Math.ceil(window.days / width) }, (_, index) => ({
    start: offsetDay(window.start, index * width),
    end: offsetDay(window.start, Math.min(window.days - 1, (index + 1) * width - 1)),
    count: 0, resolved: 0,
  }));
}
const approved = task => task.TaskStatus === 'Verified' && task.inspections?.[0]?.FinalDecision === 'Approved';

function aggregateStatistics(reports, periodic, window) {
  const statuses = counts(statusNames), severity = counts(risks);
  const inspectionStatuses = counts(periodicNames);
  const buildings = new Map(), categories = new Map(), technicians = new Map();
  const trend = buckets(window);
  const stars = [0, 0, 0, 0, 0];
  let emergency = 0, repairHours = 0, repairSamples = 0, approvedRepairs = 0;
  let ratingSum = 0, ratingCount = 0, overdue = 0;
  const findTech = task => {
    if (!task?.EmployeeID) return null;
    if (!technicians.has(task.EmployeeID)) technicians.set(task.EmployeeID, {
      employeeId: task.EmployeeID,
      name: task.technician?.FullName || task.EmployeeID,
      team: task.technician?.team?.TeamName || '',
      totalTasks: 0, verifiedTasks: 0, awaitingInspection: 0, ratings: 0, ratingSum: 0,
    });
    return technicians.get(task.EmployeeID);
  };
  for (const report of reports) {
    increment(statuses, report.CurrentStatus);
    increment(severity, report.RiskLevel);
    if (report.IsEmergency) emergency++;
    const building = report.location?.BuildingName;
    // SOS GPS uses a synthetic location, not the name of a physical building.
    if (typeof building === 'string' && building.trim().toLowerCase() !== 'sos emergency') {
      bump(buildings, building);
    }
    bump(categories, report.category?.CategoryName);
    const dateParts = Object.fromEntries(parts.formatToParts(new Date(report.SubmissionDate)).map(p => [p.type, p.value]));
    const day = `${dateParts.year}-${dateParts.month}-${dateParts.day}`;
    const bucket = trend.find(b => day >= b.start && day <= b.end);
    if (bucket) { bucket.count++; if (report.CurrentStatus === 'Resolved') bucket.resolved++; }
    const tasks = report.maintenanceTasks || [];
    for (const task of tasks) {
      const tech = findTech(task);
      if (!tech) continue;
      tech.totalTasks++;
      if (approved(task)) tech.verifiedTasks++;
      if (task.TaskStatus === 'Completed') tech.awaitingInspection++;
    }
    const finalTask = approvedTask(report);
    if (finalTask) {
      approvedRepairs++;
      // Submission to documented technician completion, not supervisor review time.
      if (finalTask.CompletionDate) {
        const elapsed = new Date(finalTask.CompletionDate) - new Date(report.SubmissionDate);
        if (Number.isFinite(elapsed) && elapsed >= 0 &&
            new Date(finalTask.CompletionDate) <= window.now) {
          repairHours += elapsed / 3600000;
          repairSamples++;
        }
      }
    }
    const rating = report.repairRating;
    if (rating && Number.isInteger(rating.Stars) && rating.Stars >= 1 && rating.Stars <= 5) {
      ratingCount++;
      ratingSum += rating.Stars;
      stars[rating.Stars - 1]++;
      const tech = findTech(tasks.find(task => task.TaskID === rating.TaskID));
      if (tech) { tech.ratings++; tech.ratingSum += rating.Stars; }
    }
  }
  for (const item of periodic) {
    increment(inspectionStatuses, item.Status);
    if (['Scheduled', 'Returned', 'Submitted'].includes(item.Status) &&
        dayOf(item.ScheduledDate) < window.end) overdue++;
  }
  const due = periodic.length - inspectionStatuses.Cancelled;
  const people = [...technicians.values()].map(({ ratingSum, ...t }) => ({
    ...t, averageRating: average(ratingSum, t.ratings),
  })).sort((a, b) => b.verifiedTasks - a.verifiedTasks || b.totalTasks - a.totalTasks ||
    a.employeeId.localeCompare(b.employeeId));

  return {
    period: { days: window.days, start: window.start, end: window.end, timeZone: 'Asia/Amman' },
    generatedAt: window.now.toISOString(),
    reports: { total: reports.length, resolved: statuses.Resolved, emergency,
      resolutionRate: ratio(statuses.Resolved, reports.length), approvedRepairs,
      averageRepairHours: average(repairHours, repairSamples), repairSamples,
      statuses: rows(statuses), severity: rows(severity), trend,
      buildings: top(buildings), categories: top(categories) },
    quality: { count: ratingCount, average: average(ratingSum, ratingCount),
      stars: stars.map((count, index) => ({ stars: index + 1, count })) },
    technicians: people,
    periodic: { total: periodic.length, approved: inspectionStatuses.Approved,
      cancelled: inspectionStatuses.Cancelled, due, overdue,
      completionRate: ratio(inspectionStatuses.Approved, due), statuses: rows(inspectionStatuses) },
  };
}

const reportSelect = {
  ReportID: true, CurrentStatus: true, SubmissionDate: true, RiskLevel: true, IsEmergency: true,
  location: { select: { BuildingName: true } },
  category: { select: { CategoryName: true } },
};
const taskSelect = {
  ReportID: true, TaskID: true, EmployeeID: true, TaskStatus: true, CompletionDate: true,
  technician: { select: { FullName: true, team: { select: { TeamName: true } } } },
  inspections: { orderBy: [{ InspectionDate: 'desc' }, { InspectionID: 'desc' }], take: 1,
    select: { FinalDecision: true, InspectionDate: true } },
};

// The optional modules can be unavailable during a staggered deployment.
// A failed query is NOT an empty result, and must not hide valid core analytics.
async function optionalRows(name, read) {
  try {
    const result = await read();
    if (!Array.isArray(result) || result.length > MAX_ROWS) {
      console.warn('Statistics section unavailable:', name, 'ROW_LIMIT');
      return null;
    }
    return result;
  } catch (error) {
    console.warn('Statistics section unavailable:', name, error?.code || error?.name || 'ERROR');
    return null;
  }
}

async function getSupervisorStatistics(db, user, days, now = new Date()) {
  if (user?.role !== 'supervisor' || !user.id) throw new StatisticsError(403, 'Access denied');
  const window = dateWindow(days, now);
  const periodFilter = { DuplicateOfReportID: null, SubmissionDate: { gte: window.reportStart, lte: window.reportEnd } };

  // Core reports do not depend on the ratings, inspections, or maintenance relations.
  const reports = await db.hAZARD_REPORT.findMany({
    where: periodFilter, select: reportSelect, take: MAX_ROWS + 1,
  });
  if (reports.length > MAX_ROWS) {
    throw new StatisticsError(422, 'Choose a shorter period; too many records');
  }
  const [tasks, ratings, periodic] = await Promise.all([
    optionalRows('repairs', () => db.mAINTENANCE_TASK.findMany({
      where: { report: { is: periodFilter } }, select: taskSelect, take: MAX_ROWS + 1,
    })),
    optionalRows('quality', () => db.rEPAIR_RATING.findMany({
      where: { report: { is: periodFilter } },
      select: { ReportID: true, Stars: true, TaskID: true }, take: MAX_ROWS + 1,
    })),
    optionalRows('periodic', () => db.pERIODIC_INSPECTION.findMany({
      where: { SupervisorID: user.id, FrequencyType: { in: FREQUENCIES },
        ScheduledDate: { gte: window.periodicStart, lt: window.periodicEnd } },
      select: { Status: true, ScheduledDate: true }, take: MAX_ROWS + 1,
    })),
  ]);
  const byReport = new Map(reports.map(row => [row.ReportID, {
    ...row, maintenanceTasks: [], repairRating: null,
  }]));
  for (const task of tasks || []) byReport.get(task.ReportID)?.maintenanceTasks.push(task);
  for (const rating of ratings || []) {
    const report = byReport.get(rating.ReportID);
    if (report) report.repairRating = rating;
  }

  const result = aggregateStatistics([...byReport.values()], periodic || [], window);
  result.availability = { repairs: tasks !== null, quality: ratings !== null, periodic: periodic !== null };
  if (tasks === null) {
    result.reports.averageRepairHours = null;
    result.reports.repairSamples = null;
    result.reports.approvedRepairs = null;
    result.technicians = [];
  }
  if (ratings === null) {
    result.quality = { count: null, average: null, stars: [] };
    for (const tech of result.technicians) {
      tech.ratings = null;
      tech.averageRating = null;
    }
  }
  if (periodic === null) {
    result.periodic = { total: null, approved: null, cancelled: null, due: null,
      overdue: null, completionRate: null, statuses: [] };
  }
  return result;
}

module.exports = { StatisticsError, DAYS, dateWindow, aggregateStatistics, getSupervisorStatistics };
