// نسخة احتياطية كاملة من قاعدة البيانات. الاستخدام: node scripts/backup_db.js
// تُحفظ خارج المشروع (في مجلد المستخدم) حتى لا تُرفع إلى GitHub.
require('dotenv').config();
const fs = require('fs');
const os = require('os');
const path = require('path');
const { execFileSync } = require('child_process');

function findTool(name) {
  const exe = process.platform === 'win32' ? `${name}.exe` : name;
  const root = 'C:\\Program Files\\PostgreSQL';
  if (process.platform === 'win32' && fs.existsSync(root)) {
    const versions = fs.readdirSync(root).sort((a, b) => Number(b) - Number(a));
    for (const v of versions) {
      const full = path.join(root, v, 'bin', exe);
      if (fs.existsSync(full)) return full;
    }
  }
  return exe;
}

try {
  if (!process.env.DATABASE_URL) throw new Error('DATABASE_URL غير موجود في ملف .env');
  const url = new URL(process.env.DATABASE_URL);
  const schema = url.searchParams.get('schema');
  url.search = ''; // pg_dump لا يقبل ?schema=
  const password = decodeURIComponent(url.password);
  url.password = '';

  const dir = path.join(os.homedir(), 'safe_campus_backups');
  fs.mkdirSync(dir, { recursive: true });
  const file = path.join(dir, `safe_campus_${new Date().toISOString().replace(/[:.]/g, '-')}.dump`);

  const args = ['--format=custom', `--file=${file}`, `--dbname=${url.href}`];
  if (schema) args.push(`--schema=${schema}`);
  execFileSync(findTool('pg_dump'), args, {
    stdio: 'inherit',
    env: { ...process.env, ...(password && { PGPASSWORD: password }) },
  });
  // يتأكد أن الملف قابل للقراءة قبل إعلان النجاح
  execFileSync(findTool('pg_restore'), ['--list', file], { stdio: 'ignore' });
  console.log(`تم حفظ النسخة الاحتياطية: ${file}`);
} catch (error) {
  console.error('فشل النسخ الاحتياطي:', error.message);
  process.exitCode = 1;
}
