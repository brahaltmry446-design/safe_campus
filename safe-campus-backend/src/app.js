const express = require('express');
const cors = require('cors');
const helmet = require('helmet');
const prisma = require('./prisma');

const { authenticateToken } = require('./middleware/authMiddleware');

const authRoutes = require('./routes/authRoutes');
const reportRoutes = require('./routes/reportRoutes');
const maintenanceRoutes = require('./routes/maintenanceRoutes');
const notificationRoutes = require('./routes/notificationRoutes');
const operationsRoutes = require('./routes/operationsRoutes');

const app = express();

// Security Middleware
app.disable('x-powered-by');

app.use(helmet());
app.use(cors());
app.use(express.json({ limit: '2mb' }));

// Public Health Check
app.get('/api/health', async (req, res) => {
    try {
        await prisma.$queryRaw`SELECT 1`;

        res.status(200).json({
            status: 'ok',
            database: 'connected',
            message: 'Safe Campus backend and PostgreSQL are running',
        });

    } catch (error) {
        console.error('Database health check failed:', error.name);

        res.status(500).json({
            status: 'error',
            database: 'disconnected',
            message: 'Database connection failed',
        });
    }
});

// Public Authentication Routes
app.use('/api/auth', authRoutes);

// Protected Routes
app.use('/api/reports', authenticateToken, reportRoutes);

app.use('/api/maintenance', authenticateToken, maintenanceRoutes);

app.use('/api/notifications', authenticateToken, notificationRoutes);

app.use('/api/operations', authenticateToken, operationsRoutes);

// Route Not Found
app.use((req, res) => {
    res.status(404).json({
        message: 'Route not found',
    });
});

// Global Error Handler
app.use((error, req, res, next) => {
    console.error('Server error:', error.name);

    if (res.headersSent) {
        return next(error);
    }

    const status = error.status === 400
        ? 400
        : error.status === 413
            ? 413
            : 500;

    res.status(status).json({
        message: status === 400
            ? 'Invalid request'
            : status === 413
                ? 'Request is too large'
                : 'Internal server error',
    });
});

module.exports = app;