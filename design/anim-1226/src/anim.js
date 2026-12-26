// 六格動畫。立體館是草稿那一份（build.py 只改了幾個接頭），六格共用一個繪圖環境，輪流畫好再貼到各自的格子。
// 每一格一個時鐘 p.t（秒），所有東西都從這個時間算出來。
(function () {
  const $ = (q, e = document) => e.querySelector(q), $$ = (q, e = document) => [...e.querySelectorAll(q)];
  const clamp = (v, a = 0, b = 1) => Math.max(a, Math.min(b, v)), span = (t, a, d) => clamp((t - a) / d);
  const out3 = (k) => 1 - (1 - k) ** 3, in2 = (k) => k * k, io = (k) => (k < 0.5 ? 2 * k * k : 1 - 2 * (1 - k) ** 2);
  const media = matchMedia("(prefers-reduced-motion:reduce)"); let force = false;
  const calm = () => media.matches && !force;
  const LEAD = 0.45, FADE = 0.12, CALM = 0.35; // 先看到空地一下才開始；不算在動畫時間裡

  const LIST = [
    { id: "A0", name: "現在的", sec: 0.48, say: "整缸從地上拉高，魚也被壓扁再拉長。很快，但看不出蓋了什麼。" },
    { id: "A1", name: "注水", sec: 1.8, best: 1, say: "看著水滿上來、魚跳進去，客人也轉頭看。每蓋一缸要等快兩秒。" },
    { id: "A2", name: "快版", sec: 0.8, say: "缸輕輕放下、水晃一下就好了。不用等，少了魚進缸那一段。" },
    { id: "B0", name: "現在的", sec: 2.35, say: "每缸都只飛一張，票還沒到，數字就先跳了。" },
    { id: "B1", name: "一串", sec: 1.6, best: 1, say: "票多的缸飛比較多張，到一張加一次。缸多的時候畫面會比較熱鬧。" },
    { id: "B2", name: "一疊", sec: 1.0, say: "每缸先收成一疊，再一起飛上去。最快，但看不太出哪一缸賺得多。" },
  ];
  const HOME = 1, KIND = "fun", FEW = ["V02", "D03", "D06"], MORE = [...FEW, "D02", "D08"];
  const DUE = [18, 4, 11, 26, 7, 14], TIX = 346, SUM = DUE.reduce((a, b) => a + b, 0);
  const HALL = [["food", 1, ["D02", "D01", "V01"]], ["fun", 0, FEW], ["ride", 1, ["D10", "V03", "D05"]], ["shop", 2, ["D07", "D08", "F03"]], ["food", 0, ["D01", "D02"]], ["ride", 1, ["D12", "D10", "D05"]]];
  let mode = "new", X, T, ratio = Math.min(devicePixelRatio || 1, 2), crowd = [];
  const panels = [];

  // ---- 版面
  for (const o of LIST) {
    const el = document.createElement("article"), B = o.id[0] === "B"; el.id = o.id; if (o.best) el.className = "best";
    el.innerHTML = `<div class="name"><h3><b>${o.id}</b>　${o.name}</h3>${o.best ? "<em>推薦</em>" : ""}<time>約 ${o.sec < 0.5 ? "0.5" : o.sec.toFixed(1)} 秒</time></div><div class="view"><canvas role="img" aria-label="${o.id} ${o.name}的動畫"></canvas>${B ? `<div class="purse"><span class="t"><img alt="門票" src="${PIC.ticket}"><b>${TIX}</b></span>${[["food", 6], ["ride", 3], ["fun", 8], ["shop", 2], ["any", 4]].map(([k, n]) => `<span><img alt="" src="${PIC[k]}">${n}</span>`).join("")}</div><div class="fx"></div>` : ""}</div><p class="say">${o.say}</p><button type="button" class="again" aria-label="${o.id} 再播一次">再播一次</button>`;
    $("#" + o.id[0] + " .row").append(el);
    const p = { ...o, el, B, view: $(".view", el), cv: $("canvas", el), t: 99, on: true, w: 0, h: 0, ghost: null, dead: 0 };
    p.ctx = p.cv.getContext("2d"); p.veil = document.createElement("canvas"); panels.push(p);
    $(".again", el).onclick = () => play([p]);
  }
  const group = (g) => panels.filter((p) => p.id[0] === g);
  $$("[data-all]").forEach((b) => { b.onclick = () => play(group(b.dataset.all)); });
  $$("[data-mode]").forEach((b) => { b.onclick = () => { mode = b.dataset.mode; $$("[data-mode]").forEach((x) => x.setAttribute("aria-pressed", x === b)); play(group("A")); }; });
  const note = () => { $("#calm").hidden = !calm(); }; note(); media.addEventListener("change", note);
  $("#full").onclick = () => { force = true; note(); };

  // ---- 立體館
  function start() {
    World.init(document.createElement("canvas")); X = World.X; T = X.T; X.ren.localClippingEnabled = true;
    const sites = HALL.map(([k, lv, fish]) => ({ k, lv, fish, ship: false, hall: 0, due: 0 }));
    World.sync({ halls: 1, sites }, { kind: "class", pops: [12, 9, 12, 14, 6, 11] });
    crowd = [...X.people]; for (let i = 0; i < 60; i++) for (const s of X.sites) if (s?.tank) X.swim(s.tank.userData, 0.05, i * 0.05);
    for (const p of panels) if (!p.B) makeA(p);
    addEventListener("resize", fit); fit();
    const eye = new IntersectionObserver((l) => { for (const e of l) panels.find((p) => p.view === e.target).on = e.isIntersecting; }, { rootMargin: "60px" }); panels.forEach((p) => eye.observe(p.view));
    requestAnimationFrame(loop);
  }
  function fit() { for (const p of panels) { p.w = p.view.clientWidth; p.h = p.view.clientHeight; p.cv.width = Math.round(p.w * ratio); p.cv.height = Math.round(p.h * ratio); p.ghost = null; p.fresh = true; } }

  // ---- A 蓋缸
  const flat = (c, o) => new T.MeshBasicMaterial({ color: c, transparent: true, opacity: o, depthWrite: false, side: T.DoubleSide });
  function tankFor(lv, ids) {
    const g = X.makeTank({ k: KIND, lv, ship: false }, HOME, true), u = g.userData, at = X.slot(HOME); g.position.set(at.x, 0.02, at.z); u.born = 0;
    X.stock(g, ids); for (let i = 0; i < 80; i++) X.swim(u, 0.05, i * 0.05);
    // 造景和反光換成自己的一份，才能只動這一缸
    u.cut = new T.Plane(new T.Vector3(0, -1, 0), 99); u.shine = []; const own = new Map();
    g.traverse((m) => {
      const a = m.material; if (!m.isMesh || ![X.rockMat, X.leafy, X.glare].includes(a) || m.userData.fish) return;
      if (!own.has(a)) { const c = a.clone(); c.onBeforeCompile = a.onBeforeCompile; if (a === X.glare) u.shine.push(c); else { c.clippingPlanes = [u.cut]; c.clipShadows = true; } own.set(a, c); }
      m.material = own.get(a);
    });
    u.all = [...u.swim]; u.full = u.size.h - 0.07; return g;
  }
  function makeA(p) {
    p.box = new T.Group(); p.plot = X.makePlot(); const at = X.slot(HOME); p.plot.position.set(at.x, 0.02, at.z);
    p.small = tankFor(0, FEW); p.big = tankFor(1, MORE); p.box.add(p.plot, p.small, p.big);
    // 泡泡、水花、水圈：圓滾滾的素色，跟館裡的東西同一種
    const ball = new T.SphereGeometry(1, 10, 8), foam = flat("#e9fbff", 0.85), hoop = new T.RingGeometry(0.8, 1, 32).rotateX(-Math.PI / 2);
    const many = (n, geo, mat, order) => Array.from({ length: n }, () => { const m = new T.Mesh(geo, mat); m.renderOrder = order; m.visible = false; p.box.add(m); return m; });
    p.bubbles = many(26, ball, foam, 3); p.drops = many(MORE.length * 5, ball, foam, 6); p.rings = Array.from({ length: MORE.length }, () => many(1, hoop, flat("#e9fbff", 0.8), 5)[0]);
    p.folk = [["class", 0, 4.3], ["class", 1, 5.0], ["photo", 2, 6.9], ["date", 3, 9.6], ["class", 4, 24.2], ["class", 6, 26.6], ["class", 5, 21.4]].map(([kind, k, t]) => { const o = X.person(kind, k); p.box.add(o); return { o, from: t, t, v: 0.5, p: k * 1.3, face: X.path(t)[2] }; });
    X.scene.add(p.box); p.box.visible = false; p.now = p.small; finishA(p);
  }
  const final = () => (mode === "up" ? "big" : "small");
  function show(p, which) { p.plot.visible = which === "plot"; p.small.visible = which === "small"; p.big.visible = which === "big"; }
  function level(g, y) { // 水面在缸裡多高
    const u = g.userData, base = 0.12, f = clamp((y - base) / (u.full - base)); u.body.visible = u.top.visible = f > 0.005;
    u.body.scale.y = Math.max(0.001, f); u.body.position.y = base + (f * (u.size.h - 0.2)) / 2; u.top.position.y = y; u.top.rotation.set(0, 0, 0);
    const done = f >= 0.999; u.cut.constant = done ? 99 : y + 0.03 + g.position.y; u.lid = done ? 99 : y + 0.07; for (const m of u.shine) m.opacity = 0.5 * clamp((f - 0.75) * 4);
  }
  function finishA(p) {
    const g = p[final()], u = g.userData; for (const q of [p.small, p.big]) { q.scale.set(1, 1, 1); q.position.y = 0.02; level(q, q.userData.full); q.userData.swim = [...q.userData.all]; q.userData.all.forEach((f) => { f.o.visible = true; }); }
    show(p, final()); p.now = g; for (const m of [...p.bubbles, ...p.drops, ...p.rings]) m.visible = false; return u;
  }
  /** 升級：原來的魚留在原來的地方 */
  function carry(p) { for (const f of p.small.userData.all) { const q = p.big.userData.all.find((x) => x.id === f.id); q.at.copy(f.at); q.a = f.a; q.v = f.v; q.p = f.p; q.vy = 0; q.o.position.copy(f.o.position); q.o.rotation.copy(f.o.rotation); } }
  function resetA(p) {
    finishA(p); show(p, mode === "up" ? "small" : "plot"); p.done = {}; for (const q of p.folk) { q.t = q.from; q.face = X.path(q.t)[2]; q.in = 0; }
    p.old = mode === "up" ? p.small.userData.full : 0.12; p.jump = [];
  }
  const once = (p, key, f) => { if (!p.done[key]) { p.done[key] = 1; f(); } };
  /** 換景的那一格，讓前一格淡掉，才不會閃一下 */
  function melt(p, s = FADE) { p.veil.width = p.cv.width; p.veil.height = p.cv.height; p.veil.getContext("2d").drawImage(p.cv, 0, 0); p.ghost = { s, t: 0 }; }

  const POUR = 0.32, FULL = 1.2, IN = 1.1; // A1：幾秒開始注水、滿、第一條魚進來
  const PLAY = {
    A0(p, t) { const g = p[final()], a = Math.min(1, t / 0.48) - 1; once(p, "go", () => { if (mode === "up") carry(p); show(p, final()); p.now = g; }); g.scale.y = Math.max(0.02, 1 + 2.1 * a * a * a + 1.1 * a * a); },
    A1(p, t) {
      const g = p[final()], u = g.userData, up = mode === "up", k = span(t, 0, POUR);
      once(p, "go", () => { melt(p); g.visible = true; p.now = g; level(g, 0.12); u.cut.constant = -99; u.all.forEach((f) => { f.o.visible = false; }); u.swim = []; });
      g.position.y = 0.02 + 0.55 * (1 - out3(k)) ;
      if (k < 1) return; g.position.y = 0.02;
      once(p, "land", () => {
        const stay = up ? u.all.filter((f) => FEW.includes(f.id)) : []; if (up) { melt(p); carry(p); } show(p, final()); u.swim = stay; stay.forEach((f) => { f.o.visible = true; });
        const n = u.all.length - stay.length, { w, d } = u.size;
        p.jump = u.all.filter((f) => !stay.includes(f)).map((f, i) => ({ f, i, t: IN + i * (up ? 0.16 : 0.12), x: n === 1 ? 0 : (i / (n - 1) - 0.5) * w * 0.52, z: d * (0.2 - (i % 2) * 0.12) }));
      });
      const s = io(span(t, POUR + (up ? 0.2 : 0), FULL - POUR - (up ? 0.2 : 0))), low = up ? p.old + (u.full * 0.5 - p.old) * io(span(t, POUR, 0.2)) : p.old, y = low + (u.full - low) * s; level(g, y); if (up) u.cut.constant = 99;
      if (t < FULL + 0.5) u.top.rotation.z = Math.sin(t * 13) * 0.02 * Math.min(1, s * 6) * (1 - span(t, FULL, 0.5));
      bubbles(p, g, t, y); for (const j of p.jump) dive(p, g, j, t);
    },
    A2(p, t) {
      const g = p[final()], u = g.userData, k = span(t, 0, 0.3); once(p, "go", () => { if (mode === "up") carry(p); melt(p); show(p, final()); p.now = g; });
      g.position.y = 0.02 + 0.5 * (1 - out3(k)); const s = t - 0.2;
      if (s > 0 && t < 0.8) { const a = (1 - s / 0.6) ** 1.5; u.top.rotation.z = Math.sin(s * 17) * 0.055 * a; u.top.rotation.x = Math.sin(s * 13) * 0.03 * a; } else u.top.rotation.set(0, 0, 0);
    },
  };
  function bubbles(p, g, t, y) {
    const { w, d } = g.userData.size;
    p.bubbles.forEach((m, i) => {
      const r = (n) => ((Math.sin(i * 12.9898 + n * 78.233) * 43758.5453) % 1 + 1) % 1, t0 = POUR + 0.08 + r(1) * 0.85, at = 0.2 + (t - t0) * (1.5 + r(2)); m.visible = t > t0 && at < y - 0.05; if (!m.visible) return;
      m.position.set(g.position.x + (r(3) - 0.5) * (w - 0.5) + Math.sin(t * 7 + i) * 0.03, at + 0.02, g.position.z + d * (0.05 + r(4) * 0.38)); m.scale.setScalar((0.028 + r(5) * 0.034) * clamp((t - t0) * 8));
    });
  }
  /** 魚從水面上方落下，鑽進水裡，再交給平常的游法 */
  function dive(p, g, j, t) {
    const u = g.userData, f = j.f, s = t - j.t, AIR = 0.17, WET = 0.33, top = u.full, x = j.x, z = j.z; if (s < 0) return;
    if (!j.on) { j.on = 1; melt(p, 0.08); f.a = j.i % 2 ? Math.PI : 0; f.o.visible = true; const lo = X.under(u, f, x, z, f.a) + 0.05 + f.ext.low; j.y = Math.min(X.ceil(u, f), Math.max(lo, top * 0.5)); }
    if (!j.off) {
      const y = s < AIR ? top + 0.62 * (1 - in2(s / AIR)) : top + (j.y - top) * out3(span(s, AIR, WET)), tilt = s < AIR ? -0.75 : -0.75 * (1 - io(span(s, AIR, WET)));
      f.at.set(x, y, z); f.o.position.copy(f.at); f.o.rotation.set(0, f.a, tilt, "YXZ"); f.o.userData.swim?.(X.time.value * 2 + f.p, 1);
      if (s >= AIR + WET) { j.off = 1; f.v = 0.5; f.vy = 0; f.age = 0; f.rest = 0; f.to.set(x + Math.cos(f.a) * u.size.w * 0.3, f.at.y, z); u.swim.push(f); }
    }
    const k = (s - AIR) / 0.42, ring = p.rings[j.i]; ring.visible = k > 0 && k < 1; if (k > 0) { ring.position.set(g.position.x + x, top + 0.05, g.position.z + z); ring.scale.setScalar(0.12 + 0.34 * out3(clamp(k))); ring.material.opacity = 0.85 * (1 - clamp(k)); }
    for (let i = 0; i < 5; i++) { const m = p.drops[j.i * 5 + i], a = i * 1.257 + j.i, r = 0.12 + 0.24 * k; m.visible = k > 0 && k < 1; if (m.visible) { m.position.set(g.position.x + x + Math.cos(a) * r, top + 0.05 + 1.5 * k * (1 - k) * (0.8 + (i % 2) * 0.4), g.position.z + z + Math.sin(a) * r); m.scale.setScalar(0.042 * (1 - k * 0.6)); } }
  }
  function folk(p, dt, t) { // A1 的客人：開始注水時，靠近的停下來轉身看，看完再走
    const tk = X.slot(HOME);
    p.folk.forEach((q, i) => {
      const [x, z, a] = X.path(q.t), near = Math.hypot(x - tk.x, z - tk.z) < 3.9 && z < 0, look = p.id === "A1" && near && p.t > POUR + i * 0.07 && p.t < 3.2 + i * 0.25;
      if (!look) q.t = (q.t + q.v * dt) % 33; const want = look ? Math.atan2(-(tk.z - z), tk.x - x) : a, da = ((want - q.face + Math.PI * 3) % (Math.PI * 2)) - Math.PI; q.face += da * Math.min(1, dt * 9);
      q.o.position.set(x, 0.02, z); q.o.rotation.y = q.face; q.o.userData.walk?.(t + q.p, !look);
    });
  }

  // ---- B 收門票
  const spot = (i, w, h) => { const s = X.slot(i), z = X.sites[i].tank.userData.size; return X.project(s.x - z.w / 2, z.h + 0.45, s.z - 0.2); };
  function resetB(p) {
    const fx = $(".fx", p.el), icon = $(".t img", p.el), v = p.view.getBoundingClientRect(), b = icon.getBoundingClientRect(); X.frame(p.w, p.h, camB(p)); fx.textContent = "";
    p.goal = { x: b.left - v.left + b.width / 2, y: b.top - v.top + b.height / 2 }; p.cell = $(".t", p.el); p.num = $(".t b", p.el); p.num.textContent = TIX; p.cell.style.transform = ""; p.hits = []; p.bits = [];
    const add = (cls, html) => { const e = document.createElement(cls === "tix" ? "img" : "div"); e.className = cls; if (cls === "tix") { e.src = PIC.ticket; e.alt = ""; } else e.textContent = html; fx.append(e); return e; };
    DUE.forEach((n, i) => {
      const at = spot(i), id = p.id; at.x = Math.max(at.x, 30); p.bits.push({ e: add("plus", "+" + n), i, at, plus: 1 });
      const many = id === "B1" ? Math.min(5, Math.ceil(n / 5.2)) : id === "B2" ? Math.min(4, 1 + Math.ceil(n / 9)) : 1;
      for (let k = 0; k < many; k++) { const go = id === "B0" ? i * 0.09 + 0.35 : id === "B1" ? 0.2 + i * 0.09 + k * 0.08 : 0.36, fly = id === "B0" ? 0.6 : id === "B1" ? 0.62 : 0.42; p.bits.push({ e: add("tix"), i, k, at, go, fly, many }); if (id === "B1") p.hits.push([go + fly, Math.floor(((k + 1) * n) / many) - Math.floor((k * n) / many)]); }
    });
    if (p.id === "B2") p.hits.push([0.78, SUM]);
  }
  const put = (b, x, y, s, o, r = 0) => { b.e.style.transform = `translate(${x.toFixed(1)}px,${y.toFixed(1)}px) translate(-50%,-50%) rotate(${r.toFixed(1)}deg) scale(${s.toFixed(3)})`; b.e.style.opacity = o.toFixed(3); };
  function stepB(p) {
    const t = p.t, id = p.id, g = p.goal;
    if (p.quiet) { const o = Math.min(span(t, 0, 0.25), 1 - span(t, 1.3, 0.35)); for (const b of p.bits) put(b, b.at.x, b.at.y - 14, 1, b.plus ? Math.max(0, o) : 0); p.num.textContent = t > 0 ? TIX + SUM : TIX; return; }
    for (const b of p.bits) {
      if (b.plus) { // 冒出來、往上飄、淡掉
        const [step, stay, gone, rise, far] = id === "B0" ? [0.09, 1.3, 0.6, 1.9, 60] : id === "B1" ? [0.09, 0.75, 0.35, 1.1, 40] : [0, 0.5, 0.3, 0.8, 30], s = t - b.i * step;
        const up = id === "B0" ? 8 : -12; put(b, b.at.x, Math.max(80, b.at.y + up - far * out3(span(s, 0, rise))), 0.6 + 0.4 * out3(span(s, 0, 0.25)), s < 0 ? 0 : out3(span(s, 0, 0.25)) * (1 - in2(span(s, stay, gone)))); continue;
      }
      const s = t - b.go, k = in2(span(s, 0, b.fly));
      if (id === "B0") { put(b, b.at.x + (g.x - b.at.x) * k, b.at.y + (g.y - b.at.y) * k, 1.3 - 0.5 * k, s >= b.fly || t < 0 ? 0 : out3(span(t, b.go / 2, 0.25))); continue; }
      let x0 = b.at.x, y0 = b.at.y + 16, r = 0, o = out3(span(s, -0.14, 0.14)), size = 1.2;
      if (id === "B2") { const e = out3(span(t, b.k * 0.05, 0.2)), side = b.k % 2 ? 1 : -1; x0 += side * 26 * (1 - e) + b.k * 2; y0 += 10 * (1 - e) - b.k * 5; r = side * 22 * (1 - e); o = t < 0 ? 0 : e; size = 1.25; }
      // 走弧線：先往旁邊鼓出去再收進門票那一格
      const q = id === "B2" ? io(span(s, 0, b.fly)) : 0.35 * span(s, 0, b.fly) + 0.65 * k, bow = id === "B2" ? 34 : 58 + (b.k % 3) * 12, cx = g.x + (x0 - g.x) * 0.12 - 6, cy = y0 + (g.y - y0) * 0.3 - bow * 0.3, a = (1 - q) ** 2, c = 2 * q * (1 - q), d = q * q;
      put(b, a * x0 + c * cx + d * g.x, a * y0 + c * cy + d * g.y, size + (0.8 - size) * q, s >= b.fly ? 0 : o, r + Math.sin(q * Math.PI) * 14);
    }
    let n = TIX, bump = 0;
    if (id === "B0") n += Math.round(SUM * out3(span(t, 0.7, 0.9)));
    else { for (const [at, v] of p.hits) { n += id === "B2" ? Math.round(v * out3(span(t, at, 0.22))) : t >= at ? v : 0; if (t >= at) bump = Math.max(bump, Math.sin(span(t, at, id === "B2" ? 0.22 : 0.17) * Math.PI)); } }
    if (p.num.textContent !== String(n)) p.num.textContent = n; p.cell.style.transform = bump ? `scale(${(1 + bump * 0.16).toFixed(3)})` : "";
  }

  // ---- 播
  function play(list) { const q = calm(); for (const p of list) { p.quiet = q; p.ghost = null; if (p.B) resetB(p); else resetA(p); p.t = q ? -0.3 : -LEAD; p.fresh = p.run = true; p.end = p.sec; } }
  const camA = (p) => ({ x: -0.55, z: -2.95, zoom: p.w / 7.3, lift: 0 }), camB = (p) => ({ x: -0.65, z: -0.1, zoom: Math.min(p.w / 16.4, (p.h - 68) / 12.5), lift: -(60 / 2) / Math.min(p.w / 16.4, (p.h - 68) / 12.5) });
  function draw(p, dt, twin) {
    const quiet = calm();
    if (p.run) {
      p.t += dt;
      if (!p.B && p.t >= 0) { if (p.quiet) { if (p.run !== 2) { p.run = 2; if (mode === "up") carry(p); melt(p, CALM); finishA(p); } } else PLAY[p.id](p, p.t); }
      if (p.B) stepB(p);
      if (p.t > (p.quiet ? 1.8 : Math.max(p.sec, p.id === "A0" ? 0.5 : 0) + 0.12)) { if (!p.B && !p.quiet && p.id !== "A1") finishA(p); if (p.id !== "A1" || p.t > 1.95) { if (p.id === "A1") finishA(p); p.run = false; } }
    }
    else if (p.t < 90) p.t += dt; // A1 的客人看完才走
    if (twin) { p.ctx.drawImage(X.ren.domElement, 0, 0); p.fresh = false; return; }
    if (!p.B) { X.swim(p.now.userData, quiet ? 0 : dt, X.time.value); if (mode === "up" && p.small.visible && p.now !== p.small) X.swim(p.small.userData, quiet ? 0 : dt, X.time.value); folk(p, quiet ? 0 : dt, X.time.value); }
    for (const q of panels) if (!q.B) q.box.visible = q === p; X.sites[HOME].tank.visible = X.sites[3].tank.visible = p.B; for (const q of crowd) q.o.visible = p.B;
    const c = X.sun.shadow.camera, r = p.B ? 13.5 : 6.5; if (c.right !== r) { Object.assign(c, { left: -r, right: r, top: r, bottom: -r }); c.updateProjectionMatrix(); }
    const ren = X.ren; if (ren.w !== p.cv.width || ren.h !== p.cv.height) { ren.setPixelRatio(1); ren.setSize((ren.w = p.cv.width), (ren.h = p.cv.height), false); }
    // 影子一格留一份，輪流重算，省一半力氣
    const sh = X.sun.shadow; sh.map = p.shade || null; if (p.cast) sh.matrix.copy(p.cast); ren.shadowMap.autoUpdate = false; ren.shadowMap.needsUpdate = !p.shade || p.fresh || (beat + panels.indexOf(p)) % 3 === 0;
    X.frame(p.w, p.h, p.B ? camB(p) : camA(p)); ren.render(X.scene, X.cam);
    p.shade = sh.map; p.cast = (p.cast || new T.Matrix4()).copy(sh.matrix); p.ctx.globalAlpha = 1; p.ctx.drawImage(ren.domElement, 0, 0);
    if (p.ghost) { p.ghost.t += dt; const a = 1 - p.ghost.t / p.ghost.s; if (a > 0) { p.ctx.globalAlpha = a; p.ctx.drawImage(p.veil, 0, 0); p.ctx.globalAlpha = 1; } else p.ghost = null; }
    p.fresh = false; p.frames = (p.frames || 0) + 1;
  }
  let beat = 0, last = 0, avg = 16, idle = true, warm = 0;
  function loop(now) {
    requestAnimationFrame(loop); const raw = now - last, dt = Math.min(0.1, raw / 1000 || 0); last = now; if (document.hidden) return;
    beat++; if (++warm > 40 && raw < 120) avg += (raw - avg) * 0.05;
    // 跑不動時：先降細緻度，再不行就把沒在播的停住
    if (warm > 100 && avg > 28) { if (ratio > 1) { ratio = Math.max(1, ratio - 0.5); fit(); } else idle = false; avg = 16; warm = 20; }
    const quiet = calm(); if (!quiet) X.time.value += dt;
    const live = panels.filter((p) => p.on && p.w && (p.run || p.fresh || p.ghost || (!quiet && idle))); if (!live.length) return;
    if (!quiet) { for (const s of X.sites) if (s?.tank) X.swim(s.tank.userData, dt, X.time.value); if (live.some((p) => p.B)) for (const q of crowd) X.walk(q, dt, X.time.value); X.boat.position.y = -0.72 + Math.sin(X.time.value * 0.8) * 0.05; }
    let twin = null; for (const p of live) { draw(p, dt, p.B && twin && twin.w === p.w && twin.h === p.h); if (p.B) twin = p; }
  }
  try { start(); window.Demo = { panels, play, get avg() { return avg; }, get ratio() { return ratio; }, get idle() { return idle; }, LEAD }; } catch (x) { console.error(x); $("#fail").hidden = false; }
})();
