// 拍館外觀：node design/aquarium/museum-app/tools/building-shoot.mjs --out 資料夾 [--lit 0,3,6]
// 每一種裝好的數量各拍白天、晚上。樣子改 building.js。要 Node 22 以上、裝了 Chrome、連得到 cdn.jsdelivr.net。
import { spawn } from "node:child_process"; import fs from "node:fs"; import http from "node:http"; import os from "node:os"; import path from "node:path";
const root = path.resolve(import.meta.dirname, ".."), arg = (k) => { const i = process.argv.indexOf(k); return i < 0 ? "" : process.argv[i + 1]; };
const TYPE = { ".html": "text/html", ".js": "text/javascript" }, zz = (ms) => new Promise((r) => setTimeout(r, ms));
const srv = http.createServer((q, r) => { const f = path.join(root, decodeURIComponent(q.url.split("?")[0])); fs.readFile(f, (e, b) => { r.writeHead(e ? 404 : 200, { "content-type": TYPE[path.extname(f)] || "application/octet-stream" }); r.end(e ? "" : b); }); }).listen(47303, "127.0.0.1");
await new Promise((ok, no) => { srv.once("listening", ok); srv.once("error", no); });
const prof = fs.mkdtempSync(path.join(os.tmpdir(), "dex-")), port = 9300 + Math.floor(Math.random() * 500);
const chrome = spawn(process.env.CHROME || "C:/Program Files/Google/Chrome/Application/chrome.exe", ["--headless=new", `--remote-debugging-port=${port}`, `--user-data-dir=${prof}`, "--no-first-run", "--use-angle=swiftshader", "--enable-unsafe-swiftshader", "http://127.0.0.1:47303/tools/building-shoot.html"], { stdio: "ignore" });
let bad = 0;
try {
  let tab; for (let i = 0; i < 60 && !tab; i++) { try { tab = (await (await fetch(`http://127.0.0.1:${port}/json`)).json()).find((t) => t.type === "page" && t.url.includes("building-shoot")); } catch {} if (!tab) await zz(300); }
  const ws = new WebSocket(tab.webSocketDebuggerUrl); await new Promise((r) => (ws.onopen = r)); let n = 0; const wait = {}; ws.onmessage = (m) => { const d = JSON.parse(m.data); wait[d.id]?.(d.result); };
  const ev = (expression) => new Promise((r) => { const id = ++n; wait[id] = r; ws.send(JSON.stringify({ id, method: "Runtime.evaluate", params: { expression, awaitPromise: true, returnByValue: true } })); }).then((r) => { if (r.exceptionDetails) throw new Error(r.exceptionDetails.exception?.description || "頁面出錯"); return r.result.value; });
  for (let i = 0; i < 100 && !(await ev("!!window.Building")); i++) await zz(200);
  const save = async (js, f) => { const t = Date.now(), b = Buffer.from((await ev(js)).split(",")[1], "base64"); fs.writeFileSync(f, b); console.log(f, Math.round(b.length / 1024) + " KB", ((Date.now() - t) / 1000).toFixed(1) + " 秒"); };
  const out = path.resolve(arg("--out") || "."); fs.mkdirSync(out, { recursive: true });
  for (const n of (arg("--lit") || "0,1,2,3,4,5,6").split(",")) for (const k of [0, 1]) await save(`Building.shot(${n}, ${!!k})`, path.join(out, `building-${n}-${k ? "dark" : "light"}.png`));
  ws.close();
} catch (x) { console.error(x); bad = 1; }
chrome.kill(); srv.close(); await zz(500); try { fs.rmSync(prof, { recursive: true, force: true, maxRetries: 5 }); } catch {} process.exit(bad);
