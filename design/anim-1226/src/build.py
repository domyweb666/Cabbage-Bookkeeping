"""把草稿的立體館（唯讀）加上 anim.js 包成單一 index.html。用法：python build.py <three.min.js>"""
import base64, pathlib, re, sys
here = pathlib.Path(__file__).parent
app = pathlib.Path("E:/白菜記帳/design/aquarium/museum-app")
art = here.parents[2] / "ios/AIFinance/Resources/Assets.xcassets/Museum"
read = lambda p: pathlib.Path(p).read_text(encoding="utf-8")
w = read(app / "world.js")
def sub(a, b):
    global w
    assert w.count(a) == 1, (w.count(a), a)
    w = w.replace(a, b)
sub("look = LookScene({ ren, time, RIPPLE, box, merge, canvasTex, still }); controls(); requestAnimationFrame(loop);", "look = { on: false };")
sub("const ceil = (u, f) => u.size.h - 0.16", "const ceil = (u, f) => Math.min(u.size.h, u.lid ?? 99) - 0.16")
sub("g.userData = { size: s,", "g.userData = { body, top, size: s,")
sub("window.World = {", """window.World = { X: { T, V, swim, stock, walk, person, makeTank, makePlot, slot, path, under, ceil, time, sites, people, rockMat, leafy, glare, SIZE,
    get ren() { return ren; }, get scene() { return scene; }, get sun() { return sun; }, get boat() { return boat; }, get cam() { return cam; },
    frame(w, h, v) { W = w; H = h; view.side = 0; Object.assign(view, v); place(); }, project }, """)
three = re.sub(r"^console\.warn\(.*?\);\s*", "", read(sys.argv[1]), count=1)
uri = lambda p: "data:image/svg+xml;base64," + base64.b64encode(p.read_bytes()).decode()
pics = {k: uri(art / f"Museum-{k}.imageset" / ("ticket.svg" if k == "ticket" else "light.svg")) for k in ["ticket", "food", "ride", "fun", "shop", "any"]}
js = [three, *(read(app / f) for f in ["rules.js", "style.js", "parts.js", "creatures.js"]), w,
      "const PIC=" + repr(pics) + ";", read(here / "anim.js")]
assert not any("</script" in j.lower() for j in js)
html = read(here / "page.html").replace("/*CSS*/", read(here / "page.css")).replace("<!--JS-->", "\n".join(f"<script>\n{j}\n</script>" for j in js))
(here.parent / "index.html").write_text(html, encoding="utf-8", newline="\n")
print(len(html) // 1024, "KB")
