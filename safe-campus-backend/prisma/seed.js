 const prisma = require('../src/prisma');

 async function main() {
   const teams = [
     'كهرباء',
     'صيانة عامة',
     'تكييف وتبريد',
     'أمن والسلامة',
   ];

   const teamMap = new Map();

   for (const teamName of teams) {
     let team = await prisma.mAINTENANCE_TEAM.findFirst({
       where: { TeamName: teamName },
     });

     if (!team) {
       team = await prisma.mAINTENANCE_TEAM.create({
         data: { TeamName: teamName },
       });
     }

     teamMap.set(teamName, team.TeamID);
   }

   const workers = [
     {
       EmployeeID: '1001',
       TeamID: teamMap.get('كهرباء'),
       FullName: 'أحمد خالد',
       Password: 'Password@123',
       CompletedTasksCount: 0,
     },
     {
       EmployeeID: '1002',
       TeamID: teamMap.get('صيانة عامة'),
       FullName: 'محمد عياد',
       Password: 'Password@123',
       CompletedTasksCount: 0,
     },
     {
       EmployeeID: '1003',
       TeamID: teamMap.get('تكييف وتبريد'),
       FullName: 'عمر حسن',
       Password: 'Password@123',
       CompletedTasksCount: 0,
     },
     {
       EmployeeID: '1004',
       TeamID: teamMap.get('أمن والسلامة'),
       FullName: 'إبراهيم طارق',
       Password: 'Password@123',
       CompletedTasksCount: 0,
     },
   ];

   for (const w of workers) {
     await prisma.tECHNICIAN.upsert({
       where: { EmployeeID: w.EmployeeID },
       update: {
         TeamID: w.TeamID,
         FullName: w.FullName,
       },
       create: w,
     });
   }

   console.log('Seeded maintenance teams and technicians successfully.');
 }

 main()
   .then(async () => {
     await prisma.$disconnect();
     process.exit(0);
   })
   .catch(async (e) => {
     console.error(e);
     await prisma.$disconnect();
     process.exit(1);
   });