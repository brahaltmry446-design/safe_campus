self.addEventListener('push', (event) => {
  let data = { title: 'سلامتك', body: 'لديك إشعار جديد' };
  try { data = event.data.json(); } catch (_) {}
  const options = { body: data.body, icon: '/icons/Icon-192.png', dir: 'rtl', lang: 'ar' };
  if (data.sos) {
    // يبقى ظاهراً ويهتز طويلاً (حسب دعم الجهاز)، وكل نداء ينبّه من جديد
    Object.assign(options, {
      tag: 'sos-' + Date.now(), renotify: true, requireInteraction: true, silent: false,
      vibrate: [600, 200, 600, 200, 600, 200, 1000],
    });
  }
  event.waitUntil(self.registration.showNotification(data.title, options));
});

self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  event.waitUntil(clients.openWindow('/'));
});
