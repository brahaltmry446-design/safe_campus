// للمشرف فقط: إشعارات الهاتف (بدون زر ظاهر)، وإنذار SOS بصفارة وشاشة حمراء والتطبيق مفتوح.
(() => {
  // بعض المتصفحات (سفاري بدون تثبيت) لا تدعم الإشعارات، لكن إنذار SOS يعمل فيها.
  const canPush = 'serviceWorker' in navigator && 'PushManager' in window && 'Notification' in window;

  const realFetch = window.fetch.bind(window);
  let token = null;
  let publicKey = null;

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

  // لا يوجد زر ظاهر: نطلب إذن الإشعارات مع أول لمسة للمشرف.
  // (المتصفح لا يسمح بطلب الإذن إلا أثناء لمسة من المستخدم.)
  let waiting = null;
  const stopAsking = () => {
    if (waiting) window.removeEventListener('click', waiting, true);
    waiting = null;
  };
  const askOnTouch = () => {
    if (waiting || Notification.permission !== 'default') return;
    waiting = async () => {
      stopAsking();
      try {
        if (await Notification.requestPermission() === 'granted') await register();
      } catch (_) {}
    };
    window.addEventListener('click', waiting, true);
  };

  // ---------- إنذار SOS ----------
  const FRESH_MS = 10 * 60 * 1000; // النداءات الأقدم لا تطلق الصفارة
  const seen = new Set();
  let siren = null;
  let overlay = null;
  let shownId = null;
  let poll = null;

  // عنصر الصوت العادي يعمل على الآيفون أكثر من Web Audio. المتصفح يسمح به
  // فقط بعد أن يُشغَّل مرة أثناء لمسة من المستخدم، لذلك نجهّزه مع أول لمسة.
  // التجهيز يتم بملف صامت تماماً، لأن كتم الصفارة لا يكفي على الآيفون.
  const SIREN = '/sos-siren.wav';
  const SILENCE = 'data:audio/wav;base64,UklGRmQGAABXQVZFZm10IBAAAAABAAEAQB8AAIA+AAACABAAZGF0YUAGAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';
  const sound = new Audio(SIREN);
  const useSiren = () => {
    if (sound.getAttribute('src') !== SIREN) sound.src = SIREN;
  };
  let unlocking = false;
  sound.loop = true;
  sound.preload = 'auto';
  let unlocked = false;

  // 'playback' يمنع الميكروفون على الآيفون، لذلك نستخدمه أثناء الإنذار فقط ثم نعيده.
  const audioMode = (type) => { if (navigator.audioSession) navigator.audioSession.type = type; };
  let notSupervisor = false;

  const ring = () => {
    audioMode('playback');
    useSiren();
    sound.play().then(() => { unlocked = true; }).catch(() => {});
    if (navigator.vibrate) navigator.vibrate([500, 200, 500]);
  };

  const unlockAudio = () => {
    if (notSupervisor) return;
    if (overlay) { if (sound.paused) ring(); return; }
    if (unlocked || unlocking) return;
    unlocking = true;
    sound.src = SILENCE;
    sound.play().then(() => {
      unlocked = true;
      unlocking = false;
      if (overlay) return; // وصل نداء أثناء التجهيز
      sound.pause();
      useSiren();
    }).catch(() => {
      unlocking = false;
      useSiren();
    });
  };
  // الآيفون يعتبر نهاية اللمسة (وليس بدايتها) تفاعلاً من المستخدم
  ['touchend', 'pointerup', 'click', 'keydown'].forEach((e) => window.addEventListener(e, unlockAudio, true));

  const closeAlarm = () => {
    clearInterval(siren);
    siren = null;
    sound.pause();
    sound.currentTime = 0;
    audioMode('auto');
    if (overlay) overlay.remove();
    overlay = null;
    shownId = null;
  };

  const names = { medical: 'حالة طبية', fire: 'حريق', security: 'أمن / خطر' };

  const alarm = (sos) => {
    shownId = sos.id;
    overlay = document.createElement('div');
    overlay.setAttribute('role', 'alertdialog');
    overlay.dir = 'rtl';
    overlay.style.cssText = 'position:fixed;inset:0;z-index:2147483647;background:#b91c1c;color:#fff;'
      + 'display:flex;flex-direction:column;align-items:center;justify-content:center;gap:16px;'
      + 'padding:24px;text-align:center;font-family:sans-serif';
    const line = (text, size) => {
      const el = document.createElement('div');
      el.textContent = text; // textContent حتى لا يُنفَّذ أي نص قادم من البلاغ
      el.style.cssText = 'font-weight:bold;max-width:520px;font-size:' + size + 'px';
      overlay.appendChild(el);
    };
    line('🚨', 72);
    line('تحذير: نداء طوارئ SOS', 30);
    line(names[sos.alertType] || 'طوارئ', 24);
    if (sos.transcript) line(sos.transcript, 18);
    line('المس الشاشة إذا لم تسمع الصفارة', 14);
    const ok = document.createElement('button');
    ok.textContent = 'استلمت النداء';
    ok.style.cssText = 'background:#fff;color:#b91c1c;border:0;border-radius:30px;'
      + 'padding:16px 36px;font:bold 20px sans-serif';
    ok.onclick = async () => {
      const id = shownId;
      closeAlarm();
      try {
        await realFetch('/api/sos/' + id + '/acknowledge', {
          method: 'PATCH', headers: { Authorization: token },
        });
      } catch (_) {}
    };
    overlay.appendChild(ok);
    document.body.appendChild(overlay);
    sound.currentTime = 0;
    ring();
    siren = setInterval(ring, 2000); // يعيد المحاولة ويكرر الاهتزاز
  };

  let primed = false; // النداءات الموجودة قبل الدخول لا تطلق الصافرة

  const checkSos = async () => {
    if (!token) return;
    const res = await realFetch('/api/sos', { headers: { Authorization: token }, cache: 'no-store' });
    if (res.status === 401 || res.status === 403) return stopSos();
    if (!res.ok) return;
    const { alerts = [] } = await res.json();
    if (!primed) {
      primed = true;
      alerts.forEach((a) => seen.add(a.id));
      return;
    }
    // وقت السيرفر حتى لا تؤثر ساعة الهاتف الخاطئة
    const now = Date.parse(res.headers.get('Date')) || Date.now();
    if (shownId !== null && !alerts.some((a) => a.id === shownId)) closeAlarm();
    const next = alerts.find((a) => !seen.has(a.id) && now - Date.parse(a.createdAt) < FRESH_MS);
    if (next && !overlay) {
      seen.add(next.id);
      alarm(next);
    }
  };

  const startSos = () => {
    if (poll) return;
    const tick = () => checkSos().catch(() => {});
    tick();
    poll = setInterval(tick, 5000);
  };

  function stopSos() {
    clearInterval(poll);
    poll = null;
    primed = false;
    closeAlarm();
  }

  let checked = null;
  const onLogin = async () => {
    const res = await call('key');
    notSupervisor = res.status === 403;
    if (!res.ok) { stopSos(); return stopAsking(); } // ليس مشرفاً
    startSos();
    if (!canPush) return;
    publicKey = (await res.json()).publicKey;
    if (Notification.permission === 'granted') {
      await register();
    } else {
      askOnTouch();
    }
  };

  const onLogout = async () => {
    notSupervisor = false;
    stopAsking();
    stopSos();
    if (!canPush) { token = null; checked = null; return; }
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
