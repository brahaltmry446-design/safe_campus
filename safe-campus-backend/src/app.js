 const express = require('express');
 const cors = require('cors');
 const prisma = require('./prisma');
 const authRoutes = require('./routes/authRoutes');
 const reportRoutes = require('./routes/reportRoutes');
 const maintenanceRoutes = require('./routes/maintenanceRoutes');
 const notificationRoutes = require('./routes/notificationRoutes');
 const operationsRoutes = require('./routes/operationsRoutes');

 const app = express();

 app.use(cors());
 app.use(express.json());

 app.get('/api/health', async (req, res) => {
   try {
     await prisma.$queryRaw`SELECT 1`;
     res.status(200).json({
       status: 'ok',
       database: 'connected',
       message: 'Safe Campus backend and PostgreSQL are running',
     });
   } catch (error) {
     res.status(500).json({
       status: 'error',
       database: 'disconnected',
       error: error.message,
     });
   }
 });

 app.use('/api/auth', authRoutes);
 app.use('/api/reports', reportRoutes);
 app.use('/api/maintenance', maintenanceRoutes);
 app.use('/api/notifications', notificationRoutes);
 app.use('/api/operations', operationsRoutes);

 app.use((req, res) => {
   res.status(404).json({
     message: 'Route not found',
   });
 });

 module.exports = app;