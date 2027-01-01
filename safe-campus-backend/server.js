 require('dotenv').config();
  const fs = require('fs');
 const path = require('path');
 const express = require('express');
 const app = require('./src/app');

  const PORT = process.env.PORT || 5000;
  const HOST = '0.0.0.0';

<<<<<<< HEAD
 app.listen(PORT, HOST, () => {
   console.log(`Server is running on http://localhost:${PORT}`);
 });
=======
  app.listen(PORT, HOST, () => {
    console.log(`Server is running on http://localhost:${PORT}`);
  });

 // يقدّم الموقع المبني والواجهة البرمجية من عنوان واحد على المنفذ 8081.
 // النفق (cloudflared) يعطيه رابط https يعمل على أي جهاز، والمايك يحتاج https.
 const webDir = path.join(__dirname, '..', 'build', 'web');

 if (fs.existsSync(webDir)) {
   app.set('trust proxy', 'loopback');
   const site = express();
   site.use(express.static(webDir));
   site.use(app);
   site.listen(8081, '127.0.0.1', () => {
     console.log('Web app is running on http://localhost:8081');
   });
 }
>>>>>>> main
