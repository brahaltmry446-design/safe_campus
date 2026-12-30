const express = require('express');
const prisma = require('../prisma');
const { authorizeRoles } = require('../middleware/roleMiddleware');
const { RatingError, getRating, submitRating } = require('../services/repairRating.service');

const router = express.Router();

function route(handler) {
  return async (req, res) => {
    try {
      const reportId = req.params.reportId;
      if (typeof reportId !== 'string' || !reportId.trim() || reportId.length > 200) {
        throw new RatingError(400, 'Invalid report ID');
      }
      await handler(req, res, reportId);
    } catch (error) {
      if (error instanceof RatingError) return res.status(error.status).json({ message: error.message });
      console.error('Repair rating failed:', error.code || error.name);
      return res.status(500).json({ message: 'Unable to process repair rating' });
    }
  };
}

router.get('/:reportId', authorizeRoles('student', 'supervisor'), route(async (req, res, id) => {
  res.set('Cache-Control', 'no-store');
  res.json(await getRating(prisma, id, req.user));
}));
router.post('/:reportId', authorizeRoles('student'), route(async (req, res, id) => {
  res.set('Cache-Control', 'no-store');
  const rating = await submitRating(prisma, id, req.user, req.body);
  res.status(201).json({ rating, canRate: false, eligible: true });
}));

module.exports = router;
