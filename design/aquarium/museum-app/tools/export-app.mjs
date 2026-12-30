// 把草稿的模型匯出成 app 讀的 Museum3D.bin：一盒零件加幾組擺法，任何進度的館都拼得出來。
//   node design/aquarium/museum-app/tools/export-app.mjs --root 草稿的 museum-app 資料夾 [--out 檔案] [--shots 資料夾]
// 打開草稿 → 把每一種缸、每一館、每一種魚和人叫出來 → 併掉重複的點、減三角形（meshoptimizer）→ 寫出檔案。
// 要 Node 22 以上、裝了 Chrome、連得到 cdn.jsdelivr.net。檔案格式看 ios/Packages/FinanceCore/Sources/FinanceCore/Museum3DPack.swift。
// --shots 會順便拍第 33 天的草稿，拿來跟 app 並排比。
import { spawn } from "node:child_process"; import fs from "node:fs"; import http from "node:http"; import os from "node:os"; import path from "node:path";
const arg = (k) => { const i = process.argv.indexOf(k); return i < 0 ? "" : process.argv[i + 1]; }, shots = arg("--shots"), zz = (ms) => new Promise((r) => setTimeout(r, ms));
const root = path.resolve(arg("--root") || path.resolve(import.meta.dirname, "..")), out = path.resolve(arg("--out") || path.join(import.meta.dirname, "../../../../ios/AIFinance/Resources/Museum3D.bin")); // 沒給 --out 就寫進這支腳本所在的那份 repo，不跟著草稿的資料夾跑
const TYPE = { ".html": "text/html", ".js": "text/javascript", ".css": "text/css" };
const srv = http.createServer((q, r) => { const f = path.join(root, decodeURIComponent(q.url.split("?")[0])); fs.readFile(f, (e, b) => { r.writeHead(e ? 404 : 200, { "content-type": TYPE[path.extname(f)] || "application/octet-stream" }); r.end(e ? "" : b); }); });
await new Promise((ok, no) => { srv.once("error", no); srv.listen(47312, "127.0.0.1", ok); });
const prof = fs.mkdtempSync(path.join(os.tmpdir(), "mus-")), port = 9300 + Math.floor(Math.random() * 500);
const chrome = spawn(process.env.CHROME || "C:/Program Files/Google/Chrome/Application/chrome.exe", ["--headless=new", `--remote-debugging-port=${port}`, `--user-data-dir=${prof}`, "--no-first-run", "--window-size=1100,1000", "--force-device-scale-factor=2", "http://127.0.0.1:47312/index.html#C"], { stdio: "ignore" });

