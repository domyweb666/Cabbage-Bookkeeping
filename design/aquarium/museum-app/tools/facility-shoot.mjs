// 拍全館各一座的設施（售票亭、導覽板、飼料間、繁殖室、表演池）各級的樣子，和預設鏡頭下的第一館、第五館：
//   node design/aquarium/museum-app/tools/facility-shoot.mjs --root museum-app 資料夾 --out 資料夾 [--only 檔名裡的字]
// 樣子改 lots.js（跟草稿其他檔放一起，不在版控裡）。頁面和 lots-shoot 共用。要 Node 22 以上、裝了 Chrome、連得到 cdn.jsdelivr.net。
import { spawn } from "node:child_process"; import fs from "node:fs"; import http from "node:http"; import os from "node:os"; import path from "node:path";
const arg = (k) => { const i = process.argv.indexOf(k); return i < 0 ? "" : process.argv[i + 1]; }, here = import.meta.dirname, root = path.resolve(arg("--root") || path.resolve(here, ".."));
const TYPE = { ".html": "text/html", ".js": "text/javascript" }, zz = (ms) => new Promise((r) => setTimeout(r, ms));
const srv = http.createServer((q, r) => { const u = decodeURIComponent(q.url.split("?")[0]), f = u.startsWith("/tools/lots-shoot.") ? path.join(here, path.basename(u)) : path.join(root, u); fs.readFile(f, (e, b) => { r.writeHead(e ? 404 : 200, { "content-type": TYPE[path.extname(f)] || "application/octet-stream" }); r.end(e ? "" : b); }); }).listen(47305, "127.0.0.1");
await new Promise((ok, no) => { srv.once("listening", ok); srv.once("error", no); });
const prof = fs.mkdtempSync(path.join(os.tmpdir(), "fac-")), port = 9300 + Math.floor(Math.random() * 500);
const chrome = spawn(process.env.CHROME || "C:/Program Files/Google/Chrome/Application/chrome.exe", ["--headless=new", `--remote-debugging-port=${port}`, `--user-data-dir=${prof}`, "--no-first-run", "--use-angle=swiftshader", "--enable-unsafe-swiftshader", "http://127.0.0.1:47305/tools/lots-shoot.html"], { stdio: "ignore" });
let bad = 0;
try {
  let tab; for (let i = 0; i < 60 && !tab; i++) { try { tab = (await (await fetch(`http://127.0.0.1:${port}/json`)).json()).find((t) => t.type === "page" && t.url.includes("lots-shoot")); } catch {} if (!tab) await zz(300); }
  const ws = new WebSocket(tab.webSocketDebuggerUrl); await new Promise((r) => (ws.onopen = r)); let n = 0; const wait = {}; ws.onmessage = (m) => { const d = JSON.parse(m.data); wait[d.id]?.(d.result); };
  const ev = (expression) => new Promise((r) => { const id = ++n; wait[id] = r; ws.send(JSON.stringify({ id, method: "Runtime.evaluate", params: { expression, awaitPromise: true, returnByValue: true } })); }).then((r) => { if (r.exceptionDetails) throw new Error(r.exceptionDetails.exception?.description || "頁面出錯"); return r.result.value; });
  for (let i = 0; i < 100 && !(await ev("!!window.LotShots")); i++) await zz(200);
  const out = path.resolve(arg("--out") || "."), only = arg("--only"); fs.mkdirSync(out, { recursive: true });
  const save = async (name, o) => { if (only && !name.includes(only)) return; const b = Buffer.from((await ev(`LotShots.look(${JSON.stringify(o)})`)).split(",")[1], "base64"), f = path.join(out, name + ".png"); fs.writeFileSync(f, b); console.log(f, Math.round(b.length / 1024) + " KB"); };
  // 近看：每樣設施各級。館的座標，跟 lots.js 的位置一樣
  const NEAR = { 售票亭: ["booth", 0, [-6.9, 0.9, 0.2], 5.5, 5], 導覽板: ["board", 0, [-1, 0.9, 0], 5.5, 5], 飼料間: ["pantry", 0, [8.7, 0.5, 2.2], 6, 5.5], 繁殖室: ["nursery", 4, [4.65, 0.6, 0], 5, 4.5], 表演池: ["pool", 4, [-10.3, 0.5, -0.8], 6.5, 6] };
  const base = { 0: { booth: 3, board: 3, pantry: 3 }, 4: { nursery: 3, pool: 3 } };
  for (const [name, [key, hall, at, wide, tall]] of Object.entries(NEAR)) for (let lv = 0; lv <= 3; lv++) await save(`設施-近看-${name}${lv}級`, { hall, at, wide, tall, px: 130, people: true, lot: { kind: "gift", level: 3 }, fac: { ...base[hall], [key]: lv } });
  // 預設鏡頭：手機上館那一頁（寬 420 點、露出來 250 點高，一單位 20 點，這裡放大兩倍）和保證看得到的那一塊（16.4 × 12.5）
  const HOME = [-0.65, 0.9, -0.1];
  for (const [name, hall, fac] of [["第一館-都0級", 0, { booth: 0, pantry: 0 }], ["第一館-都1級", 0, { booth: 1, board: 1, pantry: 1 }], ["第一館-都2級", 0, { booth: 2, board: 2, pantry: 2 }], ["第一館-都3級", 0, { booth: 3, board: 3, pantry: 3 }], ["第五館-還沒蓋", 4, { nursery: 0, pool: 0 }], ["第五館-都1級", 4, { nursery: 1, pool: 1 }], ["第五館-都3級", 4, { nursery: 3, pool: 3 }]]) {
    const o = { hall, fac, people: true, at: HOME, lot: { kind: "snack", level: 3 } };
    await save(`設施-預設鏡頭-${name}`, { ...o, wide: 21, tall: 12.5, px: 80 }); await save(`設施-保證看得到-${name}`, { ...o, wide: 16.4, tall: 12.5, px: 80 });
  }
  ws.close();
} catch (x) { console.error(x); bad = 1; }
chrome.kill(); srv.close(); await zz(500); try { fs.rmSync(prof, { recursive: true, force: true, maxRetries: 5 }); } catch {} process.exit(bad);
