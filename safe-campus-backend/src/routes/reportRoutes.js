const express = require('express');
const router = express.Router();
const prisma = require('../prisma');
const { randomUUID } = require('crypto');
const { authorizeRoles } = require('../middleware/roleMiddleware');

// ==========================================
// 1. جلب البلاغات حسب صلاحيات المستخدم
// ==========================================

router.get(
    '/',
    authorizeRoles('student', 'technician', 'supervisor'),
    async (req, res) => {
        try {
            const { studentId, status, isEmergency } = req.query;

            const where = {};
            let taskWhere = {};

            // صلاحيات الطالب
            if (req.user.role === 'student') {
                where.StudentID = req.user.id;
            }

            // صلاحيات موظف الصيانة
            else if (req.user.role === 'technician') {

                const technician = await prisma.tECHNICIAN.findUnique({
                    where: {
                        EmployeeID: req.user.id,
                    },
                    select: {
                        TeamID: true,
                    },
                });

                if (!technician || technician.TeamID == null) {
                    return res.status(403).json({
                        message: 'Technician account or team not found',
                    });
                }

                taskWhere = {
                    technician: {
                        TeamID: technician.TeamID,
                    },
                };

                where.maintenanceTasks = {
                    some: taskWhere,
                };
            }

            // صلاحيات المشرف
            else if (req.user.role === 'supervisor') {
                if (studentId) {
                    where.StudentID = String(studentId);
                }
            }

            // تصفية البلاغات حسب الحالة
            if (status) {
                where.CurrentStatus = String(status);
            }

            // تصفية بلاغات الطوارئ
            if (isEmergency !== undefined) {
                where.IsEmergency = isEmergency === 'true';
            }

            const reports = await prisma.hAZARD_REPORT.findMany({
                where,

                include: {
                    location: true,
                    category: true,

                    student: {
                        select: {
                            StudentID: true,
                            FullName: true,
                        },
                    },

                    photos: true,

                    statusHistory: {
                        orderBy: {
                            UpdatedAt: 'desc',
                        },
                    },

                    maintenanceTasks: {
                        where: taskWhere,

                        include: {
                            technician: {
                                select: {
                                    EmployeeID: true,
                                    FullName: true,
                                    TeamID: true,
                                },
                            },
                        },

                        orderBy: {
                            Deadline: 'desc',
                        },
                    },
                },

                orderBy: {
                    SubmissionDate: 'desc',
                },
            });

            return res.status(200).json(reports);

        } catch (error) {
            console.error('Error fetching reports:', error.name);

            return res.status(500).json({
                message: 'Failed to fetch reports',
            });
        }
    }
);


// ==========================================
// 2. إنشاء بلاغ جديد - الطالب فقط
// ==========================================

