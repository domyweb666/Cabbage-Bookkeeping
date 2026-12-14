import json, sys, io
# 用法：python addboard.py 檔名 x y 標題 [note_id note_x note_y fill 文字]
p = 'canvas.json'
c = json.load(io.open(p, encoding='utf-8'))
name, x, y, title = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), sys.argv[4]
entry = {"x": x, "y": y, "w": 390, "h": 844, "title": title}
if name in ('Main.dc.html', 'NavB-Menu.dc.html'):
    entry["is_interactive"] = True
c["boards"][name] = entry
if name not in c["order"]:
    c["order"].append(name)
if len(sys.argv) > 5:
    nid, nx, ny, fill, text = sys.argv[5], int(sys.argv[6]), int(sys.argv[7]), sys.argv[8], sys.argv[9]
    note = {"x": nx, "y": ny, "w": 390, "text": text.replace('\\n', '\n')}
    if fill != '-':
        note["fill"] = fill
    c["notes"][nid] = note
io.open(p, 'w', encoding='utf-8', newline='\n').write(json.dumps(c, ensure_ascii=False, indent=2) + '\n')
print(list(c["boards"].keys()))
