// 館外觀：用館裡同一盒零件搭一棟館。lit 是裝好幾樣（招牌、門口的燈、售票口、大廳的窗、外牆、屋頂）。
(function () {
  const T = THREE, V = (x, y, z) => new T.Vector3(x, y, z), K = World.kit, { at, merge } = K;
  let seed = 5; const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647, R = (a, b) => a + rnd() * (b - a);
  const P = StyleParts({ at, R }), raw = { raw: 1 };
  const box = (w, h, d, c, x, y, z, r) => P.box(w, h, d, c, { raw: 1, r }).translate(x, y, z), cyl = (a, b, h, c, x, y, z) => P.cyl(a, b, h, c, raw).translate(x, y, z), ball = (r, c, x, y, z) => P.ball(r, c, raw).translate(x, y, z);
  const C = { white: "#fbf9fa", trim: "#d5e6e8", teal: "#2b8391", deep: "#1d5663", gold: "#f7bd2f", coral: "#ec5a47", wood: "#d8b680", wood2: "#b98f5c", plaster: "#e6e9e4", pole: "#8dabb2", dark: "#25424a" };
  const PX = [1360, 736], HALF = 6.75, W = 9.4, D = 4.4, H = 3.1, F = D / 2; // F 是正面的 z

  const ren = new T.WebGLRenderer({ antialias: true, preserveDrawingBuffer: true }); ren.setPixelRatio(1); ren.setSize(...PX);
  ren.toneMapping = T.NoToneMapping; ren.shadowMap.enabled = true; ren.shadowMap.type = T.PCFSoftShadowMap;
  const mat = new T.MeshStandardMaterial({ vertexColors: true, roughness: .85, side: T.DoubleSide });
  const text = (s, w, h, ink) => { const c = document.createElement("canvas"); c.width = w; c.height = h; const g = c.getContext("2d"); g.fillStyle = ink; g.font = `900 ${h * .74}px "Noto Sans TC","Microsoft JhengHei"`; g.textAlign = "center"; g.textBaseline = "middle"; g.fillText(s, w / 2, h / 2 + h * .03); const t = new T.CanvasTexture(c); t.colorSpace = T.SRGBColorSpace; t.anisotropy = 8; return new T.MeshBasicMaterial({ map: t, transparent: true }); };

  function build(lit, night) {
    const g = new T.Group(), on = (i) => lit > i, st = [], glow = [];
    const mesh = (geo, m = mat, cast = true) => { const o = new T.Mesh(geo, m); o.castShadow = cast; o.receiveShadow = true; g.add(o); return o; };
    const lamp = (x, y, z, c, power, far) => { const l = new T.PointLight(c, power, far, 1.6); l.position.set(x, y, z); g.add(l); };
    // 廣場：靠海的平台、磚、走道
    st.push(box(16.4, .8, 9.6, "#9fbac0", 0, -.41, 1.5, .25), box(16.0, .06, 9.2, "#c4d5d8", 0, .0, 1.5, .02));
    for (let x = -7; x <= 7; x++) for (let z = -2; z <= 5; z++) st.push(box(.97, .03, .97, (x + z) % 2 ? "#cfdee0" : "#c2d3d6", x, .035, z + .3, .02));
    st.push(box(2.2, .05, 4.2, on(2) ? "#e8776a" : "#b3c6ca", 0, .06, F + 2, .02));

    // 外牆
    const wall = on(4) ? C.white : C.plaster;
    st.push(box(W, H, D, wall, 0, H / 2 + .05, 0, .1));
    if (on(4)) {
      st.push(box(W + .16, .55, D + .16, C.teal, 0, .3, 0, .08), box(W + .2, .2, D + .2, C.teal, 0, H - .05, 0, .06));
      for (const x of [-W / 2, -1.45, 1.45, W / 2]) st.push(box(.34, H, .34, C.trim, x, H / 2 + .05, F, .08));
    } else { // 還沒刷：鷹架
      for (const x of [-W / 2 + .1, W / 2 - .1]) for (const z of [F + .28, F + .85]) st.push(cyl(.045, .045, H + .5, C.pole, x, H / 2 + .25, z));
      for (const x of [-W / 2 + .1, W / 2 - .1]) st.push(box(.9, .07, .75, C.wood, x, 1.75, F + .57, .02), box(.05, .05, .75, C.pole, x, H, F + .57, .02));
    }
    // 大門
    st.push(box(2.3, 2.3, .34, on(4) ? C.teal : C.pole, 0, 1.2, F + .06, .1), box(1.8, 2.05, .4, C.dark, 0, 1.05, F + .08, .05));
    for (const x of [-.44, .44]) st.push(box(.82, 1.9, .08, lit ? "#8fdbe6" : "#6f969e", x, 1.02, F + .3, .03), box(.06, .5, .08, C.gold, x * .25, 1.0, F + .37, .02));

    // 屋頂
    if (on(5)) {
      // 一條一條的藍白遮陽棚頂，跟海的顏色分得開
      const half = W / 2 + .5, N = 11, top = (x) => 1.38 * (1 - (x / half) ** 2), step = half * 2 / N;
      for (let i = 0; i < N; i++) {
        const s = new T.Shape(), x0 = -half + i * step; s.moveTo(x0, 0); for (let k = 0; k <= 8; k++) s.lineTo(x0 + k * step / 8, .05 + top(x0 + k * step / 8)); s.lineTo(x0 + step, 0); s.closePath();
        const geo = new T.ExtrudeGeometry(s, { depth: D + .8, bevelEnabled: false }).translate(0, H + .12, -D / 2 - .35), n = geo.attributes.position.count, col = new Float32Array(n * 3), a = new T.Color(i % 2 ? "#fbf9fa" : "#4fb9c4");
        for (let q = 0; q < n; q++) a.toArray(col, q * 3); geo.setAttribute("color", new T.BufferAttribute(col, 3)); mesh(geo);
      }
      st.push(box(W + 1.2, .16, D + .95, C.trim, 0, H + .1, 0, .06), cyl(.05, .06, 1.3, C.trim, 2.6, H + 1.6, .4), at(P.box(.75, .42, .05, C.gold, raw), 3.0, H + 2.05, .4));
    } else { // 只有樑
      for (const z of [-F + .1, F - .1]) for (const s of [-1, 1]) st.push(at(P.box(W / 2 + .35, .15, .15, C.wood, raw), s * W / 4, H + .72, z, 0, 1, 0, -s * .27));
      for (const x of [-3.2, -1.6, 0, 1.6, 3.2]) st.push(box(.12, .12, D, C.wood2, x, H + 1.3 - Math.abs(x) * .275, 0, .03));
      for (const x of [-2.3, 0, 2.3]) for (const z of [-F + .1, F - .1]) st.push(box(.12, 1.25 - Math.abs(x) * .27, .12, C.wood2, x, H + (1.3 - Math.abs(x) * .27) / 2, z, .03));
    }

    // 大廳的窗：兩座真的缸
    for (const [i, x] of [[0, -3.05], [1, 3.05]]) {
      if (on(3)) {
        const t = K.makeTank({ k: i ? "fun" : "food", lv: 0 }, i + 1, true); t.position.set(x, .32, F + .62); t.scale.set(.86, 1.12, .62); g.add(t);
        st.push(box(3.3, .34, 1.9, C.trim, x, .2, F + .6, .08));
        const ids = i ? [["D01", -.7, 1.0, .5], ["D02", .6, 1.35, .3], ["D03", .25, .75, .7]] : [["D09", -.5, 1.25, .5], ["D08", .75, .85, .5], ["D02", .1, .6, .8]];
        for (const [id, fx, fy, fz] of ids) { const f = Creatures.fish(id), b = new T.Box3().setFromObject(f).getSize(V(0, 0, 0)), s = .85 / Math.max(b.x, b.y); f.scale.multiplyScalar(s); f.position.set(x + fx, fy + .35, F + .62 + fz * .7); if (fx > 0) f.rotation.y = Math.PI; g.add(f); }
        lamp(x, 1.7, F + 1.5, i ? "#8fe3ff" : "#9dffe9", night ? 9 : 1.2, 4.5);
      } else {
        // 還沒放缸：乾淨的新窗框，玻璃上貼著膠帶
        st.push(box(3.0, 1.85, .16, C.white, x, 1.35, F + .04, .05), box(2.7, 1.55, .12, "#a9ccd3", x, 1.35, F + .1, .03), box(.1, 1.6, .16, C.white, x, 1.35, F + .1, .03));
        for (const q of [-.7, .7]) for (const k of [-1, 1]) st.push(at(P.box(1.25, .09, .02, "#f3dc9a", raw), x + q, 1.35, F + .175 + k * .004, 0, 1, 0, k * .85));
      }
    }
    // 門口的燈
    for (const x of [-1.75, 1.75]) {
      if (on(1)) { st.push(cyl(.17, .22, .14, C.deep, x, .1, F + 2.5), cyl(.06, .07, 1.75, C.deep, x, .95, F + 2.5), cyl(.15, .1, .1, C.gold, x, 1.82, F + 2.5)); glow.push(ball(.25, "#fff0b8", x, 2.05, F + 2.5)); lamp(x, 2.05, F + 2.75, "#ffd27a", night ? 9 : 1.5, 5); }
      else st.push(cyl(.17, .22, .14, C.pole, x, .1, F + 2.5), cyl(.05, .05, .4, C.pole, x, .35, F + 2.5));
    }
    // 售票口
    const bx = -5.9, bz = F + 1.7;
    if (on(2)) {
      st.push(box(1.7, .95, 1.3, C.teal, bx, .52, bz, .09), box(1.85, .1, 1.45, C.white, bx, 1.03, bz, .04), box(1.7, 1.2, .1, C.white, bx, 1.6, bz - .6, .04));
      for (const s of [-1, 1]) st.push(box(.1, 1.25, .1, C.white, bx + s * .8, 1.6, bz + .6, .03));
      for (let i = 0; i < 6; i++) st.push(at(P.box(.34, .12, 1.75, i % 2 ? C.white : C.coral, { raw: 1, r: .05 }), bx - .85 + i * .34, 2.3, bz + .08, 0, 1, .2));
      const s = K.person("staff", 0); s.position.set(bx, .25, bz - .05); s.rotation.y = -Math.PI / 2; s.scale.multiplyScalar(1.35); g.add(s);
      const t = new T.Mesh(new T.PlaneGeometry(1.25, .55), text("售票", 320, 140, "#ffffff")); t.position.set(bx, .53, bz + .665); g.add(t); lamp(bx, 1.95, bz + .5, "#ffd9a0", night ? 3 : .5, 3);
    } else for (const [x, y, z, s, r] of [[-.45, .4, 0, .75, .2], [.42, .36, .15, .66, -.25], [-.1, 1.02, .05, .56, .5]]) st.push(...[P.box(s, s, s, C.wood, raw), P.box(s + .04, .09, s + .04, C.wood2, raw), P.box(.1, s + .03, s + .03, C.wood2, raw)].map((q) => at(q, bx + x, y + .03, bz + z, r)));
    // 招牌
    const sy = on(5) ? H + .72 : H + .62, sz = F + .62;
    for (const x of [-1.25, 1.25]) st.push(box(.14, .5, .4, C.pole, x, H + .15, F + .36, .03));
    if (on(0)) {
      st.push(box(4.5, 1.3, .26, C.white, 0, sy, sz - .06, .2), box(4.24, 1.06, .3, C.gold, 0, sy, sz, .16));
      const t = new T.Mesh(new T.PlaneGeometry(3.7, .95), text("水族館", 1110, 285, "#3a2a00")); t.position.set(0, sy, sz + .16); g.add(t);
      if (night) lamp(0, sy + .5, sz + 1.3, "#ffdf90", 5, 3.4);
      for (let i = 0; i < 9; i++) for (const s of [-1, 1]) glow.push(ball(.055, "#fff0b8", -2.0 + i * .5, sy + s * .59, sz + .1));
    } else st.push(box(4.4, 1.2, .16, "#e2c593", 0, sy, sz, .06), ...[-.3, .1, .45].map((y) => box(4.3, .02, .02, C.wood2, 0, sy + y - .08, sz + .085, .005)));
    // 花盆、長椅、客人：裝越多越熱鬧
    const leaves = [], put = (l, x, z, s = 1, r = 0) => l.map((q) => at(q, x, .04, z, r, s));
    for (const [x, z] of on(4) ? [[-1.75, F + .7], [1.75, F + .7], [6.6, F + .4], [-7, F - .3]] : on(2) ? [[6.6, F + .4]] : []) { st.push(...put(P.planter(), x, z, 1.15)); leaves.push(...put(P.palm(), x, z, 1.35)); }
    const who = [["class", 1, .7, 4.4, 2.2], ["date", 0, 4.6, 4.2, 2.5], ["date", 1, 5.25, 4.3, 1.0], ["photo", 0, -3.2, 4.9, 1.2], ["class", 4, -4.55, 4.7, 2.6], ["class", 6, 2.9, 5.1, .9]].slice(0, lit);
    for (const [k, i, x, z, r] of who) { const p = K.person(k, i); p.position.set(x, .06, z); p.rotation.y = r; p.scale.multiplyScalar(1.35); g.add(p); }
    mesh(merge(st)); if (leaves.length) mesh(merge(leaves));
    if (glow.length) mesh(merge(glow), new T.MeshBasicMaterial({ vertexColors: true }), false);
    return g;
  }

  window.Building = { shot(lit, night) {
    Style.dark(night); seed = 5; const scene = new T.Scene(), sea = new T.Color(night ? "#0a2630" : "#1c7583"); scene.background = sea;
    const hemi = new T.HemisphereLight(night ? "#8fb6d8" : "#ffffff", night ? "#1b3844" : "#a3c2c9", night ? .62 + (6 - lit) * .06 : 1.75), sun = new T.DirectionalLight(night ? "#9cc4ec" : "#fff3e2", night ? .55 + (6 - lit) * .07 : 1.75), sky = new T.DirectionalLight("#ffffff", night ? .08 : .3);
    sun.position.set(-7, 12, 9); sky.position.set(6, 5, 9); sun.castShadow = true; sun.shadow.mapSize.set(4096, 4096); sun.shadow.bias = -.0005; sun.shadow.normalBias = .03; sun.shadow.radius = 5; Object.assign(sun.shadow.camera, { near: 1, far: 45, left: -12, right: 12, top: 12, bottom: -12 });
    scene.add(hemi, sun, sky, build(lit, night));
    // 海面的橫紋，跟館裡一樣
    const foam = new T.MeshBasicMaterial({ color: night ? "#143b48" : "#2f8a96" }); seed = 11;
    for (let i = 0; i < 90; i++) { const m = new T.Mesh(new T.CapsuleGeometry(.05, R(.5, 1.7), 3, 8).rotateZ(Math.PI / 2), foam); m.position.set(R(-14, 14), -.9, R(-26, 12)); scene.add(m); }
    const cam = new T.OrthographicCamera(-HALF * 1.32, HALF * 1.32, HALF * 1.32 * PX[1] / PX[0], -HALF * 1.32 * PX[1] / PX[0], .1, 100), c = V(-.1, 1.75, 1.0);
    cam.position.copy(c).addScaledVector(V(.3, .42, 1).normalize(), 40); cam.lookAt(c); ren.render(scene, cam); return ren.domElement.toDataURL("image/png");
  } };
})();
