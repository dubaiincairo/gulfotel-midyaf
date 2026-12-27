// The meeting of a demo hotel (config/initializers/midyaf_demo.rb). The page is the real one (meet.js); only the room behind it is played here, on this device:
// invented colleagues come in, talk, write, raise a hand, share a screen, ask a question, and a guest waits at the door. Nothing is sent anywhere, no video
// service is asked, and the camera picture never leaves the device. Used only for links that start with "demo-".
(() => {
  const LK = window.LivekitClient, S = LK.Track.Source, E = LK.RoomEvent, code = () => location.hash.slice(1), demo = () => /^demo-/.test(code());
  const ar = () => document.documentElement.lang !== 'en', L = (a, e) => (ar() ? a : e), later = [], after = (s, f) => later.push(setTimeout(f, s * 1000));
  const WHO = { khawla: ['خولة السبيعي', 'Khawla Alsubaie'], mohamed: ['محمد الدوسري', 'Mohamed Aldosari'], fahd: ['فهد القحطاني', 'Fahd Alqahtani'], marwan: ['مروان الحربي', 'Marwan Alharbi'], salma: ['سلمى الشمري', 'Salma Alshammari'] };
  const ROOMS = { 'demo-1': ['اجتماع مدراء الفروع', 'Branch managers meeting', 'khawla'], 'demo-2': ['مراجعة أسعار الموسم', 'Season price review', 'khawla'], 'demo-3': ['تدريب موظفي الاستقبال', 'Front desk training', 'salma'] };
  let room = null;

  // ---- the questions the page asks the server about this meeting
  const real = window.fetch.bind(window), say = (o) => Promise.resolve(new Response(JSON.stringify(o), { status: 200, headers: { 'Content-Type': 'application/json' } }));
  window.fetch = (to, o) => {
    if (!demo() || typeof to !== 'string') return real(to, o); const ends = Math.round(Date.now() / 1000) + 7200, r = ROOMS[code()];
    if (to.startsWith('/midyaf/meet/info')) return say({ ends, now: r ? 4 : 0, title: r && L(r[0], r[1]), ask: true, minutes: 30, by: r && { ar: WHO[r[2]][0], en: WHO[r[2]][1] } });
    if (!o || o.method !== 'POST') return real(to, o); let b = {}; try { b = JSON.parse(o.body); } catch {}
    if (to === '/midyaf/meet/join' || (/\/midyaf_meet$/.test(to) && b.do === 'join')) return say({ url: 'demo', token: '', ends, staff: true, wait: false });
    if (/\/midyaf_meet$/.test(to) && b.do === 'host') { if (room) room.host(b.what, b.who); return say({ ok: true, ask: b.what === 'ask' }); }
    return /\/midyaf_meet$/.test(to) && b.do === 'invite' ? say({ ok: true }) : real(to, o);
  };

  // ---- people
  const LEVEL = LK.ConnectionQuality.Excellent;
  class Person {
    constructor(id, name, wait) { this.identity = id; this.name = name; this.metadata = wait ? 'wait' : ''; this.isLocal = false; this.attributes = {}; this.isSpeaking = false; this.audioLevel = 0; this.connectionQuality = LEVEL; this.permissions = { canPublish: !wait }; this.trackPublications = new Map(); if (!wait) this.put(S.Microphone, { kind: 'none' }); }
    put(source, track) { const p = { source, kind: source === S.Microphone ? 'mic' : 'video', trackSid: this.identity + source, track, isMuted: false }; this.trackPublications.set(p.trackSid, p); return p; }
    getTrackPublication(source) { return [...this.trackPublications.values()].find((p) => p.source === source); }
    get isMicrophoneEnabled() { const p = this.getTrackPublication(S.Microphone); return !!p && !p.isMuted; }
  }
  class Me extends Person {
    constructor(r) { super('s0-me', '', false); this.r = r; this.isLocal = true; this.trackPublications.clear(); }
    get isScreenShareEnabled() { return !!this.getTrackPublication(S.ScreenShare); }
    async publishTrack(track, o) {
      const p = { source: o.source, kind: track.kind, trackSid: 'me' + o.source, track, get isMuted() { return track.isMuted; } }; this.trackPublications.set(p.trackSid, p); this.r.emit(E.LocalTrackPublished, p, this);
      if (o.source === S.Microphone) try { this.ear = LK.createAudioAnalyser(track); } catch {} return p;
    }
    async setScreenShareEnabled(on, o) {
      if (!on) { const p = this.getTrackPublication(S.ScreenShare); if (p) { p.track.stop(); this.trackPublications.delete(p.trackSid); this.r.emit(E.LocalTrackUnpublished, p, this); } return; }
      const l = await LK.createLocalScreenTracks(o), v = l.find((t) => t.kind === 'video'); await this.publishTrack(v, { source: S.ScreenShare }); v.mediaStreamTrack.addEventListener('ended', () => this.setScreenShareEnabled(false));
    }
    async setAttributes(o) { this.r.tell(this, o); }
    async publishData(d, o) { if (o.topic === 'chat') after(2.4, () => this.r.write(this.r.any(), this.r.answer())); }
  }

  // ---- the room
  class DemoRoom {
    constructor() { this.f = {}; this.remoteParticipants = new Map(); this.localParticipant = new Me(this); this.state = 'disconnected'; this.canPlaybackAudio = true; this.n = 0; }
    on(e, f) { (this.f[e] = this.f[e] || []).push(f); return this; }
    emit(e, ...x) { (this.f[e] || []).forEach((f) => f(...x)); }
    async startAudio() {} async switchActiveDevice(kind, id) { const s = { audioinput: S.Microphone, videoinput: S.Camera }[kind], p = s && this.localParticipant.getTrackPublication(s); if (p) await p.track.setDeviceId(id); }
    async connect() {
      this.state = 'connected'; room = this; const first = ['khawla', 'mohamed', 'fahd', 'marwan'], now = !!ROOMS[code()]; if (now) first.forEach((k) => this.come(k, true)); else first.forEach((k, i) => after(3 + i * 3.5, () => this.come(k)));
      const t = now ? 0 : 12; this.beat = setInterval(() => this.talk(), 120);
      after(t + 3, () => this.write('khawla', L('حياكم الله جميعاً، نبدأ؟', 'Welcome everyone, shall we start?'))); after(t + 7, () => this.write('mohamed', L('نسبة الإشغال أمس 91٪، سأشارككم الشاشة الآن', 'Occupancy was 91% yesterday, I am sharing my screen now')));
      after(t + 10, () => this.show('mohamed')); after(t + 16, () => this.come('salma')); after(t + 21, () => this.tell(this.get('fahd'), { hand: String(Date.now()) })); after(t + 25, () => ['khawla', 'marwan'].forEach((k) => this.send(k, 'react', '👏'))); after(t + 30, () => this.tell(this.get('fahd'), { hand: '' }));
      after(t + 34, () => this.come('guest', false, true)); after(t + 44, () => this.ask());
    }
    disconnect() { this.state = 'disconnected'; later.splice(0).forEach(clearTimeout); clearInterval(this.beat); clearInterval(this.paint); this.localParticipant.trackPublications.forEach((p) => p.track && p.track.stop && p.track.stop()); room = null; }
    get(k) { return [...this.remoteParticipants.values()].find((p) => p.key === k); }
    any() { const l = ['khawla', 'marwan', 'salma', 'fahd'].filter((k) => this.get(k)); return l[Math.floor(Math.random() * l.length)]; }
    answer() { return [L('وصلت، شكراً لك', 'Got it, thank you'), L('ممتاز، اتفقنا', 'Great, agreed'), L('تمام، أتابعها اليوم', 'Fine, I will follow it up today')][this.n++ % 3]; }
    come(k, still, wait) { const w = WHO[k] || ['عبدالله المري', 'Abdullah Almarri'], p = new Person((wait ? 'g' : 's') + '9' + this.remoteParticipants.size + '-' + k, L(...w), wait); p.key = k; this.remoteParticipants.set(p.identity, p); if (!still) this.emit(E.ParticipantConnected, p); }
    tell(p, o) { if (!p) return; Object.entries(o).forEach(([k, v]) => { if (v === '') delete p.attributes[k]; else p.attributes[k] = v; }); this.emit(E.ParticipantAttributesChanged, o, p); }
    send(k, topic, text) { const p = this.get(k); if (p) this.emit(E.DataReceived, new TextEncoder().encode(text), p, undefined, topic); }
    write(k, text) { this.send(k, 'chat', text); }
    talk() {   // one of them speaks for a few seconds, then the next
      const me = this.localParticipant, t = Date.now(); if (me.ear) me.audioLevel = me.isMicrophoneEnabled ? me.ear.calculateVolume() * 0.7 : 0;
      if (!this.until || t > this.until) { const l = [...this.remoteParticipants.values()].filter((p) => p.isMicrophoneEnabled), p = l[Math.floor(Math.random() * l.length)]; this.until = t + 2600 + Math.random() * 3600; this.remoteParticipants.forEach((x) => { x.isSpeaking = false; x.audioLevel = 0; }); this.loud = p; if (p) { p.isSpeaking = true; this.emit(E.ActiveSpeakersChanged, [p]); } }
      if (this.loud) this.loud.audioLevel = 0.08 + Math.abs(Math.sin(t / 170) * Math.sin(t / 410)) * 0.24;
    }
    show(k) {   // the shared screen: a small occupancy report, drawn here
      const p = this.get(k); if (!p) return; const c = document.createElement('canvas'), g = c.getContext('2d'); c.width = 1280; c.height = 720; const t0 = Date.now(), rows = [[L('النخيل', 'Nakheel'), 93], [L('الياسمين', 'Yasmin'), 90], [L('المرجان', 'Murjan'), 85], [L('الفيروز', 'Fayrouz'), 84]];
      const draw = () => {
        const rtl = ar(), k1 = Math.min(1, (Date.now() - t0) / 1400), e = 1 - Math.pow(1 - k1, 3), X = (x) => (rtl ? 1280 - x : x), font = (w, s) => { g.font = w + ' ' + s + 'px "SB Arabic", "IBM Plex Sans Arabic", system-ui, sans-serif'; }; g.fillStyle = '#fff'; g.fillRect(0, 0, 1280, 720); g.direction = rtl ? 'rtl' : 'ltr';
        g.textAlign = rtl ? 'right' : 'left'; g.fillStyle = '#072858'; font(600, 40); g.fillText(L('تقرير الإشغال الأسبوعي', 'Weekly occupancy report'), X(70), 96); g.fillStyle = '#5b6b80'; font(400, 24); g.fillText(L('بيانات تجريبية', 'Demo data'), X(70), 138);
        rows.forEach(([n, v], i) => { const y = 214 + i * 112, w = 880 * v / 100 * e; g.fillStyle = '#1c2024'; font(500, 28); g.textAlign = rtl ? 'right' : 'left'; g.fillText(n, X(70), y + 40); g.fillStyle = '#e6eefb'; g.beginPath(); g.roundRect(rtl ? 1280 - 220 - 880 : 220, y, 880, 58, 14); g.fill(); g.fillStyle = ['#2781f6', '#5796f0', '#0f9d74', '#d97706'][i]; g.beginPath(); g.roundRect(rtl ? 1280 - 220 - w : 220, y, w, 58, 14); g.fill(); g.fillStyle = '#072858'; font(600, 30); g.textAlign = 'center'; g.fillText(Math.round(v * e) + '%', X(1170), y + 40); });
      };
      draw(); this.paint = setInterval(draw, 100); const stream = c.captureStream(10), pub = p.put(S.ScreenShare, { kind: 'video', mediaStreamTrack: stream.getVideoTracks()[0], attach(v) { v.srcObject = stream; v.play().catch(() => {}); return v; }, detach(v) { if (v) v.srcObject = null; return []; } }); this.emit(E.TrackSubscribed, pub.track, pub, p);
    }
    ask() { const id = 'demo'; this.tell(this.get('khawla'), { poll: JSON.stringify({ l: [{ id, q: L('متى نطلق عرض نهاية الأسبوع؟', 'When do we launch the weekend offer?'), o: [L('هذا الخميس', 'This Thursday'), L('الخميس القادم', 'Next Thursday')] }] }) }); [['marwan', 0], ['fahd', 0], ['salma', 1], ['mohamed', 0]].forEach(([k, v], i) => after(2 + i * 1.6, () => this.tell(this.get(k), { ['v_' + id]: String(v) }))); }
    host(what, who) {
      const p = this.remoteParticipants.get(who), quiet = (x) => { const m = x.getTrackPublication(S.Microphone); if (m && !m.isMuted) { m.isMuted = true; x.isSpeaking = false; x.audioLevel = 0; this.emit(E.TrackMuted, m, x); } };
      if (what === 'mute' && p) quiet(p); else if (what === 'mute_all') this.remoteParticipants.forEach(quiet); else if ((what === 'remove' || what === 'deny') && p) { if (p.key === 'mohamed') clearInterval(this.paint); this.remoteParticipants.delete(who); this.emit(E.ParticipantDisconnected, p); }
      else if (what === 'admit' && p) { p.metadata = ''; p.permissions = { canPublish: true }; p.put(S.Microphone, { kind: 'none' }); this.emit(E.ParticipantMetadataChanged, 'wait', p); } else if (what === 'end') setTimeout(() => this.emit(E.Disconnected, LK.DisconnectReason.ROOM_DELETED), 50);
    }
  }
  const Room = function (o) { if (!demo()) return new LK.Room(o); if (!document.getElementById('demo')) { const b = document.createElement('div'); b.id = 'demo'; b.textContent = L('اجتماع تجريبي', 'Demo meeting'); document.body.append(b); } return new DemoRoom(); };
  Room.getLocalDevices = (...x) => LK.Room.getLocalDevices(...x); window.LivekitClient = { ...LK, Room };
})();
