self.addEventListener('push', (event) => {
  let data = { title: 'سلامتك', body: 'لديك إشعار جديد' };
  try { data = event.data.json(); } catch (_) {}
  event.waitUntil(self.registration.showNotification(data.title, {
    body: data.body, icon: '/icons/Icon-192.png', dir: 'rtl', lang: 'ar',
  }));
});

self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  event.waitUntil(clients.openWindow('/'));
});
