const { PrismaClient } = require('@prisma/client');

const prisma = new PrismaClient({
    omit: {
        sTUDENT: {
            Password: true,
        },
        sUPERVISOR: {
            Password: true,
        },
        tECHNICIAN: {
            Password: true,
        },
    },
});

module.exports = prisma;