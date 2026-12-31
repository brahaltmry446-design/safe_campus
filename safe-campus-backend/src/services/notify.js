'use strict';

// المشرفون يشتركون في صندوق واحد، مثل إشعارات SOS.
const SUPERVISORS = { id: 'SUPERVISOR', role: 'supervisor' };

function entry(to, type, title, message) {
  return {
    ReceiverID: to.id, ReceiverRole: to.role, NotificationType: type,
    Title: title, MessageContent: message,
  };
}

// يُستدعى داخل نفس المعاملة، فلا يُحفظ إشعار لعملية فشلت.
function notify(db, reportId, to, type, title, message) {
  if (!to.id) return null; // بلاغ بلا طالب (SOS من فني مثلاً)
  return db.nOTIFICATION.create({
    data: { ReportID: reportId, ...entry(to, type, title, message) },
  });
}

module.exports = { SUPERVISORS, entry, notify };
