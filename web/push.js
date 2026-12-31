// زر «تفعيل الإشعارات» يظهر للمشرف فقط بعد تسجيل الدخول.
(() => {
  if (!('serviceWorker' in navigator) || !('PushManager' in window) || !('Notification' in window)) return;

  const realFetch = window.fetch.bind(window);
  let token = null;
  let publicKey = null;
  let button = null;

  const call = (path, body) => realFetch('/api/push/' + path, {
    method: body ? 'POST' : 'GET',
    headers: { Authorization: token, 'Content-Type': 'application/json' },
    body: body ? JSON.stringify(body) : undefined,
  });

  const worker = async () => {
    const reg = await navigator.serviceWorker.register('/push-sw.js', { scope: '/push/' });
    const starting = reg.installing || reg.waiting;
    if (!reg.active && starting) {
      await new Promise((done) => starting.addEventListener('statechange', () => {
        if (starting.state === 'activated') done();
      }));
    }
    return reg;
  };

  const hide = () => { if (button) button.remove(); button = null; };

  const register = async () => {
    const reg = await worker();
    const raw = atob(publicKey.replace(/-/g, '+').replace(/_/g, '/'));
    const sub = await reg.pushManager.getSubscription() || await reg.pushManager.subscribe({
      userVisibleOnly: true,
      applicationServerKey: Uint8Array.from(raw, (c) => c.charCodeAt(0)),
    });
    const res = await call('subscribe', { subscription: sub.toJSON(), origin: location.origin });
    if (!res.ok) throw new Error('subscribe ' + res.status);
  };

  const show = () => {
    if (button) return;
    button = document.createElement('button');
    button.textContent = '🔔 تفعيل إشعارات المشرف';
    button.style.cssText = 'position:fixed;left:50%;transform:translateX(-50%);bottom:24px;z-index:2147483647;'
      + 'background:#214d36;color:#fff;border:0;border-radius:24px;padding:14px 22px;'
      + 'font:bold 16px sans-serif;white-space:nowrap;box-shadow:0 4px 14px rgba(0,0,0,.35)';
    button.onclick = async () => {
      try {
        if (await Notification.requestPermission() !== 'granted') {
          alert('لم يتم السماح بالإشعارات. فعّلها من إعدادات الهاتف.');
          return;
        }
        await register();
        hide();
        alert('تم تفعيل إشعارات سلامتك ✅');
      } catch (error) {
        alert('تعذّر تفعيل الإشعارات: ' + error.message);
      }
    };
    document.body.appendChild(button);
  };

  let checked = null;
  const onLogin = async () => {
    const res = await call('key');
    if (!res.ok) return hide(); // ليس مشرفاً
    publicKey = (await res.json()).publicKey;
    if (Notification.permission === 'granted') {
      await register();
    } else {
      show();
    }
  };

  const onLogout = async () => {
    hide();
    const reg = await navigator.serviceWorker.getRegistration('/push/');
    const sub = reg && await reg.pushManager.getSubscription();
    if (sub && token) await call('unsubscribe', { endpoint: sub.endpoint });
    token = null;
    checked = null;
  };

  window.fetch = (input, init) => {
    try {
      const url = new URL(input instanceof Request ? input.url : input, location.href);
      if (url.origin === location.origin && url.pathname.startsWith('/api/')) {
        if (url.pathname === '/api/auth/logout') {
          onLogout().catch(() => {});
        } else {
          const headers = new Headers((init && init.headers) || (input instanceof Request ? input.headers : {}));
          const auth = headers.get('Authorization');
          if (auth) {
            token = auth;
            if (checked !== auth) {
              checked = auth;
              onLogin().catch(() => { checked = null; });
            }
          }
        }
      }
    } catch (_) {}
    return realFetch(input, init);
  };
})();
