'use strict';
const {test} = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const {EventEmitter} = require('node:events');
const path = require('node:path');

// Exercise the actual push middleware without network, VAPID credentials
// or real subscriptions. Capture only the messages the backend would send.
test('merged push watcher sends SOS and ordinary report alerts, but never a second grouped alert', async () => {
  const messages = [];
  const fakeData = {keys: {publicKey: 'test-public', privateKey: 'test-private'},
    devices: [{endpoint: 'https://example.invalid/push', keys: {}}], subject: 'https://example.invalid'};
  const context = {
    __dirname: '/fake/services', process: {env: {}}, console,
    module: {exports: {}},
    require(name) {
      if (name === 'fs') return {readFileSync: () => JSON.stringify(fakeData)};
      if (name === 'path') return path;
      if (name === 'express') return {Router: () => ({use(){}, get(){}, post(){}})};
      if (name === 'web-push') return {sendNotification: async (_, payload) => messages.push(JSON.parse(payload))};
      throw new Error('Unexpected dependency: ' + name);
    },
  };
  vm.runInNewContext(fs.readFileSync(path.join(__dirname, '../src/services/push.js'), 'utf8'), context);
  const {watch} = context.module.exports;
  async function request(url, {grouped = false, status = 201, body, method = 'POST'} = {}) {
    const res = Object.assign(new EventEmitter(), {statusCode: status, locals: {groupedDuplicate: grouped}});
    const req = {originalUrl: url, method};
    watch(req, res, () => {req.body = body;});
    res.emit('finish');
    await new Promise(resolve => setImmediate(resolve));
  }
  await request('/api/reports', {grouped: true});
  await request('/api/reports', {status: 400});
  assert.equal(messages.length, 0);
  await request('/api/reports');
  assert.equal(messages.length, 1);
  assert.ok(!messages[0].sos);
  await request('/api/sos', {body: {alertType: 'medical'}});
  await request('/api/sos/voice');
  assert.equal(messages.length, 3);
  assert.equal(messages[1].sos, true);
  assert.match(messages[1].body, /حالة طبية/);
  assert.equal(messages[2].sos, true);
  await request('/api/admin/students');
  assert.equal(messages.length, 3);
});
