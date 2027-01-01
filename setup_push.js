'use strict';
// يشغَّل مرة واحدة من مجلد safe_campus:  node setup_push.js
const fs = require('fs');
const path = require('path');
const { execSync } = require('child_process');
const root = __dirname;
const file = (...p) => path.join(root, ...p);

function insert(target, marker, before, lines) {
  const text = fs.readFileSync(target, 'utf8');
  if (text.includes(marker)) return console.log('موجود مسبقاً:', path.basename(target));
  const match = text.match(before);
  if (!match) throw new Error('لم أجد مكان الإضافة في ' + target);
  const eol = text.includes('\r\n') ? '\r\n' : '\n';
  fs.writeFileSync(target + '.bak', text);
  fs.writeFileSync(target, text.slice(0, match.index) + lines.join(eol) + eol + text.slice(match.index));
  console.log('تم تعديل:', path.basename(target));
}

for (const needed of ['safe-campus-backend/src/services/push.js', 'web/push.js', 'web/push-sw.js', 'safe-campus-backend/src/app.js']) {
  if (!fs.existsSync(file(needed))) throw new Error('ملف ناقص: ' + needed + ' (فك الضغط داخل مجلد safe_campus)');
}

console.log('تنزيل مكتبة web-push ...');
execSync('npm install web-push@3.6.7', { cwd: file('safe-campus-backend'), stdio: 'inherit' });

insert(file('safe-campus-backend', 'src', 'app.js'), "services/push", /^[ \t]*app\.use\(\s*["']\/api\/auth["']/m, [
  "const push = require('./services/push');",
  'app.use(push.watch);',
  "app.use('/api/push', authenticateToken, push.router);",
  '',
]);
insert(file('web', 'index.html'), 'push.js', /^[ \t]*<script src="flutter_bootstrap\.js"/m, [
  '  <script src="push.js"></script>',
]);

const ignore = file('.gitignore');
const current = fs.existsSync(ignore) ? fs.readFileSync(ignore, 'utf8') : '';
if (!current.includes('push-data.json')) fs.appendFileSync(ignore, '\npush-data.json\n*.bak\n');

console.log('\n✅ انتهى. الآن: flutter build web ثم cd safe-campus-backend ثم npm start');