router.post(
    '/',
    authorizeRoles('student'),
    async (req, res) => {
        try {

            const {
                buildingName,
                floorLevel,
                roomOrDetails,
                categoryName,
                problemDescription,
                riskLevel,
                isEmergency,
                latitude,
                longitude,
                imageUrls,
            } = req.body;

            // التحقق من وجود حساب الطالب
            const student = await prisma.sTUDENT.findUnique({
                where: {
                    StudentID: req.user.id,
                },
                select: {
                    StudentID: true,
                },
            });

            if (!student) {
                return res.status(403).json({
                    message: 'Student account not found',
                });
            }

            // التحقق من قيمة الطوارئ
            if (
                isEmergency !== undefined &&
                typeof isEmergency !== 'boolean'
            ) {
                return res.status(400).json({
                    message: 'isEmergency must be a boolean',
                });
            }

            const emergency = isEmergency === true;

            // البحث عن الموقع
            let location = await prisma.lOCATION.findFirst({
                where: {
                    BuildingName: buildingName || 'غير محدد',
                    FloorLevel: floorLevel || 'غير محدد',
                    RoomOrDetails: roomOrDetails || 'موقع عام',
                },
            });

            // إنشاء الموقع إذا لم يكن موجوداً
            if (!location) {
                location = await prisma.lOCATION.create({
                    data: {
                        BuildingName: buildingName || 'غير محدد',
                        FloorLevel: floorLevel || 'غير محدد',
                        RoomOrDetails: roomOrDetails || 'موقع عام',
                    },
                });
            }

            // البحث عن تصنيف البلاغ
            let category = await prisma.hAZARD_CATEGORY.findFirst({
                where: {
                    CategoryName: categoryName || 'عام',
                },
            });

            // إنشاء التصنيف إذا لم يكن موجوداً
            if (!category) {
                category = await prisma.hAZARD_CATEGORY.create({
                    data: {
                        CategoryName: categoryName || 'عام',
                    },
                });
            }

            // توليد رقم فريد للبلاغ
            const reportId = `REP-${randomUUID()}`;

            // إنشاء البلاغ
            const newReport = await prisma.hAZARD_REPORT.create({
                data: {

                    ReportID: reportId,

                    // استخراج هوية الطالب من JWT
                    StudentID: req.user.id,

                    LocationID: location.LocationID,

                    CategoryID: category.CategoryID,

                    ProblemDescription:
                        problemDescription ||
                        (emergency
                            ? 'بلاغ طوارئ سريع'
                            : 'بدون وصف'),

                    RiskLevel: emergency
                        ? 'Critical'
                        : (riskLevel || 'Medium'),

                    IsEmergency: emergency,

                    Latitude: latitude ?? 0.0,

                    Longitude: longitude ?? 0.0,

                    CurrentStatus: 'Pending',

                    // إنشاء أول سجل لتتبع الحالة
                    statusHistory: {
                        create: {
                            StatusName: 'Pending',
                        },
                    },

                    // إضافة صور البلاغ
                    ...(Array.isArray(imageUrls) &&
                        imageUrls.length > 0
                        ? {
                            photos: {
                                create: imageUrls.map((url) => ({
                                    ImageURL: url,
                                })),
                            },
                        }
                        : {}),
                },

                include: {
                    location: true,
                    category: true,

                    student: {
                        select: {
                            StudentID: true,
                            FullName: true,
                        },
                    },

                    photos: true,
                    statusHistory: true,

                    maintenanceTasks: {
                        include: {
                            technician: {
                                select: {
                                    EmployeeID: true,
                                    FullName: true,
                                    TeamID: true,
                                },
                            },
                        },
                    },
                },
            });

            return res.status(201).json({
                message: 'Report submitted successfully',
                report: newReport,
            });

        } catch (error) {
            console.error('Error creating report:', error.name);

            return res.status(500).json({
                message: 'Failed to create report',
            });
        }
    }
);


// ==========================================
// 3. تحديث حالة البلاغ - المشرف فقط
// ==========================================

router.patch(
    '/:id/status',
    authorizeRoles('supervisor'),
    async (req, res) => {
        try {

            const { id } = req.params;
            const { status } = req.body;

            // حالات البلاغ المسموح بها
            const allowedStatuses = [
                'Pending',
                'In Progress',
                'Awaiting Inspection',
                'Resolved',
                'Reopened',
            ];

            // التحقق من الحالة المطلوبة
            if (!allowedStatuses.includes(status)) {
                return res.status(400).json({
                    message: 'Invalid report status',
                });
            }

            // البحث عن البلاغ
            const existingReport =
                await prisma.hAZARD_REPORT.findUnique({
                    where: {
                        ReportID: id,
                    },
                });

            if (!existingReport) {
                return res.status(404).json({
                    message: 'Report not found',
                });
            }

            // منع تكرار سجل الحالة دون تغيير
            const shouldAddHistory =
                existingReport.CurrentStatus !== status;

            // تحديث حالة البلاغ
            const updatedReport =
                await prisma.hAZARD_REPORT.update({
                    where: {
                        ReportID: id,
                    },

                    data: {
                        CurrentStatus: status,

                        ...(shouldAddHistory
                            ? {
                                statusHistory: {
                                    create: {
                                        StatusName: status,
                                    },
                                },
                            }
                            : {}),
                    },

                    include: {
                        statusHistory: true,
                    },
                });

            return res.status(200).json({
                message: 'Status updated successfully',
                report: updatedReport,
            });

        } catch (error) {
            console.error(
                'Error updating report status:',
                error.name
            );

            return res.status(500).json({
                message: 'Failed to update status',
            });
        }
    }
);

module.exports = router;