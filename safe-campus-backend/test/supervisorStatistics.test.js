'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { dateWindow, aggregateStatistics, getSupervisorStatistics, StatisticsError } =
  require('../src/services/supervisorStatistics.service');

const now = new Date('2026-12-30T10:00:00.000Z');
const window = dateWindow(7, now);
const makeTask = (overrides = {}) => ({
  TaskID: 't1', EmployeeID: 'T1', TaskStatus: 'Verified',
  CompletionDate: new Date('2026-12-28T08:00:00Z'),
  technician: { FullName: 'أحمد', team: { TeamName: 'الصيانة' } },
  inspections: [{ FinalDecision: 'Approved', InspectionDate: new Date('2026-12-29T12:00:00Z') }],
  ...overrides,
});
const makeReport = (overrides = {}) => ({
  ReportID: 'r1', CurrentStatus: 'Resolved', RiskLevel: 'High', IsEmergency: false,
  SubmissionDate: new Date('2026-12-27T08:00:00Z'),
  location: { BuildingName: 'كلية الهندسة' }, category: { CategoryName: 'مبانٍ' },
  maintenanceTasks: [makeTask()], repairRating: { Stars: 4, TaskID: 't1' }, ...overrides,
});
const scheduled = (Status, date) => ({ Status, ScheduledDate: new Date(date + 'T00:00:00Z') });

test('Jordan calendar range includes today and uses Jordan midnight for reports', () => {
  const w = dateWindow(7, new Date('2026-12-29T22:30:00Z'));
  assert.equal(w.end, '2026-12-30');
  assert.equal(w.start, '2026-12-24');
  assert.equal(w.reportStart.toISOString(), '2026-12-23T21:00:00.000Z');
  assert.equal(w.periodicEnd.toISOString(), '2026-12-31T00:00:00.000Z');
  assert.throws(() => dateWindow(14), e => e instanceof StatisticsError && e.status === 400);
});

test('no records means zero counts and unavailable percentages/averages', () => {
  const result = aggregateStatistics([], [], window);
  assert.equal(result.reports.total, 0);
  assert.equal(result.reports.averageRepairHours, null);
  assert.equal(result.reports.resolutionRate, null);
  assert.equal(result.quality.average, null);
  assert.equal(result.periodic.completionRate, null);
  assert.equal(result.reports.trend.length, 7);
});

test('reports counted once, closure rate and status distribution reflect real records', () => {
  const pending = makeReport({ ReportID: 'r2', CurrentStatus: 'Pending', IsEmergency: true,
    RiskLevel: 'Critical', maintenanceTasks: [], repairRating: null });
  const result = aggregateStatistics([makeReport(), pending], [], window);
  assert.equal(result.reports.total, 2);
  assert.equal(result.reports.resolved, 1);
  assert.equal(result.reports.resolutionRate, 50);
  assert.equal(result.reports.emergency, 1);
  assert.equal(result.reports.statuses.reduce((sum, r) => sum + r.count, 0), 2);
  assert.equal(result.reports.trend.reduce((sum, r) => sum + r.count, 0), 2);
  assert.equal(result.reports.buildings[0].count, 2);
  assert.equal(result.reports.categories[0].count, 2);
});

test('GPS emergency pseudo-location is not counted as a university building', () => {
  const r = makeReport({ IsEmergency: true, location: { BuildingName: 'SOS Emergency' } });
  const result = aggregateStatistics([r], [], window);
  assert.equal(result.reports.emergency, 1);
  assert.deepEqual(result.reports.buildings, []);
});

test('repair average uses only approved final repair with valid completion, not review time', () => {
  const direct = makeReport({ ReportID: 'r2', maintenanceTasks: [], repairRating: null });
  const bad = makeReport({ ReportID: 'r3', maintenanceTasks: [makeTask({
    TaskID: 't3', CompletionDate: new Date('2026-12-26T00:00:00Z'),
  })], repairRating: null });
  const reopened = makeReport({ ReportID: 'r4', CurrentStatus: 'Reopened',
    maintenanceTasks: [makeTask({ TaskID: 't4', TaskStatus: 'Reassigned' })], repairRating: null });
  const result = aggregateStatistics([makeReport(), direct, bad, reopened], [], window);
  assert.equal(result.reports.repairSamples, 1);
  assert.equal(result.reports.approvedRepairs, 2);
  assert.equal(result.reports.averageRepairHours, 24);
});

test('rating attribution follows rated task, not arbitrary or current first technician', () => {
  const older = makeTask({ TaskID: 'old', EmployeeID: 'oldEmployee',
    technician: { FullName: 'قديم', team: { TeamName: 'قديم' } } });
  const result = aggregateStatistics([makeReport({ maintenanceTasks: [older, makeTask()] })], [], window);
  assert.equal(result.quality.average, 4);
  assert.equal(result.quality.stars[3].count, 1);
  assert.equal(result.technicians.find(t => t.employeeId === 'T1').averageRating, 4);
  assert.equal(result.technicians.find(t => t.employeeId === 'oldEmployee').averageRating, null);
});

