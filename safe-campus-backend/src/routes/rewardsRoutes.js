const express = require('express');
const prisma = require('../prisma');
const { authorizeRoles } = require('../middleware/roleMiddleware');

const router = express.Router();

// النقاط تُمنح فقط للبلاغ الذي أُصلح واعتُمد، والمكرر لا يُحسب.
const NORMAL_POINTS = 10;
const EMERGENCY_POINTS = 20;
const TOP_COUNT = 5;

// لوحة الشرف تعرض الاسم الأول وأول حرف من الأخير حفاظاً على الخصوصية.
function shortName(fullName) {
  const parts = String(fullName || '').trim().split(/\s+/).filter(Boolean);
  if (parts.length === 0) return '—';
  if (parts.length === 1) return parts[0];
  return `${parts[0]} ${parts[parts.length - 1].charAt(0)}.`;
}

router.get('/', authorizeRoles('student', 'supervisor'), async (req, res) => {
  try {
    const rows = await prisma.hAZARD_REPORT.findMany({
      where: {
        StudentID: { not: null },
        DuplicateOfReportID: null,
        CurrentStatus: { in: ['Resolved', 'Closed'] },
      },
      select: { StudentID: true, IsEmergency: true },
    });

    const totals = new Map();
    for (const row of rows) {
      const entry = totals.get(row.StudentID)
        || { points: 0, reports: 0, emergencies: 0 };
      entry.points += row.IsEmergency ? EMERGENCY_POINTS : NORMAL_POINTS;
      entry.reports += 1;
      if (row.IsEmergency) entry.emergencies += 1;
      totals.set(row.StudentID, entry);
    }

    const ranked = [...totals.entries()].sort((a, b) =>
      b[1].points - a[1].points || String(a[0]).localeCompare(String(b[0])));
    const top = ranked.slice(0, TOP_COUNT);
    const myId = req.user.role === 'student' ? req.user.id : null;

    const students = await prisma.sTUDENT.findMany({
      where: { StudentID: { in: [...top.map(([id]) => id), ...(myId ? [myId] : [])] } },
      select: { StudentID: true, FullName: true },
    });
    const names = new Map(students.map((s) => [s.StudentID, s.FullName]));

    let me = null;
    if (myId) {
      const index = ranked.findIndex(([id]) => id === myId);
      me = {
        name: names.get(myId) || '',
        rank: index < 0 ? null : index + 1,
        ...(totals.get(myId) || { points: 0, reports: 0, emergencies: 0 }),
      };
    }

    return res.json({
      me,
      top: top.map(([id, value]) => ({
        name: shortName(names.get(id)),
        points: value.points,
        reports: value.reports,
        isMe: id === myId,
      })),
    });
  } catch (error) {
    console.error('Rewards error:', error);
    return res.status(500).json({ message: 'Failed to load rewards' });
  }
});

module.exports = router;
