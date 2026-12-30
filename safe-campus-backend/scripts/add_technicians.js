// يضيف فنيين تجريبيين لكل فئة. آمن للتشغيل أكثر من مرة ولا يعدّل الحسابات الموجودة.
// الاستخدام: node scripts/add_technicians.js "كلمة_المرور"
require('dotenv').config();
const prisma = require('../src/prisma');
const { hashPassword } = require('../src/utils/password');

const TECHNICIANS = {
  'كهرباء': [['1005', 'سامر يوسف'], ['1006', 'ليث محمود']],
  'صيانة عامة': [['1007', 'خالد سليم'], ['1008', 'يزن عادل']],
  'تكييف وتبريد': [['1009', 'مهند فارس'], ['1010', 'رامي نبيل']],
  'أمن والسلامة': [['1011', 'طارق زياد'], ['1012', 'أنس وليد']],
};

async function main() {
  const password = process.argv[2];
  if (!password || password.length < 8) {
    throw new Error('اكتبوا كلمة مرور من 8 خانات على الأقل بعد اسم الملف');
  }
  const hashed = await hashPassword(password);

  for (const [teamName, people] of Object.entries(TECHNICIANS)) {
    let team = await prisma.mAINTENANCE_TEAM.findFirst({
      where: { TeamName: teamName },
    });
    if (!team) {
      team = await prisma.mAINTENANCE_TEAM.create({ data: { TeamName: teamName } });
    }

    for (const [id, name] of people) {
      const existing = await prisma.tECHNICIAN.findUnique({
        where: { EmployeeID: id },
      });
      if (existing) {
        console.log(`موجود مسبقاً، لم يتغير: ${id} ${existing.FullName}`);
        continue;
      }
      await prisma.tECHNICIAN.create({
        data: { EmployeeID: id, FullName: name, TeamID: team.TeamID, Password: hashed },
      });
      console.log(`تمت الإضافة: ${id} ${name} (${teamName})`);
    }
  }
}

main()
  .catch((error) => {
    console.error(error.message);
    process.exitCode = 1;
  })
  .finally(() => prisma.$disconnect());