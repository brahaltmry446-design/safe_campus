'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const {
  RatingError, approvedTask, validateRating, getRating, submitRating,
} = require('../src/services/repairRating.service');

const student = { role: 'student', id: 'S1' };
const supervisor = { role: 'supervisor', id: 'SUP1' };
const technician = { role: 'technician', id: 'T1' };
const approved = (id = 'TSK-1', date = '2026-12-30') => ({
  TaskID: id, TaskStatus: 'Verified',
  inspections: [{ FinalDecision: 'Approved', InspectionDate: date }],
});
const report = overrides => ({
  ReportID: 'REP-1', StudentID: 'S1', CurrentStatus: 'Resolved',
  repairRating: null, maintenanceTasks: [approved()], ...overrides,
});
function fakeDb(initial, createError) {
  let stored = initial;
  let writes = 0;
  const db = {
    hAZARD_REPORT: {
      findUnique: async ({ where }) => stored?.ReportID === where.ReportID ? stored : null,
    },
    rEPAIR_RATING: {
      create: async ({ data }) => {
        writes++;
        if (createError) throw createError;
        if (stored.repairRating) throw Object.assign(new Error('Unique constraint'), { code: 'P2002' });
        const rating = { ...data, CreatedAt: new Date() };
        stored = { ...stored, repairRating: rating };
        return rating;
      },
    },
    $transaction: async (cb, options) => {
      assert.equal(options.isolationLevel, 'Serializable');
      return cb(db);
    },
    writes: () => writes,
  };
  return db;
}
const status = expected => error => error instanceof RatingError && error.status === expected;

test('rating validation accepts only integer 1–5 and optional short comment', () => {
  for (let stars = 1; stars <= 5; stars++) {
    assert.deepEqual(validateRating({ stars, comment: '  جيد  ' }), { stars, comment: 'جيد' });
  }
  assert.deepEqual(validateRating({ stars: 5 }), { stars: 5, comment: null });
  assert.deepEqual(validateRating({ stars: 4, comment: '   ' }), { stars: 4, comment: null });
  for (const body of [null, {}, { stars: 0 }, { stars: 6 }, { stars: 2.5 },
    { stars: '4' }, { stars: 3, comment: 'a'.repeat(1001) }, { stars: 3, comment: null },
    { stars: 3, studentId: 'S2' }, { stars: 3, TaskID: 'other' }]) {
    assert.throws(() => validateRating(body), status(400));
  }
});

test('only resolved report with latest approved verified task qualifies', () => {
  assert.equal(approvedTask(report()).TaskID, 'TSK-1');
  assert.equal(approvedTask(report({ CurrentStatus: 'Reopened' })), null);
  assert.equal(approvedTask(report({ CurrentStatus: 'Pending' })), null);
  assert.equal(approvedTask(report({ maintenanceTasks: [] })), null);
  assert.equal(approvedTask(report({ maintenanceTasks: [{ ...approved(), inspections: [] }] })), null);
  assert.equal(approvedTask(report({ maintenanceTasks: [{
    ...approved(), inspections: [{ FinalDecision: 'Rejected', InspectionDate: '2026-12-30' }],
  }] })), null);
  for (const TaskStatus of ['Assigned', 'In Progress', 'Reassigned', 'Completed']) {
    assert.equal(approvedTask(report({ maintenanceTasks: [approved(), { TaskID: 'active', TaskStatus }] })), null);
  }
});

test('latest verified repair chosen deterministically, not a prior technician task', () => {
  const tasks = [approved('older', '2026-12-29'), approved('newer', '2026-12-30')];
  assert.equal(approvedTask(report({ maintenanceTasks: tasks })).TaskID, 'newer');
});

test('owner may read eligibility; supervisor is read-only', async () => {
  const db = fakeDb(report());
  assert.deepEqual(await getRating(db, 'REP-1', student), { rating: null, canRate: true, eligible: true });
  assert.deepEqual(await getRating(db, 'REP-1', supervisor), { rating: null, canRate: false, eligible: true });
  await assert.rejects(getRating(db, 'REP-1', technician), status(403));
  await assert.rejects(getRating(db, 'REP-1', { role: 'student', id: 'S2' }), status(404));
  await assert.rejects(getRating(db, 'missing', student), status(404));
  await assert.rejects(getRating(fakeDb(report({ StudentID: null })), 'REP-1', student), status(404));
});

test('write uses authenticated owner and server-selected task; no repeat', async () => {
  const db = fakeDb(report());
  const rating = await submitRating(db, 'REP-1', student, { stars: 4, comment: '  تم الإصلاح  ' });
  assert.equal(rating.ReportID, 'REP-1');
  assert.equal(rating.TaskID, 'TSK-1');
  assert.equal(rating.Stars, 4);
  assert.equal(rating.Comment, 'تم الإصلاح');
  assert.equal((await getRating(db, 'REP-1', student)).canRate, false);
  assert.deepEqual((await getRating(db, 'REP-1', supervisor)).rating, rating);
  await assert.rejects(submitRating(db, 'REP-1', student, { stars: 5 }), status(409));
  assert.equal(db.writes(), 1);
});

test('reject supervisor, technician and other student writes before any insert', async () => {
  const db = fakeDb(report());
  for (const user of [supervisor, technician]) {
    await assert.rejects(submitRating(db, 'REP-1', user, { stars: 4 }), status(403));
  }
  await assert.rejects(submitRating(db, 'REP-1', { role: 'student', id: 'S2' }, { stars: 4 }), status(404));
  assert.equal(db.writes(), 0);
});

test('unapproved, direct closure and reopened report writes rejected', async () => {
  for (const data of [report({ CurrentStatus: 'Reopened' }), report({ maintenanceTasks: [] }),
    report({ maintenanceTasks: [{ ...approved(), TaskStatus: 'Completed' }] })]) {
    const db = fakeDb(data);
    assert.equal((await getRating(db, 'REP-1', student)).canRate, false);
    await assert.rejects(submitRating(db, 'REP-1', student, { stars: 5 }), status(409));
    assert.equal(db.writes(), 0);
  }
});

test('competing inserts are rejected as a conflict by database uniqueness', async () => {
  const db = fakeDb(report(), { code: 'P2002' });
  await assert.rejects(submitRating(db, 'REP-1', student, { stars: 3 }), status(409));
});

test('serializable conflict is surfaced without pretending rating was saved', async () => {
  const db = fakeDb(report(), { code: 'P2034' });
  await assert.rejects(submitRating(db, 'REP-1', student, { stars: 3 }), status(409));
});
