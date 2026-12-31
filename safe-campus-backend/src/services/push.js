'use strict';

// إشعارات «سلامتك» على هاتف المشرف حتى والتطبيق مغلق (Web Push).
// المفاتيح والأجهزة المشتركة تُحفظ في push-data.json (لا ترفعه على GitHub).
const fs = require('fs');
const path = require('path');
const express = require('express');
const webpush = require('web-push');

const FILE = process.env.PUSH_DATA_FILE || path.join(__dirname, '..', '..', 'push-data.json');

function load() {
  try {
    return JSON.parse(fs.readFileSync(FILE, 'utf8'));
  } catch (error) {
    if (error.code !== 'ENOENT') throw error;
    const data = { keys: webpush.generateVAPIDKeys(), devices: [] };
    save(data);
    return data;
  }
}

function save(data) {
  fs.writeFileSync(FILE, JSON.stringify(data, null, 2));
}

const router = express.Router();

router.use((req, res, next) => {
  if (req.user && req.user.role === 'supervisor') return next();
  return res.status(403).json({ message: 'Supervisors only' });
});

router.get('/key', (req, res) => res.json({ publicKey: load().keys.publicKey }));

router.post('/subscribe', (req, res) => {
  const { subscription, origin } = req.body || {};
  const ok = subscription && typeof subscription.endpoint === 'string'
    && subscription.endpoint.startsWith('https://')
    && subscription.keys && subscription.keys.p256dh && subscription.keys.auth
    && typeof origin === 'string' && origin.startsWith('https://');
  if (!ok) return res.status(400).json({ message: 'Invalid subscription' });
  const data = load();
  data.subject = origin;
  data.devices = data.devices.filter((d) => d.endpoint !== subscription.endpoint);
  data.devices.push({ endpoint: subscription.endpoint, keys: subscription.keys });
  save(data);
  return res.status(201).json({ message: 'Subscribed' });
});

router.post('/unsubscribe', (req, res) => {
  const data = load();
  data.devices = data.devices.filter((d) => d.endpoint !== (req.body || {}).endpoint);
  save(data);
  return res.json({ message: 'Unsubscribed' });
});

async function send(body) {
  const data = load();
  if (!data.devices.length) return;
  const options = {
    vapidDetails: { subject: data.subject, ...data.keys },
    TTL: 3600,
    urgency: 'high',
    timeout: 10000,
  };
  const payload = JSON.stringify({ title: 'سلامتك', body });
  const gone = [];
  await Promise.all(data.devices.map((device) =>
    webpush.sendNotification(device, payload, options).catch((error) => {
      if (error.statusCode === 404 || error.statusCode === 410) gone.push(device.endpoint);
      else console.error('Push failed:', error.statusCode || error.name, error.body || '');
    })));
  if (gone.length) {
    const fresh = load();
    fresh.devices = fresh.devices.filter((d) => !gone.includes(d.endpoint));
    save(fresh);
  }
}

function alertText(url) {
  if (/^\/api\/sos(\/voice)?\/?$/i.test(url)) return '🚨 نداء طوارئ SOS. افتح لوحة المشرف الآن.';
  if (/^\/api\/reports\/?$/i.test(url)) return '📋 وصل بلاغ جديد.';
  return null;
}

// يعمل بعد نجاح الطلب فقط، ولا يؤخر الرد ولا يُفشله.
function watch(req, res, next) {
  const text = req.method === 'POST' && alertText(req.originalUrl.split('?')[0]);
  if (text) {
    res.on('finish', () => {
      if (res.statusCode < 200 || res.statusCode >= 300) return;
      send(text).catch((error) => console.error('Push failed:', error.name));
    });
  }
  next();
}

module.exports = { router, watch };