/** 在草稿頁面裡跑：收集零件，回傳 { json, blob(base64), report }。 */
async function collect() {
  const T = THREE, W = World.kit, { MeshoptSimplifier: S } = await import("https://cdn.jsdelivr.net/npm/meshoptimizer@0.21.0/meshopt_simplifier.module.js"); await S.ready; S.useExperimentalFeatures = true;
  const load = (src) => new Promise((ok, no) => { const s = document.createElement("script"); s.src = src; s.onload = ok; s.onerror = no; document.head.append(s); }); await load("tools/dex-small.js");
  const OFF = 0.006, FISH_OFF = 0.0035; // 減完的面最多離原本多遠（場景單位；館裡一單位約 24 點）。魚在看魚頁會放很大，細一點
  const chunks = []; let size = 0; const put = (a) => { const o = size, b = new Uint8Array(a.buffer, a.byteOffset, a.byteLength); chunks.push(b); size += b.length; const pad = (16 - (size % 16)) % 16; if (pad) { chunks.push(new Uint8Array(pad)); size += pad; } return o; };
  const srgb = (v) => (v <= 0.0031308 ? v * 12.92 : 1.055 * v ** (1 / 2.4) - 0.055), lin = (v) => (v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4), f4 = (a) => [...a].map((v) => +v.toFixed(5)), col = (h) => new T.Color(h), rgb = (c) => f4(c.toArray());
  const report = {}, tally = (k, m) => { const r = (report[k] ||= { 三角形: 0, 位元組: 0, 模型: 0 }); r.三角形 += m.n / 3; r.位元組 += m.vn * (m.morph < 0 ? 16 : 40) + m.n * 2; r.模型++; };

  /** 併點、減三角形。o：off 誤差、scale 會被放大幾倍、uv 留貼圖座標、bone 第幾塊骨頭、mask 這個點是不是換色的 */
  function thin(g, o = {}) {
    const { off = OFF, scale = 1, uv = false, bone = 255, mask } = o, P = g.attributes.position, N = g.attributes.normal, K = g.attributes.color, Q = g.attributes.sw, U = g.attributes.uv, M = g.morphAttributes.position, n = P.count;
    const src = g.index ? Uint32Array.from(g.index.array) : Uint32Array.from({ length: n }, (_, i) => i);
    const map = new Uint32Array(n), from = [], seen = new Map();
    for (let i = 0; i < n; i++) {
      const k = [P.getX(i), P.getY(i), P.getZ(i)].map((v) => v.toFixed(4)).join() + "|" + [N.getX(i), N.getY(i), N.getZ(i)].map((v) => Math.round(v * 24)).join() + (K ? "|" + [K.getX(i), K.getY(i), K.getZ(i)].map((v) => Math.round(v * 400)).join() : "") + (uv ? "|" + U.getX(i) + "," + U.getY(i) : "") + (mask ? mask(i) : "") + (M ? "|" + M.map((a) => [0, 1, 2].map((x) => a.array[i * 3 + x].toFixed(4)).join()).join() : "");
      let j = seen.get(k); if (j === undefined) { j = from.length; seen.set(k, j); from.push(i); } map[i] = j;
    }
    let idx = src.map((i) => map[i]); const c = from.length, pos = new Float32Array(c * 3), at = new Float32Array(c * 6);
    for (let j = 0; j < c; j++) { const i = from[j]; pos.set([P.getX(i), P.getY(i), P.getZ(i)], j * 3); at.set([N.getX(i), N.getY(i), N.getZ(i), K ? K.getX(i) : 1, K ? K.getY(i) : 1, K ? K.getZ(i) : 1], j * 6); }
    if (idx.length > 600) { const e = off / scale / S.getScale(pos, 3), w = e / 0.35, q = e / 0.05; [idx] = S.simplifyWithAttributes(idx, pos, 3, at, 6, [w, w, w, q, q, q], null, 0, e, []); /* 法線差 0.35、顏色差 0.05 算一份誤差 */ }
    const used = new Map(), order = []; idx = Array.from(idx, (j) => { let k = used.get(j); if (k === undefined) { k = order.length; used.set(j, k); order.push(j); } return k; });
    return { idx, vn: order.length, morph: !!M, points: order.map((j) => [pos[j * 3], pos[j * 3 + 1], pos[j * 3 + 2]]), write(d, at0, [fx, fy, fz, fr], w, ow) {
      const b8 = (v) => Math.max(0, Math.min(255, Math.round(v * 255))), s8 = (v) => Math.max(-127, Math.min(127, Math.round(v * 127)));
      order.forEach((j, k) => {
        const i = from[j], p = at0 + k * 16, dyed = mask?.(i), f = [fx, fy, fz]; for (let a = 0; a < 3; a++) { d.setInt16(p + a * 2, Math.round(((pos[j * 3 + a] - f[a]) / fr) * 32767), true); d.setInt8(p + 8 + a, s8(at[j * 6 + a])); }
        const c3 = uv ? [U.getX(i), U.getY(i), 0] : [0, 1, 2].map((a) => dyed ? at[j * 6 + 3 + a] : srgb(at[j * 6 + 3 + a])); c3.forEach((v, a) => d.setUint8(p + 12 + a, b8(v))); d.setUint8(p + 15, dyed ? 254 : bone); d.setUint16(p + 6, Math.min(65535, Math.round((Q ? Q.getX(i) : 0) * 65536)), true);
        if (M) for (let q = 0; q < 4; q++) for (let x = 0; x < 3; x++) { const v = Math.round(M[q].array[i * 3 + x] * 16384); if (Math.abs(v) > 32767) throw new Error("位移太大"); w[ow + k * 12 + q * 3 + x] = v; }
      });
    } };
  }
  const meshes = [];
  /** 幾塊合成一個模型。ball 是包住它的球，不給就照點算 */
  function store(list, tag, ball) {
    const vn = list.reduce((a, p) => a + p.vn, 0), n = list.reduce((a, p) => a + p.idx.length, 0); if (vn > 65535) throw new Error("點太多 " + tag); if (!n) throw new Error("空的 " + tag);
    const lo = [9e9, 9e9, 9e9], hi = [-9e9, -9e9, -9e9]; for (const p of list) for (const q of p.points) for (let a = 0; a < 3; a++) { lo[a] = Math.min(lo[a], q[a]); hi[a] = Math.max(hi[a], q[a]); }
    const mid = f4(lo.map((q, a) => (q + hi[a]) / 2)), fit = [...mid, +(Math.max(...mid.map((q, a) => Math.max(hi[a] - q, q - lo[a]))) + 0.0001).toFixed(5)]; // 位置存成 -32767…32767，乘回 fit 才是真的
    const buf = new ArrayBuffer(vn * 16), d = new DataView(buf), w = list[0].morph ? new Int16Array(vn * 12) : null, idx = new Uint16Array(n); let v = 0, o = 0;
    for (const p of list) { p.write(d, v * 16, fit, w, v * 12); for (const j of p.idx) idx[o++] = j + v; v += p.vn; }
    if (!ball) { let r = 0; for (const p of list) for (const q of p.points) r = Math.max(r, Math.hypot(...q.map((x, a) => x - mid[a]))); ball = [...mid, r * 1.02 + (w ? 0.12 : 0.02)]; }
    const m = { v: put(new Uint8Array(buf)), vn, i: put(idx), n, morph: w ? put(w) : -1, fit, ball: f4(ball) }; meshes.push(m); tally(tag, m); return meshes.length - 1;
  }

  // ---- 場景裡的一塊東西 → 畫幾次。四個點的平面和水的盒子共用一片一單位的，大小寫在矩陣裡
  const ids = new Map(), units = {}, items = [];
  const flat = (g) => { const a = g.attributes.position; if (a.count !== 4) return null; g.computeBoundingBox(); const s = g.boundingBox.getSize(new T.Vector3()); return s.z < 1e-6 ? ["xy", s.x, s.y, 1] : ["xz", s.x, 1, s.z]; };
  function meshOf(x, uv, water, tag) {
    const g = x.geometry; let u = flat(g); if (water) { const p = g.parameters; u = ["box", p.width, p.height, p.depth]; }
    if (u) { const [k, ...s] = u; units[k + uv] ??= store([thin(k === "box" ? new T.BoxGeometry(1, 1, 1) : k === "xy" ? new T.PlaneGeometry(1, 1) : new T.PlaneGeometry(1, 1).rotateX(-Math.PI / 2), { uv })], "平面"); return [units[k + uv], s]; } // 沒貼圖的平面不能帶座標：座標放在顏色那一格，會變成紅綠漸層
    if (!ids.has(g)) { const s = new T.Vector3().setFromMatrixScale(x.matrixWorld); ids.set(g, store([thin(g, { scale: Math.max(s.x, s.y, s.z), uv })], tag)); }
    return [ids.get(g), null];
  }
  /** part：館裡的白框和燈是 trim（看魚頁不畫），岩壁是 cliff（看魚頁換顏色） */
  function group(o, tag, { keep = false } = {}) {
    const p = o.position.clone(), parent = o.parent, draws = []; if (!keep) o.position.set(0, 0, 0); parent?.remove(o); o.updateMatrixWorld(true);
    o.traverse((x) => {
      if (!x.isMesh) return; const m = x.material, u = m.uniforms, d = { order: x.renderOrder, cast: x.castShadow, get: x.receiveShadow, two: m.side === T.DoubleSide, rough: m.roughness ?? 1, alpha: m.opacity ?? 1, sway: Object.hasOwn(m, "onBeforeCompile"), clear: !!m.transparent, a: [0, 0, 0], b: [0, 0, 0], rep: [1, 1] }; let uv = false;
      if (u) { d.kind = u.uF ? "sea" : u.uH ? "water" : "pool"; d.a = rgb(u.uC.value); if (u.uD) d.b = rgb(u.uD.value); uv = d.kind === "pool"; }
      else if (m.isMeshBasicMaterial) { d.kind = m.map ? "glare" : "flat"; uv = !!m.map; }
      else if (m.map) {
        const q = m.map.image.getContext("2d"), px = (X, Y) => f4([...q.getImageData(X, Y, 1, 1).data].slice(0, 3).map((v) => lin(v / 255)));
        d.kind = m.map.image.width === 512 ? "bed" : "tile"; [d.a, d.b] = d.kind === "bed" ? [px(1, 1), px(14, 14)] : [px(64, 64), px(0, 0)]; d.rep = f4(m.map.repeat.toArray()); uv = true;
      } else d.kind = "lit";
      const [mesh, s] = meshOf(x, uv, d.kind === "water", tag), M = x.matrixWorld.clone(); if (s) M.multiply(new T.Matrix4().makeScale(...s)); d.mesh = mesh; d.m = f4(M.elements);
      if (o.userData.trim?.includes(x)) d.part = "trim"; else if (o.userData.cliff === x) d.part = "cliff"; else if (d.kind === "flat" && s && x.renderOrder === 4) d.part = "top"; else if (d.kind === "flat" && s) d.part = "glass";
      draws.push(d); items.push([d, m]);
    });
    if (!keep) o.position.copy(p); parent?.add(o); return draws;
  }

  const zzz = (ms) => new Promise((r) => setTimeout(r, ms)); await zzz(400);
  const groups = {}, bumps = {}, KINDS = ["food", "ride", "fun", "shop"], CELL = 0.12;
  const bump = (f, { w, d }) => { const nx = Math.ceil(w / CELL), nz = Math.ceil(d / CELL), a = new Uint8Array(nx * nz); for (let z = 0; z < nz; z++) for (let x = 0; x < nx; x++) a[z * nx + x] = Math.min(255, Math.ceil(f((x + 0.5) * CELL - w / 2, (z + 0.5) * CELL - d / 2) * 100 - 1e-6)); return { at: put(a), nx, nz }; };
  // ---- 缸：四種 × 三級 × 前後排。造景用第一個（後排）、第五個（前排）缸位的樣子
  for (const k of KINDS) for (let lv = 0; lv < 3; lv++) for (const back of [true, false]) {
    const t = W.makeTank({ k, lv, ship: false, fish: [] }, back ? 0 : 4, back), key = `${k}/${lv}/${back ? "back" : "front"}`; groups["tank/" + key] = group(t, "造景"); bumps["tank/" + key] = bump(t.userData.bump, W.SIZE[lv]);
  }
  const hull = W.merge(W.wreck());
  for (let lv = 0; lv < 3; lv++) for (const back of [true, false]) {
    const s = W.SIZE[lv], g = new T.Group(), m = new T.Mesh(hull, W.rockMat), key = `ship/${lv}/${back ? "back" : "front"}`; m.castShadow = m.receiveShadow = true; m.rotation.set(0.1, 0.25, 0, "YXZ"); m.scale.setScalar(s.w / 3.6); m.position.set(s.w * 0.06, 0.12, back ? s.d * 0.12 : 0); g.add(m);
    groups[key] = group(g, "沉船"); bumps[key] = bump(W.bumps([hull.clone().toNonIndexed().applyMatrix4(m.matrix)], s), s);
  }
  // ---- 館：開了的五館、還沒開的工地（只留一種）
  for (let h = 0; h < 5; h++) groups["hall/" + h] = group(W.makeHall(h, true, h === 4), "館");
  // ---- 後場的過濾設備（跟等級走）、每館一塊空地上的東西、全館各一座的設施（售票亭、導覽板、飼料間、繁殖室、表演池）。每個名字是那一級多出來的，app 從最低一級疊上去
  if (!window.HallLots) await load("lots.js");
  for (const name of HallLots.names) groups[name] = group(HallLots.make(name), name.startsWith("filter/") ? "過濾設備" : name.startsWith("lot/") ? "空地" : "設施");
  groups["hall/site"] = group(W.makeHall(1, false, true), "館"); groups.plot = group(W.makePlot(), "館"); groups.sign = group(W.sign, "館");
  { const b = W.boat, g = new T.Group(); g.add(...b.children.map((m) => m.clone())); const m = g.children[0]; m.scale.setScalar(1.7); m.updateMatrixWorld(true); const d = group(g, "館"); d[0].m = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]; groups.boat = d; }
  const loose = W.scene.children.filter((x) => x.isMesh), sea = loose.find((x) => x.material.uniforms); groups.sea = group(sea, "館", { keep: true }); groups.shore = loose.filter((x) => x !== sea).flatMap((x) => group(x, "館", { keep: true }));

  // ---- 魚。長寬高照草稿的大小算好
  const R0 = [0, 1.4, 1.18, 1.05], { Mold, FISH } = Creatures.kit, fish = {}, SIZE_OF = { D01: 1, D02: 1, V01: 2, D04: 3, D10: 1, D05: 1, D12: 2, V03: 3, V02: 1, D03: 1, D06: 2, D11: 3, F03: 1, F02: 1, D08: 2, D07: 3, D09: 2, F01: 1, S01: 1, S02: 2, S03: 3 };
  const ends = (g, s) => { g.computeBoundingBox(); const b = g.boundingBox, m = (k) => Math.max(-b.min[k], b.max[k]) * s; return f4([m("x"), m("z"), -b.min.y * s, b.max.y * s]); };
  for (const id in SIZE_OF) {
    const s = R0[SIZE_OF[id]], g = Creatures.fish(id).children[0].geometry, i = FISH[id](new Mold());
    fish[id] = { mesh: store([thin(g, { scale: s, off: FISH_OFF })], "魚"), ext: ends(g, s), scale: s, rate: i.rate ?? 1, amp: i.amp ?? 1, crawl: !!i.crawl, flap: !!i.flapOnly };
  }
  // ---- 記帳小魚：七種體型，顏色留給 app 上。紅 背、綠 肚子、藍 鰭、都沒有的是鰭尖；眼睛照原本的顏色
  const bodies = {}, little = {}, D = DexSmall, eye = D.Fine.prototype.eye; let eyes = [];
  D.Fine.prototype.eye = function (p, r, d, o) { const a = this.pos.length / 3; eye.call(this, p, r, d, o); eye.call(this, [p[0], p[1], -p[2]], r, [d[0], d[1], -d[2]], o); eyes.push([a, this.pos.length / 3]); return this; };
  for (const b of ["round", "long", "tall", "fan", "cat", "oval", "disc"]) {
    eyes = []; D.LOOKS.x = [b, { back: "#ff0000", belly: "#00ff00", fin: "#0000ff", tip: "#000000" }]; const { m, wave } = D.make("x"), g = m.geometry(0.44, wave), mask = (i) => !eyes.some(([a, z]) => i >= a && i < z), s = R0[1];
    bodies[b] = { mesh: store([thin(g, { scale: s, mask, off: FISH_OFF })], "小魚"), ext: ends(g, s), scale: s, rate: 1, amp: 1, crawl: false, flap: false };
  }
  delete D.LOOKS.x; D.Fine.prototype.eye = eye;
  for (const n in D.LOOKS) { const [body, o] = D.LOOKS[n], tame = (v) => 1 + ((v ?? 1) - 1) * 0.7; little["s" + n] = { body, tall: +tame(o.h).toFixed(3), wide: +tame(o.w).toFixed(3), back: rgb(col(o.back)), belly: rgb(col(o.belly)), fin: rgb(col(o.fin)), tip: rgb(col(o.tip)) }; }

  // ---- 人：身體、兩手、兩腳、手上的東西合成一個模型，點上記著自己是哪一塊
  const people = {}; for (const [kind, n] of [["class", 12], ["photo", 12], ["date", 12], ["staff", 5]]) people[kind] = Array.from({ length: n }, (_, i) => {
    const rig = Creatures.person(kind, i).children[0], [body, a0, a1, l0, l1] = rig.children, hold = a0.children[0], list = [[body, 0], [a0, 1], [a1, 2], [l0, 3], [l1, 4], ...(hold ? [[hold, 5]] : [])];
    const top = new T.Box3().setFromObject(rig), m = top.getCenter(new T.Vector3()), r = top.getSize(new T.Vector3()).length() / 2;
    return { mesh: store(list.map(([x, bone]) => thin(x.geometry, { bone })), "人", [m.x, m.y, m.z, r + 0.25]), arm: f4([a0.position.y, a0.position.z]), leg: f4([l0.position.y, l0.position.z]), hand: hold ? f4(hold.position.toArray()) : null };
  });

  // ---- 看魚頁：細框、檯子、光條、遠處的圖。照草稿真的打開一次來抄
  const stage = {}, rooms = {}, show = {}; let seen = null; T.Scene.prototype.onBeforeRender = function () { seen = this; };
  const png = async (c) => { const o = document.createElement("canvas"); o.width = 1024; o.height = 256; const q = o.getContext("2d"); q.imageSmoothingQuality = "high"; q.drawImage(c, 0, 0, 1024, 256); const b = await new Promise((r) => o.toBlob(r, "image/png")), a = new Uint8Array(await b.arrayBuffer()); return { at: put(a), size: a.length }; };
  const day33 = JSON.parse(JSON.stringify(Draft.g)); day33.sites = [0, 1, 2, null, null, null].map((lv) => lv === null ? null : { k: "food", hall: 0, lv, fish: ["D02"], ship: false, due: 0 }); day33.halls = 1; World.sync(day33, {});
  for (let lv = 0; lv < 3; lv++) {
    World.watchTank(lv); await zzz(500); const dress = seen.children.find((x) => x.userData?.bubbles), { far, near } = dress.userData, mine = dress.children.filter((x) => x.isMesh && x.material.isMeshStandardMaterial), strip = near.children.find((x) => x.isMesh && x.material.isMeshBasicMaterial);
    stage[lv] = { stand: store([thin(mine[0].geometry)], "看魚的框"), trim: store([thin(mine[1].geometry)], "看魚的框"), strip: store([thin(strip.geometry)], "看魚的框") };
    if (!lv) rooms.day = await png(far.children.find((x) => x.material.map).material.map.image);
  }
  World.dark(true); await zzz(500); rooms.night = await png(seen.children.find((x) => x.userData?.bubbles).userData.far.children.find((x) => x.material.map).material.map.image);

  // ---- 沉船以外的造景：七種 × 三級 × 前後排 × 三個位置。每種的模型只存一份（先放最大的，減三角形照最大的算），位置只差矩陣
  await load("decor.js");
  for (const id of TankDecor.ids) for (let lv = 2; lv >= 0; lv--) for (const back of [true, false]) for (let at = 0; at < 3; at++) {
    const s = W.SIZE[lv], { group: g, solids } = TankDecor.place(id, s, back, at), key = `decor/${id}/${lv}/${back ? "back" : "front"}/${at}`;
    groups[key] = group(g, "造景 " + id); bumps[key] = bump(W.bumps(solids, s), s);
  }

  // ---- 白天和晚上的顏色、燈
  const look = {}, kinds = {};
  const lights = (sc) => { const l = {}; sc.traverse((x) => { if (x.isHemisphereLight) l.hemi = f4([x.intensity, ...x.color.toArray(), ...x.groundColor.toArray()]); if (x.isDirectionalLight) l[x.castShadow ? "sun" : "fill"] = f4([x.intensity, ...x.color.toArray()]); }); return l; };
  for (const [mode, on] of [["night", true], ["day", false]]) {
    World.watchTank(0); World.dark(on); await zzz(300); const q = Style.show, spot = seen.children.find((x) => x.isSpotLight), dir = seen.children.filter((x) => x.isDirectionalLight), hemi = seen.children.find((x) => x.isHemisphereLight);
    show[mode] = { top: rgb(col(q.top)), low: rgb(col(q.low)), floor: rgb(col(q.floor)), stand: rgb(col(q.stand)), trim: rgb(col(q.trim)), cliff: Object.fromEntries(KINDS.map((k) => [k, rgb(col(q.cliff[k]))])), key: f4([spot.intensity, ...spot.color.toArray()]), rim: f4([dir[0].intensity, ...dir[0].color.toArray()]), front: f4([dir[1].intensity, ...dir[1].color.toArray()]), hemi: f4([hemi.intensity, ...hemi.color.toArray(), ...hemi.groundColor.toArray()]) };
    World.watchTank(null); await zzz(300); look[mode] = { ...lights(W.scene), sea: rgb(col(Style.hall.sea)), foam: rgb(col(Style.hall.foam)), people: rgb(col(Style.hall.people)) };
    for (const [d, m] of items) d[mode] = m.color ? rgb(m.color) : [1, 1, 1];
  }
  for (const k of KINDS) { const w = col(Style.TINT[k]), lit = w.clone().lerp(col("#9ff5ee"), 0.5); kinds[k] = { water: rgb(w), lit: rgb(lit), floor: rgb(w.clone().lerp(lit, 0.3)), strip: rgb(lit.clone().lerp(col("#ffffff"), 0.35)), fog: f4(w.clone().lerp(col("#06284c"), 0.8).toArray().map(srgb)) }; }

  const total = new Uint8Array(size); let o = 0; for (const c of chunks) { total.set(c, o); o += c.length; }
  let s = ""; for (let i = 0; i < total.length; i += 32768) s += String.fromCharCode(...total.subarray(i, i + 32768));
  const tris = Object.fromEntries(Object.entries(groups).map(([k, l]) => [k, l.reduce((a, d) => a + meshes[d.mesh].n / 3, 0)]));
  return { json: { version: 2, size, meshes, groups, bumps, fish, bodies, little, people, stage, rooms, look, kinds, show }, blob: btoa(s), report: { report, tris } };
}

