// 拍後場的過濾設備和空地：node design/aquarium/museum-app/tools/lots-shoot.mjs --root museum-app 資料夾 --out 資料夾
// 樣子改 lots.js（跟草稿其他檔放一起，不在版控裡）。要 Node 22 以上、裝了 Chrome、連得到 cdn.jsdelivr.net。
import { spawn } from "node:child_process"; import fs from "node:fs"; import http from "node:http"; import os from "node:os"; import path from "node:path";
const arg = (k) => { const i = process.argv.indexOf(k); return i < 0 ? "" : process.argv[i + 1]; }, here = import.meta.dirname, root = path.resolve(arg("--root") || path.resolve(here, ".."));
const TYPE = { ".html": "text/html", ".js": "text/javascript" }, zz = (ms) => new Promise((r) => setTimeout(r, ms));
// 拍照用的兩個檔從這支腳本旁邊拿，其他都從草稿拿
const srv = http.createServer((q, r) => { const u = decodeURIComponent(q.url.split("?")[0]), f = u.startsWith("/tools/lots-shoot.") ? path.join(here, path.basename(u)) : path.join(root, u); fs.readFile(f, (e, b) => { r.writeHead(e ? 404 : 200, { "content-type": TYPE[path.extname(f)] || "application/octet-stream" }); r.end(e ? "" : b); }); }).listen(47304, "127.0.0.1");
await new Promise((ok, no) => { srv.once("listening", ok); srv.once("error", no); });
const prof = fs.mkdtempSync(path.join(os.tmpdir(), "lot-")), port = 9300 + Math.floor(Math.random() * 500);
const chrome = spawn(process.env.CHROME || "C:/Program Files/Google/Chrome/Application/chrome.exe", ["--headless=new", `--remote-debugging-port=${port}`, `--user-data-dir=${prof}`, "--no-first-run", "--use-angle=swiftshader", "--enable-unsafe-swiftshader", "http://127.0.0.1:47304/tools/lots-shoot.html"], { stdio: "ignore" });
let bad = 0;
try {
  let tab; for (let i = 0; i < 60 && !tab; i++) { try { tab = (await (await fetch(`http://127.0.0.1:${port}/json`)).json()).find((t) => t.type === "page" && t.url.includes("lots-shoot")); } catch {} if (!tab) await zz(300); }
  const ws = new WebSocket(tab.webSocketDebuggerUrl); await new Promise((r) => (ws.onopen = r)); let n = 0; const wait = {}; ws.onmessage = (m) => { const d = JSON.parse(m.data); wait[d.id]?.(d.result); };
  const ev = (expression) => new Promise((r) => { const id = ++n; wait[id] = r; ws.send(JSON.stringify({ id, method: "Runtime.evaluate", params: { expression, awaitPromise: true, returnByValue: true } })); }).then((r) => { if (r.exceptionDetails) throw new Error(r.exceptionDetails.exception?.description || "頁面出錯"); return r.result.value; });
  for (let i = 0; i < 100 && !(await ev("!!window.LotShots")); i++) await zz(200);
  const out = path.resolve(arg("--out") || "."); fs.mkdirSync(out, { recursive: true });
  const save = async (name, filter, lot, near, box = false) => { const b = Buffer.from((await ev(`LotShots.shot(${filter}, ${JSON.stringify(lot)}, ${near}, 0, ${box})`)).split(",")[1], "base64"), f = path.join(out, name + ".png"); fs.writeFileSync(f, b); console.log(f, Math.round(b.length / 1024) + " KB"); };
  const only = arg("--only");
  const list = [["過濾0級-還不能蓋", 0, null], ["過濾1級-空地", 1, {}], ["過濾2級-紀念品店1級", 2, { kind: "gift", level: 1 }], ["過濾3級-紀念品店3級", 3, { kind: "gift", level: 3 }], ["小吃部1級", 3, { kind: "snack", level: 1 }], ["小吃部3級", 3, { kind: "snack", level: 3 }], ["休息區1級", 3, { kind: "lounge", level: 1 }], ["休息區3級", 3, { kind: "lounge", level: 3 }], ["紀念品店2級", 3, { kind: "gift", level: 2 }], ["小吃部2級", 3, { kind: "snack", level: 2 }], ["休息區2級", 3, { kind: "lounge", level: 2 }]];
  for (const [name, filter, lot] of list) { if (only && !name.includes(only)) continue; await save("近看-" + name, filter, lot, true); }
  for (const [name, filter, lot] of [["還不能蓋", 0, null], ["空地", 0, {}], ["紀念品店3級", 3, { kind: "gift", level: 3 }], ["小吃部3級", 3, { kind: "snack", level: 3 }], ["休息區3級", 3, { kind: "lounge", level: 3 }]]) { if (only && !name.includes(only)) continue; await save("預設鏡頭-" + name, filter, lot, false); await save("保證看得到-" + name, filter, lot, false, true); }
  ws.close();
} catch (x) { console.error(x); bad = 1; }
chrome.kill(); srv.close(); await zz(500); try { fs.rmSync(prof, { recursive: true, force: true, maxRetries: 5 }); } catch {} process.exit(bad);
