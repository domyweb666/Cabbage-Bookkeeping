// 拍後場：一間開了的館、六個缸、一位館員，加上指定等級的過濾設備和空地。鏡頭、燈跟館裡一樣（world.js 的 home、place）。
(function () {
  const T = THREE, K = World.kit, V = (x, y, z) => new T.Vector3(x, y, z), DIR = V(1, 1.12, 1).normalize();
  const ren = new T.WebGLRenderer({ antialias: true, preserveDrawingBuffer: true }); ren.setPixelRatio(1); ren.toneMapping = T.NoToneMapping; ren.shadowMap.enabled = true; ren.shadowMap.type = T.PCFSoftShadowMap;
  /** fac：全館各一座的設施各幾級（看 lots.js 的 facilities）。people 是 true 就在走道上站幾個客人，看有沒有擋到路 */
  function scene(filter, lot, hall, fac, people) {
    const s = new T.Scene(), l = Style.hall; s.background = new T.Color(l.sea);
    const hemi = new T.HemisphereLight("#ffffff", "#a3c2c9", l.hemi), sun = new T.DirectionalLight("#fff7f0", l.sun), sky = new T.DirectionalLight("#ffffff", l.fill); sky.position.set(-6, 8, 9);
    sun.castShadow = true; sun.shadow.mapSize.set(2048, 2048); sun.shadow.bias = -0.0006; sun.shadow.normalBias = 0.03; Object.assign(sun.shadow.camera, { near: 1, far: 60, left: -15, right: 15, top: 13, bottom: -13 }); sun.position.set(-7, 19, 6); s.add(hemi, sun, sun.target, sky);
    const room = K.makeHall(hall, true, hall === 4); room.position.z = 0; s.add(room, HallLots.dress(filter, lot, hall, fac));
    for (let i = 0; i < 6; i++) { const p = World.slot(i), t = K.makeTank({ k: ["food", "ride", "fun", "shop"][i % 4], lv: fac ? 2 : i % 3, ship: false, fish: [] }, i, p.back); t.position.set(p.x, 0.02, p.z); s.add(t); }
    const staff = K.person("staff", 0); staff.position.set(9.7, 0.02, -3.3); s.add(staff);
    // 客人走的ㄈ字：z ±1.45、x -8.6 到 6.0（world.js 的 path）
    if (people) for (const [i, [x, z, a]] of [[-8.6, -1.45, 0], [-7.2, -1.2, 0], [-3, -1.71, 0], [6, 0, -1.57], [4.6, 1.19, 3.14], [-7, 1.45, 3.14], [-8.6, 0.6, 1.57], [-6, 1.71, 3.14]].entries()) { const p = K.person("class", i); p.position.set(x, 0.02, z); p.rotation.y = a; s.add(p); }
    return s;
  }
  /** near：只看空地和後場。不是的話照手機上館那一頁的預設鏡頭，只拍上面三排和「今天」卡中間露出來的那一塊：
   *  寬 420 點、露出來 250 點高的手機（兩倍大）。box 是 true 就拍鏡頭保證看得到的那一塊（寬 16.4、高 12.5），空地和標籤要整個在裡面 */
  function shot(filter, lot, near, hall = 0, box = false) {
    const [w, h] = near ? [900, 900] : box ? [820, 625] : [840, 500], zoom = near ? w / 8.5 : box ? 50 : 40, at = near ? V(8.6, 0.5, -0.3) : V(-0.65, 0.9, -0.1);
    ren.setSize(w, h); const cam = new T.OrthographicCamera(-w / 2 / zoom, w / 2 / zoom, h / 2 / zoom, -h / 2 / zoom, 0.1, 140); cam.position.copy(at).addScaledVector(DIR, 60); cam.lookAt(at); cam.updateProjectionMatrix();
    const s = scene(filter, lot, hall); ren.render(s, cam); return ren.domElement.toDataURL("image/png");
  }
  /** 任意一塊：at 是看哪裡（館的座標），wide、tall 是畫面裝得下幾單位，px 是一單位幾個點 */
  function look(o) {
    const { filter = 3, lot = {}, hall = 0, fac = {}, people = false, at = [0, 0.5, 0], wide = 6, tall = 6, px = 110 } = o, w = Math.round(wide * px), h = Math.round(tall * px);
    ren.setSize(w, h); const cam = new T.OrthographicCamera(-wide / 2, wide / 2, tall / 2, -tall / 2, 0.1, 140), c = V(...at); cam.position.copy(c).addScaledVector(DIR, 60); cam.lookAt(c); cam.updateProjectionMatrix();
    ren.render(scene(filter, lot, hall, fac, people), cam); return ren.domElement.toDataURL("image/png");
  }
  window.LotShots = { shot, look };
})();
