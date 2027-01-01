const test = require('node:test');
const assert = require('node:assert/strict');
const {
  FREQUENCIES, parseDay, campusToday, nextOccurrence, scopeFor,
  validateResults, validPhoto, WorkflowError,
} = require('../src/services/periodicInspection.service');

const day = d => d.toISOString().slice(0, 10);

test('only weekly, monthly and yearly frequencies are supported', () => {
  assert.deepEqual(FREQUENCIES, ['Weekly', 'Monthly', 'Yearly']);
  assert.throws(() => nextOccurrence(parseDay('2026-12-31'), null, 'Daily'), WorkflowError);
});

test('strict date parsing rejects rollover and non-calendar values', () => {
  assert.equal(parseDay('2027-02-29'), null);
  assert.equal(parseDay('2026-13-01'), null);
  assert.equal(parseDay('2026-1-2'), null);
  assert.equal(parseDay('2026-12-30T12:00:00Z'), null);
  assert.equal(day(parseDay('2028-02-29')), '2028-02-29');
});

test('campus calendar uses Jordan local date', () => {
  assert.equal(campusToday(new Date('2026-12-31T22:15:00Z')), '2027-01-01');
});

test('weekly recurrence goes across a year boundary without using completion date', () => {
  assert.equal(day(nextOccurrence(parseDay('2026-12-29'), null, 'Weekly')), '2027-01-05');
});

test('monthly recurrence preserves original calendar day after a shorter month', () => {
  const anchor = parseDay('2027-01-31');
  const feb = nextOccurrence(anchor, anchor, 'Monthly');
  assert.equal(day(feb), '2027-02-28');
  assert.equal(day(nextOccurrence(feb, anchor, 'Monthly')), '2027-03-31');
});

test('yearly recurrence preserves the leap-day anchor', () => {
  const anchor = parseDay('2028-02-29');
  let next = nextOccurrence(anchor, anchor, 'Yearly');
  assert.equal(day(next), '2029-02-28');
  for (let i = 0; i < 3; i++) next = nextOccurrence(next, anchor, 'Yearly');
  assert.equal(day(next), '2032-02-29');
});

test('list/evidence scope only permits creator or assigned technician', () => {
  assert.deepEqual(scopeFor({id:'sup-1', role:'supervisor'}), {SupervisorID:'sup-1'});
  assert.deepEqual(scopeFor({id:'tech-1', role:'technician'}), {EmployeeID:'tech-1'});
  assert.throws(() => scopeFor({id:'student-1', role:'student'}), WorkflowError);
});

test('checklist validates completeness, unique IDs, and failed-check notes', () => {
  const checklist = [{ItemID:4}, {ItemID:5}];
  const pass = {itemId:4, result:'Pass', notes:''};
  const fail = {itemId:5, result:'Fail', notes:'Door blocked'};
  assert.doesNotThrow(() => validateResults(checklist,[pass,fail]));
  assert.throws(() => validateResults(checklist,[pass]), WorkflowError);
  assert.throws(() => validateResults(checklist,[pass,pass]), WorkflowError);
  assert.throws(() => validateResults(checklist,[pass,{...fail,itemId:50}]), WorkflowError);
  assert.throws(() => validateResults(checklist,[pass,{...fail,notes:'  '}]), WorkflowError);
  assert.throws(() => validateResults(checklist,[pass,{...fail,result:'Pending'}]), WorkflowError);
});

test('evidence rejects empty, malformed and oversized content and mismatched MIME', () => {
  const jpeg = Buffer.concat([Buffer.from([255,216,255]), Buffer.alloc(18), Buffer.from([255,217])]).toString('base64');
  const png = Buffer.concat([Buffer.from([137,80,78,71,13,10,26,10]), Buffer.alloc(12)]).toString('base64');
  assert.equal(validPhoto({mimeType:'image/jpeg',base64:jpeg}), true);
  assert.equal(validPhoto({mimeType:'image/png',base64:png}), true);
  assert.equal(validPhoto({mimeType:'image/png',base64:jpeg}), false);
  assert.equal(validPhoto({mimeType:'image/jpeg',base64:''}), false);
  assert.equal(validPhoto({mimeType:'image/jpeg',base64:'not an image'}), false);
  assert.equal(validPhoto({mimeType:'image/jpeg',base64:jpeg+'='}), false);
  assert.equal(validPhoto({mimeType:'image/png',base64:Buffer.alloc(769000).toString('base64')}), false);
});
