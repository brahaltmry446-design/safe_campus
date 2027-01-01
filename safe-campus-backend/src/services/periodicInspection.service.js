const FREQUENCIES = Object.freeze(['Weekly', 'Monthly', 'Yearly']);
const MAX_PHOTO_BYTES = 768000;

class WorkflowError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

function parseDay(value) {
  if (typeof value !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(value)) return null;
  const date = new Date(value + 'T00:00:00.000Z');
  if (!Number.isFinite(date.getTime()) || date.toISOString().slice(0, 10) !== value ||
      date.getUTCFullYear() < 2000 || date.getUTCFullYear() > 9998) return null;
  return date;
}

function campusToday(now = new Date()) {
  const parts = new Intl.DateTimeFormat('en-CA', {
    timeZone: 'Asia/Amman', year: 'numeric', month: '2-digit', day: '2-digit',
  }).formatToParts(now);
  const data = Object.fromEntries(parts.map(p => [p.type, p.value]));
  return `${data.year}-${data.month}-${data.day}`;
}

function nextOccurrence(scheduled, anchor, frequency) {
  if (!FREQUENCIES.includes(frequency)) throw new WorkflowError(400, 'Unsupported frequency');
  const due = new Date(scheduled);
  const original = new Date(anchor || scheduled);
  if (!Number.isFinite(due.getTime()) || !Number.isFinite(original.getTime())) {
    throw new WorkflowError(400, 'Invalid schedule');
  }
  if (frequency === 'Weekly') {
    return new Date(Date.UTC(due.getUTCFullYear(), due.getUTCMonth(), due.getUTCDate() + 7));
  }
  const month = due.getUTCMonth() + (frequency === 'Monthly' ? 1 : 12);
  const first = new Date(Date.UTC(due.getUTCFullYear(), month, 1));
  const last = new Date(Date.UTC(first.getUTCFullYear(), first.getUTCMonth() + 1, 0)).getUTCDate();
  return new Date(Date.UTC(first.getUTCFullYear(), first.getUTCMonth(), Math.min(original.getUTCDate(), last)));
}

function scopeFor(user) {
  if (user.role === 'supervisor') return { SupervisorID: user.id };
  if (user.role === 'technician') return { EmployeeID: user.id };
  throw new WorkflowError(403, 'Access denied');
}

function validateResults(checklist, results) {
  if (!checklist.length || checklist.length !== results.length) {
    throw new WorkflowError(400, 'Complete every checklist item');
  }
  const expected = new Set(checklist.map(i => i.ItemID));
  for (const result of results) {
    if (!expected.delete(result.itemId) || !['Pass', 'Fail'].includes(result.result)) {
      throw new WorkflowError(400, 'Invalid or duplicate checklist result');
    }
    if (result.result === 'Fail' && !result.notes?.trim()) {
      throw new WorkflowError(400, 'Describe every failed checklist item');
    }
  }
  if (expected.size) throw new WorkflowError(400, 'Complete every checklist item');
}

function validPhoto(evidence) {
  if (!evidence || !['image/jpeg', 'image/png'].includes(evidence.mimeType)) return false;
  const b64 = evidence.base64;
  if (typeof b64 !== 'string' || b64.length > Math.ceil(MAX_PHOTO_BYTES / 3) * 4 ||
      b64.length % 4 !== 0 || !/^[A-Za-z0-9+/]+={0,2}$/.test(b64)) return false;
  const bytes = Buffer.from(b64, 'base64');
  if (bytes.length > MAX_PHOTO_BYTES || bytes.length < 16 || bytes.toString('base64') !== b64) return false;
  return evidence.mimeType === 'image/jpeg'
    ? bytes[0] === 255 && bytes[1] === 216 && bytes[2] === 255 &&
      bytes[bytes.length - 2] === 255 && bytes[bytes.length - 1] === 217
    : bytes.subarray(0, 8).equals(Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]));
}

module.exports = { FREQUENCIES, MAX_PHOTO_BYTES, WorkflowError, parseDay, campusToday,
  nextOccurrence, scopeFor, validateResults, validPhoto };
