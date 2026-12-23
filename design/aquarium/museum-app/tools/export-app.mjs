// 把草稿的館匯出成 app 讀的 Museum3D.bin（樣張用：第 33 天那個館，連造景的位置都跟草稿一樣）。
//   node design/aquarium/museum-app/tools/export-app.mjs [--shots 資料夾]
// 打開草稿 → 走一遍場景 → 併掉重複的點、減三角形（meshoptimizer）→ 寫出檔案。加 --shots 會順便拍同一刻的草稿，拿來並排比。
// 要 Node 22 以上、裝了 Chrome、連得到 cdn.jsdelivr.net。檔案格式看 ios/Packages/FinanceCore/Sources/FinanceCore/Museum3DPack.swift。
import { spawn } from "node:child_process"; import fs from "node:fs"; import http from "node:http"; import os from "node:os"; import path from "node:path";
const root = path.resolve(import.meta.dirname, ".."), repo = path.resolve(root, "../../.."), out = path.join(repo, "ios/AIFinance/Resources/Museum3D.bin");
const arg = (k) => { const i = process.argv.indexOf(k); return i < 0 ? "" : process.argv[i + 1]; }, shots = arg("--shots"), zz = (ms) => new Promise((r) => setTimeout(r, ms));
const TYPE = { ".html": "text/html", ".js": "text/javascript", ".css": "text/css" };
const srv = http.createServer((q, r) => { const f = path.join(root, decodeURIComponent(q.url.split("?")[0])); fs.readFile(f, (e, b) => { r.writeHead(e ? 404 : 200, { "content-type": TYPE[path.extname(f)] || "application/octet-stream" }); r.end(e ? "" : b); }); });
await new Promise((ok, no) => { srv.once("error", no); srv.listen(47312, "127.0.0.1", ok); });
const prof = fs.mkdtempSync(path.join(os.tmpdir(), "mus-")), port = 9300 + Math.floor(Math.random() * 500);
const chrome = spawn(process.env.CHROME || "C:/Program Files/Google/Chrome/Application/chrome.exe", ["--headless=new", `--remote-debugging-port=${port}`, `--user-data-dir=${prof}`, "--no-first-run", "--window-size=1100,1000", "--force-device-scale-factor=2", "http://127.0.0.1:47312/index.html#C"], { stdio: "ignore" });