let bad = 0;
try {
  let tab; for (let i = 0; i < 60 && !tab; i++) { try { tab = (await (await fetch(`http://127.0.0.1:${port}/json`)).json()).find((t) => t.type === "page" && t.url.includes("47312")); } catch {} if (!tab) await zz(300); }
  const ws = new WebSocket(tab.webSocketDebuggerUrl); await new Promise((r) => (ws.onopen = r)); let n = 0; const wait = {}; ws.onmessage = (m) => { const d = JSON.parse(m.data); wait[d.id]?.(d.result); };
  const cmd = (method, params = {}) => new Promise((r) => { const id = ++n; wait[id] = r; ws.send(JSON.stringify({ id, method, params })); });
  const ev = (expression) => cmd("Runtime.evaluate", { expression, awaitPromise: true, returnByValue: true }).then((r) => { if (r.exceptionDetails) throw new Error(r.exceptionDetails.exception?.description || "頁面出錯"); return r.result.value; });
  for (let i = 0; i < 100 && !(await ev("!!(window.World?.kit.scene && World.mem.geometries > 50)")); i++) await zz(200);
  await zz(2500);
  const press = (t) => ev(`[...document.querySelectorAll("#opts button")].find((b)=>b.textContent.trim()===${JSON.stringify(t)}).click()`);
  await press("減少動態"); await zz(600);
  if (shots) {
    const snap = async (f) => { await zz(900); const b = await ev(`(()=>{const r=document.getElementById("phone").getBoundingClientRect();return[r.x,r.y,r.width,r.height]})()`), d = await cmd("Page.captureScreenshot", { format: "png", clip: { x: b[0], y: b[1], width: b[2], height: b[3], scale: 1 } }); fs.writeFileSync(path.join(shots, f), Buffer.from(d.data, "base64")); };
    fs.mkdirSync(shots, { recursive: true });
    for (const [h, name] of [[0, "淺海館"], [1, "珊瑚館"]]) { await ev(`document.querySelector('[data-a="hall:${h}"]').click()`); await snap(`草稿-${name}-白天.png`); await press("深色"); await snap(`草稿-${name}-晚上.png`); await press("深色"); }
    await ev(`location.hash="J"`); await zz(1500); await snap("草稿-看魚-白天.png"); await ev(`location.hash="C"`); await zz(900);
  }
  const { json, blob, report } = await ev(`(${collect})()`), head = Buffer.from(JSON.stringify(json)), pad = (16 - ((8 + head.length) % 16)) % 16, first = Buffer.alloc(8);
  first.write("MUS2", 0, "latin1"); first.writeUInt32LE(head.length + pad, 4); fs.writeFileSync(out, Buffer.concat([first, head, Buffer.alloc(pad, 0x20), Buffer.from(blob, "base64")]));
  console.log(out, Math.round(fs.statSync(out).size / 1024) + " KB", "說明 " + Math.round(head.length / 1024) + " KB", json.meshes.length + " 個模型"); console.table(report.report); console.log(JSON.stringify(report.tris));
  ws.close();
} catch (x) { console.error(x); bad = 1; }
chrome.kill(); srv.close(); await zz(500); try { fs.rmSync(prof, { recursive: true, force: true, maxRetries: 5 }); } catch {} process.exit(bad);
