// نسخة احتياطية لبيانات كل الجداول بصيغة JSON، بدون الحاجة إلى pg_dump.
// الاستخدام من داخل safe-campus-backend: node scripts/backup_json.js
require('dotenv').config();
const fs = require('fs');
const os = require('os');
const path = require('path');
const prisma = require('../src/prisma');

async function main() {
  // معاملة واحدة حتى تكون كل الجداول من نفس اللحظة
  const tables = await prisma.$transaction(async (tx) => {
    const names = await tx.$queryRawUnsafe(
      "SELECT table_name::text AS name FROM information_schema.tables " +
      "WHERE table_schema = current_schema() AND table_type = 'BASE TABLE' ORDER BY 1",
    );
    const result = {};
    for (const { name } of names) {
      const quoted = `"${name.replace(/"/g, '""')}"`;
      const [row] = await tx.$queryRawUnsafe(
        `SELECT count(*)::int AS total, coalesce(json_agg(t), '[]')::text AS data FROM ${quoted} t`,
      );
      result[name] = { total: row.total, data: row.data };
    }
    return result;
  }, { isolationLevel: 'RepeatableRead', maxWait: 10000, timeout: 300000 });

  if (!Object.keys(tables).length) throw new Error('لم يتم العثور على أي جدول');

  const dir = path.join(os.homedir(), 'safe_campus_backups');
  fs.mkdirSync(dir, { recursive: true });
  const file = path.join(dir, `safe_campus_${new Date().toISOString().replace(/[:.]/g, '-')}.json`);

  // تُكتب البيانات كما أرجعها PostgreSQL حتى لا تتغير الأرقام الكبيرة أو العشرية
  const body = Object.entries(tables)
    .map(([name, { data }]) => `${JSON.stringify(name)}:${data}`)
    .join(',\n');
  fs.writeFileSync(file, `{${body}}`, 'utf8');

  // تحقق: الملف يُقرأ وعدد الصفوف مطابق
  const saved = JSON.parse(fs.readFileSync(file, 'utf8'));
  for (const [name, { total }] of Object.entries(tables)) {
    if (saved[name].length !== total) throw new Error(`عدد الصفوف غير مطابق في ${name}`);
    console.log(`${name}: ${total}`);
  }
  console.log(`تم حفظ النسخة الاحتياطية: ${file}`);
}

main()
  .catch((error) => {
    console.error('فشل النسخ الاحتياطي:', error.message);
    process.exitCode = 1;
  })
  .finally(() => prisma.$disconnect());