/** 在草稿頁面裡跑：收集場景，回傳 { json, blob(base64) }。 */
async function collect() {
  const T = THREE, { MeshoptSimplifier: S } = await import("https://cdn.jsdelivr.net/npm/meshoptimizer@0.21.0/meshopt_simplifier.module.js"); await S.ready; S.useExperimentalFeatures = true;
  const OFF = 0.006; // 減完的面最多離原本多遠（場景單位；手機上一單位約 24 點）
  const chunks = []; let size = 0; const put = (a) => { const o = size, b = new Uint8Array(a.buffer, a.byteOffset, a.byteLength); chunks.push(b); size += b.length; const pad = (16 - (size % 16)) % 16; if (pad) { chunks.push(new Uint8Array(pad)); size += pad; } return o; };
  const srgb = (v) => (v <= 0.0031308 ? v * 12.92 : 1.055 * v ** (1 / 2.4) - 0.055), lin = (v) => (v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4), f4 = (a) => [...a].map((v) => +v.toFixed(5));
  const count = { before: 0, after: 0, verts: 0 };
  function pack(g, scale, keepUV) {
    const P = g.attributes.position, N = g.attributes.normal, K = g.attributes.color, W = g.attributes.sw, U = g.attributes.uv, M = g.morphAttributes.position, n = P.count;
    const src = g.index ? Uint32Array.from(g.index.array) : Uint32Array.from({ length: n }, (_, i) => i); count.before += src.length / 3;
    // 併重複的點。魚有位移資料，原本就共用點，不併
    const map = new Uint32Array(n), from = []; if (M) { for (let i = 0; i < n; i++) { map[i] = i; from.push(i); } } else {
      const seen = new Map(); for (let i = 0; i < n; i++) {
        const k = [P.getX(i), P.getY(i), P.getZ(i)].map((v) => v.toFixed(4)).join() + "|" + [N.getX(i), N.getY(i), N.getZ(i)].map((v) => Math.round(v * 24)).join() + (K ? "|" + [K.getX(i), K.getY(i), K.getZ(i)].map((v) => Math.round(v * 400)).join() : "") + (keepUV ? "|" + U.getX(i) + "," + U.getY(i) : "");
        let j = seen.get(k); if (j === undefined) { j = from.length; seen.set(k, j); from.push(i); } map[i] = j;
      }
    }
    let idx = src.map((i) => map[i]); const c = from.length, pos = new Float32Array(c * 3), at = new Float32Array(c * 6);
    for (let j = 0; j < c; j++) { const i = from[j]; pos.set([P.getX(i), P.getY(i), P.getZ(i)], j * 3); at.set([N.getX(i), N.getY(i), N.getZ(i), K ? K.getX(i) : 1, K ? K.getY(i) : 1, K ? K.getZ(i) : 1], j * 6); }
    if (idx.length > 600) { const e = OFF / scale / S.getScale(pos, 3), w = e / 0.35, q = e / 0.05; [idx] = S.simplifyWithAttributes(idx, pos, 3, at, 6, [w, w, w, q, q, q], null, 0, e, []); /* 法線差 0.35、顏色差 0.05 算一份誤差 */ }
    const used = new Map(), order = []; idx = idx.map((j) => { let k = used.get(j); if (k === undefined) { k = order.length; used.set(j, k); order.push(j); } return k; });
    count.after += idx.length / 3; count.verts += order.length;
    const buf = new ArrayBuffer(order.length * 24), d = new DataView(buf), b8 = (v) => Math.max(0, Math.min(255, Math.round(v * 255))), s8 = (v) => Math.max(-127, Math.min(127, Math.round(v * 127)));
    order.forEach((j, k) => {
      const i = from[j], o = k * 24; for (let a = 0; a < 3; a++) { d.setFloat32(o + a * 4, pos[j * 3 + a], true); d.setInt8(o + 12 + a, s8(at[j * 6 + a])); }
      const col = keepUV ? [U.getX(i), U.getY(i), 0] : [0, 1, 2].map((a) => srgb(at[j * 6 + 3 + a])); col.forEach((v, a) => d.setUint8(o + 16 + a, b8(v))); d.setUint8(o + 19, 255); d.setFloat32(o + 20, W ? W.getX(i) : 0, true);
    });
    const mesh = { v: put(new Uint8Array(buf)), vn: order.length, i: put(idx), n: idx.length, morph: -1 };
    if (M) { const a = new Float32Array(order.length * 12); order.forEach((j, k) => { for (let q = 0; q < 4; q++) for (let x = 0; x < 3; x++) a[k * 12 + q * 3 + x] = M[q] ? M[q].array[from[j] * 3 + x] : 0; }); mesh.morph = put(a); }
    return mesh;
  }

  let scene = null; T.Scene.prototype.onBeforeRender = function () { scene = this; }; const frame = () => new Promise((r) => setTimeout(r, 400)); await frame();
  const meshes = [], ids = new Map(), draws = [], items = [], look = {};
  const lights = () => { const l = {}; scene.traverse((x) => { if (x.isHemisphereLight) l.hemi = [x.intensity, ...x.color.toArray(), ...x.groundColor.toArray()].map((v) => +v.toFixed(5)); if (x.isDirectionalLight) l[x.castShadow ? "sun" : "fill"] = [x.intensity, ...x.color.toArray()].map((v) => +v.toFixed(5)); }); return l; };
  scene.updateMatrixWorld(true);
  scene.traverse((x) => {
    if (!x.isMesh) return; for (let p = x; p; p = p.parent) if (!p.visible) return;
    const m = x.material, u = m.uniforms, o = { order: x.renderOrder, m: f4(x.matrixWorld.elements), cast: x.castShadow, get: x.receiveShadow, two: m.side === T.DoubleSide, rough: m.roughness ?? 1, alpha: m.opacity ?? 1, sway: Object.hasOwn(m, "onBeforeCompile"), a: [0, 0, 0], b: [0, 0, 0], rep: [1, 1] }; let uv = false;
    if (u) { o.kind = u.uF ? "sea" : u.uH ? "water" : "pool"; o.a = f4(u.uC.value.toArray()); if (u.uD) { o.b = f4(u.uD.value.toArray()); o.rep = [u.uH.value, 0]; } uv = o.kind === "pool"; }
    else if (m.isMeshBasicMaterial) { o.kind = m.map ? "glare" : "flat"; uv = !!m.map; }
    else if (m.map) {
      const q = m.map.image.getContext("2d"), px = (X, Y) => f4([...q.getImageData(X, Y, 1, 1).data].slice(0, 3).map((v) => lin(v / 255)));
      o.kind = m.map.image.width === 512 ? "bed" : "tile"; [o.a, o.b] = o.kind === "bed" ? [px(1, 1), px(14, 14)] : [px(64, 64), px(0, 0)]; o.rep = f4(m.map.repeat.toArray()); uv = true;
    } else o.kind = "lit";
    const g = x.geometry; if (!ids.has(g)) { ids.set(g, meshes.length); const s = new T.Vector3().setFromMatrixScale(x.matrixWorld); meshes.push(pack(g, Math.max(s.x, s.y, s.z), uv)); }
    o.mesh = ids.get(g); if (m.transparent) o.clear = true; if (x.morphTargetInfluences?.length === 4) o.wave = f4(x.morphTargetInfluences); draws.push(o); items.push(x);
  });
  const tone = (k) => { look[k] = lights(); items.forEach((x, i) => { const c = x.material.color; draws[i][k] = c ? f4(c.toArray()) : [1, 1, 1]; if (draws[i].kind === "sea") look[k].sea = f4(x.material.uniforms.uC.value.toArray()), look[k].foam = f4(x.material.uniforms.uF.value.toArray()); }); };
  tone("day"); World.dark(true); await frame(); tone("night"); World.dark(false); await frame();
  const SIZE = [[3.3, 2.3, 1.75], [3.75, 2.6, 1.95], [4.2, 2.9, 2.15]], sites = Draft.g.sites.map((t, i) => { const c = i % 6, back = c < 3, [w, d, h] = SIZE[t?.lv || 0]; return { x: ((back ? c : 5 - c) - 1) * 4.75 - 0.75, z: -Math.floor(i / 6) * 11.4 + (back ? -3.75 : 3.75), w, d, h, tank: !!t }; });
  const total = new Uint8Array(size); let o = 0; for (const c of chunks) { total.set(c, o); o += c.length; }
  let s = ""; for (let i = 0; i < total.length; i += 32768) s += String.fromCharCode(...total.subarray(i, i + 32768));
  return { json: { version: 1, meshes, draws, look, sites }, blob: btoa(s), count };
}

