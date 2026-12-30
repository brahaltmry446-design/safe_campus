const express = require('express');
const prisma = require('../prisma');
const { authorizeRoles } = require('../middleware/roleMiddleware');
const { DAYS, getSupervisorStatistics, StatisticsError } = require('../services/supervisorStatistics.service');

const router = express.Router();

router.get('/', authorizeRoles('supervisor'), async (req, res) => {
  try {
    const raw = req.query.days ?? '30';
    if (Object.keys(req.query).some(key => key !== 'days') ||
        typeof raw !== 'string' || !DAYS.some(days => String(days) === raw)) {
      return res.status(400).json({ message: 'Choose 7, 30, 90 or 365 days' });
    }
    res.set('Cache-Control', 'no-store');
    res.json(await getSupervisorStatistics(prisma, req.user, Number(raw)));
  } catch (error) {
    if (error instanceof StatisticsError) return res.status(error.status).json({ message: error.message });
    console.error('Supervisor statistics failed (core reports):', error.code || error.name);
    return res.status(500).json({ message: 'Unable to load statistics' });
  }
});

module.exports = router;
