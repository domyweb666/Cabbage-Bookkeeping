// 拍後場：一間開了的館、六個缸、一位館員，加上指定等級的過濾設備和空地。鏡頭、燈跟館裡一樣（world.js 的 home、place）。
(function () {
  const T = THREE, K = World.kit, V = (x, y, z) => new T.Vector3(x, y, z), DIR = V(1, 1.12, 1).normalize();
  const ren = new T.WebGLRenderer({ antialias: true, preserveDrawingBuffer: true }); ren.setPixelRatio(1); ren.toneMapping = T.NoToneMapping; ren.shadowMap.enabled = true; ren.shadowMap.type = T.PCFSoftShadowMap;
  function scene(filter, lot, hall) {
    const s = new T.Scene(), l = Style.hall; s.background = new T.Color(l.sea);
    const hemi = new T.HemisphereLight("#ffffff", "#a3c2c9", l.hemi), sun = new T.DirectionalLight("#fff7f0", l.sun), sky = new T.DirectionalLight("#ffffff", l.fill); sky.position.set(-6, 8, 9);
    sun.castShadow = true; sun.shadow.mapSize.set(2048, 2048); sun.shadow.bias = -0.0006; sun.shadow.normalBias = 0.03; Object.assign(sun.shadow.camera, { near: 1, far: 60, left: -15, right: 15, top: 13, bottom: -13 }); sun.position.set(-7, 19, 6); s.add(hemi, sun, sun.target, sky);
    s.add(K.makeHall(hall, true, false), HallLots.dress(filter, lot));
    for (let i = 0; i < 6; i++) { const p = World.slot(i), t = K.makeTank({ k: ["food", "ride", "fun", "shop"][i % 4], lv: i % 3, ship: false, fish: [] }, i, p.back); t.position.set(p.x, 0.02, p.z); s.add(t); }
    const staff = K.person("staff", 0); staff.position.set(9.7, 0.02, -2.6); s.add(staff);
    return s;
  }
  /** near：只看後場。不是的話照手機上館那一頁的預設鏡頭（390 寬，上下各被蓋掉一些） */
  function shot(filter, lot, near, hall = 0) {
    const [w, h] = near ? [900, 900] : [780, 1280], zoom = near ? w / 9.5 : w / 16.4, at = near ? V(9.6, 0.6, 0.4) : V(-0.65, 0.9, -0.1);
    ren.setSize(w, h); const cam = new T.OrthographicCamera(-w / 2 / zoom, w / 2 / zoom, h / 2 / zoom, -h / 2 / zoom, 0.1, 140); cam.position.copy(at).addScaledVector(DIR, 60); cam.lookAt(at); cam.updateProjectionMatrix();
    const s = scene(filter, lot, hall); ren.render(s, cam); return ren.domElement.toDataURL("image/png");
  }
  window.LotShots = { shot };
})();