let bad = 0;
try {
  let tab; for (let i = 0; i < 60 && !tab; i++) { try { tab = (await (await fetch(`http://127.0.0.1:${port}/json`)).json()).find((t) => t.type === "page" && t.url.includes("47312")); } catch {} if (!tab) await zz(300); }
  const ws = new WebSocket(tab.webSocketDebuggerUrl); await new Promise((r) => (ws.onopen = r)); let n = 0; const wait = {}; ws.onmessage = (m) => { const d = JSON.parse(m.data); wait[d.id]?.(d.result); };
  const cmd = (method, params = {}) => new Promise((r) => { const id = ++n; wait[id] = r; ws.send(JSON.stringify({ id, method, params })); });
  const ev = (expression) => cmd("Runtime.evaluate", { expression, awaitPromise: true, returnByValue: true }).then((r) => { if (r.exceptionDetails) throw new Error(r.exceptionDetails.exception?.description || "頁面出錯"); return r.result.value; });
  for (let i = 0; i < 100 && !(await ev("!!(window.World && World.mem.geometries > 50)")); i++) await zz(200);
  await zz(2500);
  const press = (t) => ev(`[...document.querySelectorAll("#opts button")].find((b)=>b.textContent.trim()===${JSON.stringify(t)}).click()`);
  await press("減少動態"); await zz(600); // 停住：匯出的魚和拍到的魚在同一個位置
  const { json, blob, count } = await ev(`(${collect})()`), head = Buffer.from(JSON.stringify(json)), pad = (16 - ((8 + head.length) % 16)) % 16, first = Buffer.alloc(8);
  first.write("MUS1", 0, "latin1"); first.writeUInt32LE(head.length + pad, 4); fs.writeFileSync(out, Buffer.concat([first, head, Buffer.alloc(pad, 0x20), Buffer.from(blob, "base64")]));
  console.log(out, Math.round(fs.statSync(out).size / 1024) + " KB", json.meshes.length + " 個模型", json.draws.length + " 次", count);
  if (shots) {
    const snap = async (f) => { await zz(900); const b = await ev(`(()=>{const r=document.getElementById("phone").getBoundingClientRect();return[r.x,r.y,r.width,r.height]})()`), d = await cmd("Page.captureScreenshot", { format: "png", clip: { x: b[0], y: b[1], width: b[2], height: b[3], scale: 1 } }); fs.writeFileSync(path.join(shots, f), Buffer.from(d.data, "base64")); };
    fs.mkdirSync(shots, { recursive: true });
    for (const [h, name] of [[0, "淺海館"], [1, "珊瑚館"]]) {
      await ev(`document.querySelector('[data-a="hall:${h}"]').click()`); await snap(`草稿-${name}-白天.png`); await press("深色"); await snap(`草稿-${name}-晚上.png`); await press("深色");
      console.log(name, await ev(`JSON.stringify({labels:[...document.querySelectorAll("#over>*")].map(x=>[x.dataset.i,x.dataset.w,x.className,x.innerText,x.style.transform]),dock:document.getElementById("dock").innerHTML,purse:document.getElementById("purse").innerText,view:World.view})`));
    }
  }
  ws.close();
} catch (x) { console.error(x); bad = 1; }
chrome.kill(); srv.close(); await zz(500); try { fs.rmSync(prof, { recursive: true, force: true, maxRetries: 5 }); } catch {} process.exit(bad);