test('periodic completion excludes cancellation and overdue uses Jordan calendar dates', () => {
  const result = aggregateStatistics([], [
    scheduled('Approved', '2026-12-25'), scheduled('Cancelled', '2026-12-24'),
    scheduled('Returned', '2026-12-28'), scheduled('Scheduled', '2026-12-30'),
    scheduled('Submitted', '2026-12-29'),
  ], window);
  assert.equal(result.periodic.total, 5);
  assert.equal(result.periodic.due, 4);
  assert.equal(result.periodic.completionRate, 25);
  assert.equal(result.periodic.overdue, 2);
});

test('longer periods are bucketed without dropping last day', () => {
  for (const days of [30, 90, 365]) {
    const w = dateWindow(days, now);
    const r = aggregateStatistics([makeReport({ SubmissionDate: now })], [], w);
    assert.equal(r.reports.trend[0].start, w.start);
    assert.equal(r.reports.trend.at(-1).end, w.end);
    assert.equal(r.reports.trend.at(-1).count, 1);
  }
});


const user = { role: 'supervisor', id: 'SUP1' };
function fixture(calls = []) {
  const read = (name, data) => async q => { calls.push({name, q}); return data; };
  return {
    hAZARD_REPORT: { findMany: read('reports', [makeReport()]) },
    mAINTENANCE_TASK: { findMany: read('repairs', [makeTask({ReportID: 'r1'})]) },
    rEPAIR_RATING: { findMany: read('quality', [{ReportID: 'r1', TaskID: 't1', Stars: 4}]) },
    pERIODIC_INSPECTION: { findMany: read('periodic', []) },
  };
}

test('only supervisor receives statistics; own periodic scope and minimal data', async () => {
  const calls = [];
  const db = fixture(calls);
  await assert.rejects(getSupervisorStatistics(db, { role: 'student', id: 'S1' }, 7, now),
    e => e.status === 403);
  assert.equal(calls.length, 0);
  const result = await getSupervisorStatistics(db, user, 7, now);
  assert.equal(result.reports.total, 1);
  assert.deepEqual(result.availability, {repairs: true, quality: true, periodic: true});
  const byName = Object.fromEntries(calls.map(({name,q})=>[name,q]));
  assert.equal(byName.reports.select.student, undefined);
  assert.equal(byName.reports.select.maintenanceTasks, undefined);
  assert.equal(byName.repairs.select.technician.select.Password, undefined);
  assert.deepEqual(byName.repairs.where.report.is, byName.reports.where);
  assert.deepEqual(byName.quality.where.report.is, byName.reports.where);
  assert.equal(byName.periodic.where.SupervisorID, 'SUP1');
  assert.deepEqual(byName.periodic.where.FrequencyType.in, ['Weekly', 'Monthly', 'Yearly']);
  assert.equal(byName.periodic.select.evidence, undefined);
  assert.equal(result.technicians[0].averageRating, 4);
  assert.equal(result.reports.averageRepairHours, 24);
  assert.equal(result.periodic.total, 0);
});

test('very large core periods fail explicitly instead of presenting partial results', async () => {
  const db = fixture();
  db.hAZARD_REPORT.findMany = async () => Array(20001).fill(null);
  await assert.rejects(getSupervisorStatistics(db, user, 365, now), e => e.status === 422);
});

test('absent rating table leaves core and repair data available, never pretends zero ratings', async () => {
  const db = fixture();
  db.rEPAIR_RATING.findMany = async () => { throw Object.assign(new Error('Missing table'), {code:'P2021'}); };
  const result = await getSupervisorStatistics(db, user, 7, now);
  assert.equal(result.reports.total, 1);
  assert.deepEqual(result.availability, {repairs: true, quality: false, periodic: true});
  assert.equal(result.quality.count, null);
  assert.equal(result.quality.average, null);
  assert.equal(result.technicians[0].ratings, null);
  assert.equal(result.reports.averageRepairHours, 24);
  assert.equal(result.periodic.total, 0);
});

test('missing task and periodic delegates leave valid core reports and ratings', async () => {
  const db = fixture();
  delete db.mAINTENANCE_TASK;
  delete db.pERIODIC_INSPECTION;
  const result = await getSupervisorStatistics(db, user, 7, now);
  assert.equal(result.reports.total, 1);
  assert.equal(result.reports.averageRepairHours, null);
  assert.equal(result.reports.repairSamples, null);
  assert.equal(result.periodic.total, null);
  assert.equal(result.quality.count, 1);
  assert.deepEqual(result.technicians, []);
  assert.deepEqual(result.availability, {repairs: false, quality: true, periodic: false});
});

test('empty available data is different from unavailable data; core failures propagate', async () => {
  const db = fixture();
  db.hAZARD_REPORT.findMany = async () => [];
  db.mAINTENANCE_TASK.findMany = async () => [];
  db.rEPAIR_RATING.findMany = async () => [];
  const result = await getSupervisorStatistics(db, user, 7, now);
  assert.equal(result.reports.total, 0);
  assert.equal(result.quality.count, 0);
  assert.equal(result.periodic.total, 0);
  assert.deepEqual(result.availability, {repairs: true, quality: true, periodic: true});
  db.hAZARD_REPORT.findMany = async () => { throw new Error('Core offline'); };
  await assert.rejects(getSupervisorStatistics(db, user, 7, now), /Core offline/);
});
