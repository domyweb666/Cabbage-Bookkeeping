{
// 主畫面 3D 魚缸樣品。魚的方塊資料在 voxels.js（export_voxels.py 算的），缸、水、佈景在這裡。
const $ = i => document.getElementById(i);
const still = matchMedia('(prefers-reduced-motion:reduce)').matches;
const fmt = n => n.toLocaleString('en-US');

// ---------------------------------------------------------------- 資料
const cats = [
  { key: 'food', name: '飲食', mark: '食', tint: '#a65f45', budget: 8000, spent: 5280, fish: 6, adds: [['晚餐', 180], ['咖啡', 95], ['宵夜', 160]] },
  { key: 'move', name: '交通', mark: '行', tint: '#4b6d91', budget: 2000, spent: 860, fish: 6, adds: [['加油', 300], ['計程車', 240]] },
  { key: 'shop', name: '購物', mark: '買', tint: '#8a6a2f', budget: 3000, spent: 600, fish: 3, adds: [['耳機', 690], ['衣服', 480]] },
  { key: 'home', name: '居住', mark: '住', tint: '#5d7a5f', budget: 12000, spent: 11500, fish: 2, adds: [['水費', 420], ['燈泡', 90]] },
];
const modes = [
  ['ring', '轉盤', '一次看一缸，左右拖就換下一缸。最立體，佔掉大約三分之一個畫面。', '我推這個'],
  ['row', '一排四缸', '跟現在一樣高，四類一眼看完。魚比較小，立體感也比較弱。'],
  ['sea', '一片大海', '全部的魚住同一缸，海龜和鯨鯊也放得下。看不出哪一類快花完。'],
];
let mode = 'ring', front = 0, addNo = 0;
const list = [['午餐', 0, 190], ['捷運', 1, 40]];
const share = c => Math.max(0, Math.min(1, (c.budget - c.spent) / c.budget));
const total = () => cats.reduce((a, c) => ({ budget: a.budget + c.budget, spent: a.spent + c.spent }), { budget: 0, spent: 0 });

// ---------------------------------------------------------------- 字
$('pick').innerHTML = modes.map(m => `<button data-m="${m[0]}"><b>${m[1]}${m[3] ? `<em>${m[3]}</em>` : ''}</b><span>${m[2]}</span></button>`).join('');
$('tabs').innerHTML = cats.map((c, i) => `<button data-i="${i}"><span>${c.name}</span></button>`).join('');
const money = c => { const l = c.budget - c.spent; return l < 0 ? '超出 ' + fmt(-l) : fmt(l); };
function paint(isNew) {
  const t = total(), c = cats[front];
  $('spent').textContent = 'NT$' + fmt(t.spent);
  $('left').textContent = money(t);
  $('now').className = share(c) < 0.1 ? 'low' : '';
  $('now').innerHTML = c.budget < c.spent ? `${c.name}<b>${money(c)}</b>` : `${c.name}還能花<b>${money(c)}</b>`;
  $('names').innerHTML = cats.map(c => `<span>${c.name}<b>${money(c)}</b></span>`).join('');
  $('list').innerHTML = list.map(([n, i, v], k) => `<div class="row${isNew && !k ? ' new' : ''}"><i style="background:${cats[i].tint}">${cats[i].mark}</i><div>${n}<small>${cats[i].name}</small></div><strong>${fmt(v)}</strong></div>`).join('');
  document.querySelectorAll('[data-m]').forEach(b => b.setAttribute('aria-pressed', b.dataset.m === mode));
  document.querySelectorAll('[data-i]').forEach(b => b.setAttribute('aria-pressed', +b.dataset.i === front));
}
paint();

// ---------------------------------------------------------------- 3D 開場
let gl;
try { gl = new THREE.WebGLRenderer({ canvas: $('gl'), alpha: true, antialias: true }); }
catch (e) { $('gl').outerHTML = '<p class="fail">這個瀏覽器開不了 3D，換 Safari 或 Chrome 試試。</p>'; }
if (gl) start();

function start() {
const V3 = THREE.Vector3;
gl.setPixelRatio(Math.min(2, devicePixelRatio || 1));
const scene = new THREE.Scene(), cam = new THREE.PerspectiveCamera(26, 1, 1, 200);
let seed = 7;
const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
const uTime = { value: 0 }, uBg = { value: new THREE.Color() }, uNight = { value: 0 };

function theme() {
  const c = getComputedStyle(mode === 'ring' ? $('phone') : document.querySelector('.stage')).backgroundColor.match(/[\d.]+/g).map(Number);
  uBg.value.setRGB(c[0] / 255, c[1] / 255, c[2] / 255);
  uNight.value = c[0] + c[1] + c[2] < 380 ? 1 : 0;
}

// ---------------------------------------------------------------- 方塊 → 網格（看不到的面不畫，角落壓暗）
const FACES = [[1, 0, 0], [-1, 0, 0], [0, 1, 0], [0, -1, 0], [0, 0, 1], [0, 0, -1]];
function mesh(vox, size, mid, jitter = 0.05) {
  const K = (x, y, z) => (x + 512) * 1048576 + (y + 512) * 1024 + z + 512;
  const has = new Set(vox.map(v => K(v[0], v[1], v[2])));
  const pos = [], nor = [], col = [], idx = [], c = new THREE.Color();
  for (const [x, y, z, hex] of vox) {
    c.set(hex);
    const j = 1 + (rnd() - 0.5) * 2 * jitter;
    for (const n of FACES) {
      if (has.has(K(x + n[0], y + n[1], z + n[2]))) continue;
      const a = n[0] ? 0 : n[1] ? 1 : 2, u = (a + 1) % 3, w = (a + 2) % 3, ao = [], base = pos.length / 3;
      for (const [su, sw] of [[-1, -1], [1, -1], [1, 1], [-1, 1]]) {
        const p = [x, y, z], q = [x + n[0], y + n[1], z + n[2]];
        p[a] += n[a] / 2; p[u] += su / 2; p[w] += sw / 2;
        const s1 = [...q], s2 = [...q], s3 = [...q];
        s1[u] += su; s2[w] += sw; s3[u] += su; s3[w] += sw;
        const h1 = has.has(K(...s1)), h2 = has.has(K(...s2)), h3 = has.has(K(...s3));
        const o = h1 && h2 ? 3 : h1 + h2 + h3, k = (1 - o * 0.13) * j;
        ao.push(o);
        pos.push((p[0] - mid[0]) * size, (p[1] - mid[1]) * size, (p[2] - mid[2]) * size);
        nor.push(...n); col.push(c.r * k, c.g * k, c.b * k);
      }
      const t = ao[0] + ao[2] > ao[1] + ao[3] ? [1, 2, 3, 1, 3, 0] : [0, 1, 2, 0, 2, 3];
      if (n[a] < 0) t.reverse();
      idx.push(...t.map(i => i + base));
    }
  }
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
  g.setAttribute('normal', new THREE.Float32BufferAttribute(nor, 3));
  g.setAttribute('color', new THREE.Float32BufferAttribute(col, 3));
  g.setIndex(idx);
  return g;
}

const WAVE = `uniform float uT,uSlosh,uHit;uniform vec2 uAt;
float wave(vec2 p){float d=distance(p,uAt);
return sin(p.x*.9+uT*1.7)*.07+sin(p.y*1.3-uT*1.3+p.x*.4)*.05+uSlosh*p.x*.16+uHit*sin(d*2.6-uT*11.)*exp(-d*.45);}`;
const LIT = `uniform vec3 uBg;uniform float uT,uNight,uDim,uLevel;varying vec3 vC,vN,vL;varying float vCaus;
float caus(vec2 p){vec2 i=p;float c=0.;for(int n=0;n<3;n++){float t=uT*.7*(1.-.3*float(n));i=p+vec2(cos(t-i.x)+sin(t+i.y),sin(t-i.y)+cos(t+i.x));c+=1./length(vec2(p.x/(sin(i.x+t)/.05),p.y/(cos(i.y+t)/.05)));}
c/=3.;c=1.17-pow(c,1.4);return clamp(pow(abs(c),8.),0.,1.);}`;
function matVox(o) {
  return new THREE.ShaderMaterial({
    vertexColors: true,
    uniforms: Object.assign({ uT: uTime, uBg, uNight, uDim: { value: 0 }, uLevel: { value: 5 }, uWag: { value: 0 }, uPh: { value: 0 }, uSway: { value: 0 }, uAtp: { value: new V3() }, uHot: { value: 1 } }, o),
    vertexShader: `uniform float uWag,uPh,uSway;uniform vec3 uAtp;varying vec3 vC,vN,vL;varying float vCaus;
void main(){vec3 p=position;float k=clamp(.35-p.x,0.,3.);p.z+=sin(uPh+p.x*1.6)*k*k*uWag;
float s=max(0.,p.y);p.x+=sin(uPh+p.y*.8+p.z)*s*s*uSway;p.z+=cos(uPh*.8+p.y*.7)*s*s*uSway*.6;
vC=color;vN=normalize(mat3(modelMatrix)*normal);vL=p+uAtp;vCaus=normal.y;
gl_Position=projectionMatrix*modelViewMatrix*vec4(p,1.);}`,
    fragmentShader: LIT + `void main(){float d=max(dot(vN,normalize(vec3(-.42,.8,.55))),0.);
vec3 c=vC*(.70+.46*d+.10*vN.y);c=mix(vec3(dot(c,vec3(.3,.59,.11))),c,1.16);
if(vL.y<uLevel){float q=caus(vL.xz*.55+20.);c*=mix(vec3(1.),vec3(.80,.97,1.03),clamp((uLevel-vL.y)/9.,0.,1.));c+=vC*q*max(vCaus,.0)*.55;}
c*=mix(1.,.80,uNight);
gl_FragColor=vec4(mix(c,uBg,uDim),1.);}`,
  });
}

// ---------------------------------------------------------------- 魚
const fishGeo = {};
for (const k in VOX) {
  const v = VOX[k], raw = atob(v.data), vox = [];
  for (let i = 0; i < raw.length; i += 4) vox.push([raw.charCodeAt(i), raw.charCodeAt(i + 1), raw.charCodeAt(i + 2), '#' + v.pal[raw.charCodeAt(i + 3)]]);
  const long = { food: 2.9, move: 3.0, shop: 2.7, home: 3.0, turtle: 5.2, whale: 11 }[k];
  fishGeo[k] = mesh(vox, long / v.n[0], [v.mid[0] - 0.5, v.mid[1] - 0.5, v.mid[2] - 0.5], 0.03);
}

// ---------------------------------------------------------------- 佈景（格子座標，一格 U）
const U = 0.3;
const box = (o, x0, y0, z0, x1, y1, z1, c) => { for (let x = x0; x <= x1; x++) for (let y = y0; y <= y1; y++) for (let z = z0; z <= z1; z++) o.push([x, y, z, typeof c === 'function' ? c(x, y, z) : c]); };
const props = {
  food(o, X, Z) { // 一碗飯加筷子
    for (let y = 0; y < 6; y++) { const r = [2.2, 3.6, 4.6, 5.2, 5.6, 5.8][y]; for (let x = -6; x <= 6; x++) for (let z = -6; z <= 6; z++) { const d = Math.hypot(x, z); if (d <= r && (d > r - 1.5 || y < 2)) o.push([X + x, 3 + y, Z + z, y === 4 ? '#3f6fb5' : y === 2 && (x + z) % 3 === 0 ? '#3f6fb5' : '#f7f4ec']); } }
    for (let y = 4; y < 10; y++) for (let x = -4; x <= 4; x++) for (let z = -4; z <= 4; z++) if (Math.hypot(x, z, (y - 5) * 0.95) <= 4.4) o.push([X + x, 3 + y, Z + z, '#fffaf0']);
    for (let i = 0; i < 9; i++) { o.push([X + 1 + Math.round(i * 0.55), 10 + i, Z - 1, '#a3472f']); o.push([X + 1 + Math.round(i * 0.55), 10 + i, Z + 1, '#a3472f']); }
  },
  move(o, X, Z) { // 沉船
    for (let x = -9; x <= 9; x++) { const w = Math.round(3.6 * Math.sqrt(1 - Math.pow(Math.abs(x) / 10, 2.4))), up = x > 6 ? 2 : x < -6 ? 1 : 0;
      for (let y = 0; y < 5 + up; y++) for (let z = -w; z <= w; z++) { const ww = Math.max(0, w - (y < 2 ? 2 - y : 0)); if (Math.abs(z) <= ww && (Math.abs(z) === ww || y < 1 || y === 3)) o.push([X + x, 2 + y + Math.round(x * 0.18) + 1, Z + z, y === 4 + up ? '#d9b27a' : y === 3 && Math.abs(z) < ww ? '#b98a56' : y % 2 ? '#8a5a3a' : '#7a4d31']); } }
    box(o, X - 1, 6, Z, X - 1, 19, Z, '#6b442c'); box(o, X, 11, Z, X + 5, 17, Z, (x, y) => (y % 3 ? '#e9dfca' : '#d8566a'));
  },
  shop(o, X, Z) { // 寶箱
    box(o, X - 5, 3, Z - 3, X + 5, 7, Z + 3, (x, y, z) => Math.abs(x - X) === 5 && Math.abs(z - Z) === 3 || Math.abs(x - X) === 2 && Math.abs(z - Z) === 3 ? '#e8b93a' : y % 2 ? '#8c5230' : '#7a4528');
    box(o, X - 5, 8, Z - 4, X + 5, 13, Z - 3, (x, y) => Math.abs(x - X) === 5 || y === 13 || Math.abs(x - X) === 2 ? '#e8b93a' : '#8c5230');
    for (let x = -4; x <= 4; x++) for (let z = -2; z <= 2; z++) { const h = Math.round(2.4 - Math.hypot(x * 0.5, z * 0.8) + rnd()); for (let y = 0; y < h; y++) o.push([X + x, 8 + y, Z + z, ['#ffd84a', '#ffc21e', '#ffe98a', '#ff6f91', '#5ad1e6'][rnd() < 0.8 ? (rnd() * 3 | 0) : 3 + (rnd() * 2 | 0)]]); }
    box(o, X - 1, 5, Z + 4, X + 1, 7, Z + 4, '#ffd84a');
  },
  home(o, X, Z) { // 小房子
    box(o, X - 5, 3, Z - 4, X + 5, 10, Z + 4, (x, y, z) => { const f = z === Z + 4, s = Math.abs(x - X) === 5; if (f && Math.abs(x - X) <= 1 && y < 8) return '#6a4234'; if (f && Math.abs(Math.abs(x - X) - 3.5) < 1 && y > 5 && y < 9) return '#ffe07a'; if (s && Math.abs(z - Z) < 2 && y > 5 && y < 9) return '#ffe07a'; return y === 3 ? '#b9a48c' : '#fff1da'; });
    for (let i = 0; i < 6; i++) box(o, X - 6, 11 + i, Z - 5 + i, X + 6, 11 + i, Z + 5 - i, i % 2 ? '#d9604c' : '#c44f3f');
    box(o, X + 3, 13, Z - 2, X + 4, 19, Z - 1, '#a7665a');
  },
};
function coral(o, x, z, h, c) { // 一根主幹往外分岔，越上面越淺
  const go = (x, y, z, n, dx, dz, k) => {
    for (let i = 0; i < n; i++) {
      o.push([x, y, z, i > n - 3 ? c[1] : c[0]]);
      if (k === 0 && i < n * 0.5) o.push([x + 1, y, z, c[0]], [x, y, z + 1, c[0]], [x + 1, y, z + 1, c[0]]);
      if (k < 2 && i > 1 && i % 3 === 2) { const s = (i % 2 ? 1 : -1); go(x + s, y, z, n - i, s, 0, k + 1); if (k === 0) go(x, y, z - s, n - i, 0, -s, k + 1); }
      if (i < 3 && k) { x += dx; z += dz; o.push([x, y, z, c[0]]); }
      y++;
    }
  };
  go(x, 3, z, h, 0, 0, 0);
}
function rock(o, X, Z, r, c) { for (let x = -r; x <= r; x++) for (let y = -2; y <= r; y++) for (let z = -r; z <= r; z++) if (Math.hypot(x * 0.8, y * 1.25, z) < r - 0.3 + Math.sin(x * 2 + z * 3 + y) * 0.4) o.push([X + x, 3 + y, Z + z, y >= r * 0.45 ? '#7fae7a' : c]); }
function clean(o) { const m = new Map(); for (const v of o) m.set(v[0] * 1e6 + v[1] * 1e3 + v[2], v); return [...m.values()]; }

// ---------------------------------------------------------------- 一個缸
const glass = new THREE.ShaderMaterial({
  transparent: true, depthWrite: false, uniforms: { uNight },
  vertexShader: `varying vec3 vN,vV;varying vec2 vU;void main(){vec4 w=modelMatrix*vec4(position,1.);vN=normalize(mat3(modelMatrix)*normal);vV=normalize(cameraPosition-w.xyz);vU=uv;gl_Position=projectionMatrix*viewMatrix*w;}`,
  fragmentShader: `uniform float uNight;varying vec3 vN,vV;varying vec2 vU;void main(){float f=pow(1.-abs(dot(vN,vV)),2.5);
float s=vU.x*.8+vU.y*.55;float k=smoothstep(.30,.31,s)*smoothstep(.42,.41,s)+.6*smoothstep(.45,.46,s)*smoothstep(.49,.48,s);
vec2 e=min(vU,1.-vU);float r=smoothstep(.022,.0,min(e.x,e.y));
float a=.015+f*.26+k*.10*smoothstep(.0,.5,vU.y)+r*.55;a*=mix(1.,.6,uNight);gl_FragColor=vec4(mix(vec3(1.),vec3(.75,.93,1.),r*.5),a);}`,
});
const tanks = [];
class Tank {
  constructor(W, H, D, build) {
    Object.assign(this, { W, H, D, fish: [], dim: { value: 0 }, level: { value: H * 0.5 }, goal: H * 0.5, vel: 0, slosh: 0, sv: 0, scare: 0 });
    this.g = new THREE.Group(); scene.add(this.g); tanks.push(this);
    const shared = { uDim: this.dim, uLevel: this.level };
    this.shared = shared;
    const o = [], nx = Math.floor(W / U / 2), nz = Math.floor(D / U / 2), weeds = [];
    for (let x = -nx; x <= nx; x++) for (let z = -nz; z <= nz; z++) {
      const h = Math.round(1.6 + Math.sin(x * 0.33 + W) * 0.9 + Math.cos(z * 0.45 + x * 0.12) * 0.9);
      for (let y = 0; y <= Math.max(1, h); y++) o.push([x, y, z, rnd() < 0.05 ? '#d9b877' : y >= h ? '#f7e3b0' : '#ecd196']);
    }
    build(o, weeds, nx, nz);
    this.solid = new THREE.Mesh(mesh(clean(o).filter(v => Math.abs(v[0]) <= nx && Math.abs(v[2]) <= nz), U, [0, -0.5, 0]), matVox(shared));
    this.g.add(this.solid);
    this.weeds = weeds.map(([x, z, h, c]) => {
      const v = []; let a = 0, b = 0;
      for (let y = 0; y < h; y++) { if (rnd() < 0.3) a += rnd() < 0.5 ? 1 : -1; a = Math.max(-1, Math.min(1, a)); v.push([a, y, b, y % 3 ? c : '#8fdc7c']); if (y < h - 2) v.push([a, y, b + 1, c]); if (y % 4 === 2) v.push([a + (y % 8 === 2 ? 1 : -1), y, b, '#8fdc7c']); }
      const m = new THREE.Mesh(mesh(clean(v), U, [0, 0, 0]), matVox({ ...shared, uSway: { value: 0.022 } }));
      m.position.set(x * U, 2.5 * U, z * U); m.material.uniforms.uAtp.value.copy(m.position); this.g.add(m); return m;
    });
    // 水：一塊盒子，上面那圈頂點跟著浪動
    const wg = new THREE.BoxGeometry(W - 0.12, 1, D - 0.12, Math.round(W * 3), 1, Math.round(D * 3));
    wg.translate(0, 0.5, 0);
    this.hit = { value: 0 }; this.at = { value: new THREE.Vector2() }; this.us = { value: 0 };
    const water = back => new THREE.ShaderMaterial({
      transparent: true, depthWrite: false, side: back ? THREE.BackSide : THREE.FrontSide,
      uniforms: { uT: uTime, uSlosh: this.us, uHit: this.hit, uAt: this.at, uLevel: this.level, uNight, uBg, uDim: this.dim, uBack: { value: back ? 1 : 0 } },
      vertexShader: WAVE + `uniform float uLevel;varying vec3 vN,vV,vP;varying float vTop,vTo;
void main(){vec3 p=position;float w=wave(p.xz);float e=.05;vec3 n=normal;
if(p.y>.5)p.y=uLevel+w;else p.y=0.;
if(normal.y>.5)n=normalize(vec3(-(wave(position.xz+vec2(e,0.))-w)/e,1.,-(wave(position.xz+vec2(0.,e))-w)/e));
vTo=uLevel+w-p.y;vTop=step(.5,normal.y);vP=p;vec4 q=modelMatrix*vec4(p,1.);vN=normalize(mat3(modelMatrix)*n);vV=normalize(cameraPosition-q.xyz);gl_Position=projectionMatrix*viewMatrix*q;}`,
      fragmentShader: `uniform float uNight,uBack,uDim,uT;uniform vec3 uBg;varying vec3 vN,vV,vP;varying float vTop,vTo;
void main(){vec3 hi=mix(vec3(.42,.86,.92),vec3(.13,.55,.66),uNight),lo=mix(vec3(.05,.52,.74),vec3(.03,.20,.34),uNight);
float d=clamp(vTo/7.,0.,1.);vec3 c=mix(hi,lo,pow(d,.75));float a=mix(.07,.20,d);
if(uBack>.5){a=.92;float r=sin(vP.x*1.1+sin(uT*.3)*2.+vTo*.35)*.5+.5;c+=pow(r,5.)*.16*(1.-d);}
float line=smoothstep(.13,.05,vTo)*(1.-vTop);
if(vTop>.5){vec3 n=vN*(uBack>.5?-1.:1.);float f=pow(1.-abs(dot(vN,vV)),2.);c=mix(hi,vec3(1.),.18+f*.45);a=.42+f*.25;
float s=pow(max(dot(reflect(-vV,vN),normalize(vec3(-.35,.75,-.55))),0.),60.);c+=s*.9;a+=s*.5;}
c=mix(c,vec3(1.),line*.75);a=max(a,line*.85);
gl_FragColor=vec4(mix(c,uBg,uDim),clamp(a,0.,1.));}`,
    });
    this.wb = new THREE.Mesh(wg, water(true)); this.wf = new THREE.Mesh(wg, water(false));
    this.wb.frustumCulled = this.wf.frustumCulled = false;
    this.g.add(this.wb, this.wf);
    // 泡泡
    const n = Math.round(W * 1.6), bp = [], bs = [];
    for (let i = 0; i < n; i++) { const c = i % 3; bp.push((c - 1) * W * 0.3 + (rnd() - 0.5) * 0.7, rnd(), (rnd() - 0.5) * D * 0.7); bs.push(0.5 + rnd()); }
    const bg = new THREE.BufferGeometry(); bg.setAttribute('position', new THREE.Float32BufferAttribute(bp, 3)); bg.setAttribute('s', new THREE.Float32BufferAttribute(bs, 1));
    this.bub = new THREE.Points(bg, new THREE.ShaderMaterial({ transparent: true, depthWrite: false, uniforms: { uT: uTime, uLevel: this.level, uPx: (this.px = { value: 1 }), uDim: this.dim },
      vertexShader: `attribute float s;uniform float uT,uLevel,uPx;void main(){vec3 p=position;float k=fract(p.y+uT*(.10+.05*s));p.y=.8+k*(uLevel-.9);p.x+=sin(uT*2.+s*20.+k*9.)*.12;vec4 q=modelViewMatrix*vec4(p,1.);gl_Position=projectionMatrix*q;gl_PointSize=uPx*s*.30*(.5+.5*k)/-q.z;}`,
      fragmentShader: `uniform float uDim;void main(){vec2 p=gl_PointCoord-.5;float r=length(p)*2.;if(r>1.)discard;float a=smoothstep(.55,.95,r)*.75+.12;a+=smoothstep(.22,.1,length(p-vec2(-.16,-.16)))*.9;gl_FragColor=vec4(1.,1.,1.,min(a,1.)*(1.-uDim));}` }));
    this.bub.frustumCulled = false; this.g.add(this.bub);
    // 玻璃與底座
    const gg = new THREE.BoxGeometry(W, H, D); gg.translate(0, H / 2, 0);
    this.glass = new THREE.Mesh(gg, glass); this.g.add(this.glass);
    const base = new THREE.Mesh(new THREE.BoxGeometry(W + 0.5, 0.45, D + 0.5), matVox({ ...shared, uLevel: { value: -9 } }));
    const bc = new Float32Array(24 * 3); for (let i = 0; i < 24; i++) bc.set([0.40, 0.29, 0.35], i * 3);
    base.geometry.setAttribute('color', new THREE.BufferAttribute(bc, 3)); base.position.y = -0.23; this.g.add(base);
    const sh = new THREE.Mesh(new THREE.PlaneGeometry(W * 1.7, D * 1.9), new THREE.ShaderMaterial({ transparent: true, depthWrite: false, uniforms: { uDim: this.dim, uNight }, vertexShader: `varying vec2 vU;void main(){vU=uv-.5;gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.);}`, fragmentShader: `uniform float uDim,uNight;varying vec2 vU;void main(){vec2 q=max(abs(vU)-vec2(.22,.20),0.);float a=smoothstep(.27,0.,length(q));gl_FragColor=vec4(mix(vec3(.10,.22,.30),vec3(.1,.5,.6),uNight),a*a*.34*(1.-uDim));}` }));
    sh.rotation.x = -Math.PI / 2; sh.position.y = -0.5; this.sh = sh; this.g.add(sh);
  }
  add(kind, big) {
    const m = new THREE.Mesh(fishGeo[kind], matVox({ uDim: this.dim, uLevel: this.level, uWag: { value: big ? 0.03 : 0.16 } }));
    const s = big ? 1 : 0.86 + rnd() * 0.32, n = this.fish.length;
    m.scale.setScalar(s); this.g.add(m);
    const f = { m, s, kind, big, t: rnd() * 60, w: (big ? 0.17 : 0.34) + rnd() * 0.1, a: rnd() * 6.3, b: rnd() * 6.3, h: (n * 0.382 + rnd() * 0.1) % 1, drop: 0, vy: 0, yaw: 0 };
    this.fish.push(f); return f;
  }
  dropFish(kind) {
    if (still) return void this.add(kind);
    const f = this.add(kind); f.drop = 1; f.y = this.H + 5; f.x = (rnd() - 0.5) * this.W * 0.4; f.z = this.D * 0.12; f.vy = 0; f.m.position.set(f.x, f.y, f.z);
  }
  step(dt) {
    // 水位慢慢到位；晃動是一個會自己停的彈簧
    this.vel += ((this.goal - this.level.value) * 14 - this.vel * 3.4) * dt; this.level.value += this.vel * dt;
    this.sv += (-this.slosh * 42 - this.sv * 2.2) * dt; this.slosh += this.sv * dt; this.us.value = Math.max(-1.4, Math.min(1.4, this.slosh));
    this.hit.value *= Math.exp(-dt * 1.9); this.scare = Math.max(0, this.scare - dt * 0.8);
    const bottom = 1.75, top = this.level.value - 0.75;
    for (const f of this.fish) {
      const u = f.m.material.uniforms, len = f.big ? (f.kind === 'whale' ? 5.4 : 2.9) : 1.6;
      if (f.drop) {
        f.vy -= 26 * dt; f.y += f.vy * dt; f.m.rotation.set(0, -0.5, -0.9 + f.y * 0.03);
        if (f.y < this.level.value) { splash(this, f.x, f.z); this.hit.value = 0.5; this.at.value.set(f.x, f.z); this.sv += 3; this.scare = 0.7; f.drop = 0; f.from = new V3(f.x, f.y, f.z); f.mix = 0; }
        f.m.position.set(f.x, f.y, f.z); u.uAtp.value.copy(f.m.position); continue;
      }
      f.t += dt * (1 + this.scare * 3.4);
      const ax = Math.max(0.2, this.W / 2 - len), az = Math.max(0.15, this.D / 2 - (f.big ? 2.6 : 1.5)), w = f.w;
      const P = t => [ax * Math.sin(w * t + f.a), az * Math.cos(w * t * (f.big ? 1 : 0.73) + f.b)];
      const [x, z] = P(f.t), [x2, z2] = P(f.t + 0.06);
      const lo = bottom + (f.big ? 0.8 : 0), hi = Math.max(lo + 0.05, top - (f.big ? 0.9 : 0));
      const k = Math.min(1, Math.max(0, f.h + Math.sin(f.t * 0.5 + f.a) * 0.12)), y = lo + (hi - lo) * k;
      const want = Math.atan2(-(z2 - z), x2 - x); let dy = want - f.yaw; dy = Math.atan2(Math.sin(dy), Math.cos(dy)); f.yaw += dy * Math.min(1, dt * 7);
      f.m.position.set(x, y, z);
      if (f.from) { f.mix += dt / 1.3; const e = Math.min(1, f.mix), q = e * e * (3 - 2 * e); f.m.position.lerpVectors(f.from, f.m.position, q); f.m.position.y -= Math.sin(Math.min(1, f.mix) * Math.PI) * 1.1 * Math.min(1, (this.level.value - 2) / 3); if (f.mix >= 1) f.from = null; }
      f.m.position.y = Math.max(bottom - 0.25, f.m.position.y);
      f.m.rotation.set(0, f.yaw, Math.cos(f.t * 0.5 + f.a) * 0.06);
      u.uPh.value = f.t * (f.big ? 2.2 : 8.5); u.uAtp.value.copy(f.m.position);
    }
    for (const w of this.weeds) w.material.uniforms.uPh.value = uTime.value * 1.1 + w.position.x;
  }
  order(k) { this.sh.renderOrder = k; this.wb.renderOrder = k + 1; this.bub.renderOrder = k + 2; this.wf.renderOrder = k + 3; this.glass.renderOrder = k + 4; }
}

// 水花：一把小方塊
const bits = [], bitMesh = new THREE.InstancedMesh(new THREE.BoxGeometry(0.2, 0.2, 0.2), new THREE.MeshBasicMaterial({ color: '#c9f3fa' }), 60);
bitMesh.frustumCulled = false; bitMesh.count = 0; scene.add(bitMesh);
function splash(t, x, z) {
  for (let i = 0; i < 26; i++) { const a = rnd() * 6.3, r = 1 + rnd() * 2.6; const p = t.g.localToWorld(new V3(x, t.level.value, z)); bits.push({ p, v: new V3(Math.cos(a) * r, 5 + rnd() * 6, Math.sin(a) * r), y: p.y, s: 0.5 + rnd() }); }
  if (navigator.vibrate) try { navigator.vibrate(12); } catch (e) { /* 沒有就算了 */ }
}
const M = new THREE.Matrix4();
function stepBits(dt) {
  for (let i = bits.length - 1; i >= 0; i--) { const b = bits[i]; b.v.y -= 24 * dt; b.p.addScaledVector(b.v, dt); if (b.p.y < b.y - 0.2) bits.splice(i, 1); }
  bitMesh.count = Math.min(60, bits.length);
  for (let i = 0; i < bitMesh.count; i++) { M.makeScale(bits[i].s, bits[i].s, bits[i].s); M.setPosition(bits[i].p); bitMesh.setMatrixAt(i, M); }
  bitMesh.instanceMatrix.needsUpdate = true;
}

// ---------------------------------------------------------------- 五個缸：四類各一個，加一片大海
const G = ['#3f9d5a', '#2f8a55', '#57b05c'], PINK = ['#ee7f93', '#ffc2cb'], ORG = ['#f0964a', '#ffd09a'], VIO = ['#9a7bd0', '#d3c0f2'];
const small = cats.map((c, i) => {
  const t = new Tank(11, 8, 7.8, (o, w, nx, nz) => {
    props[c.key](o, i % 2 ? 5 : -7, -3);
    const s = i % 2 ? -1 : 1;
    coral(o, s * 9, -6, 8 + i % 3, [PINK, ORG, VIO, PINK][i]);
    rock(o, s * 11, 5, 3, '#8f8ea0');
    w.push([s * 13, -9, 15, G[0]], [s * 11, -10, 11, G[1]], [s * 14, -5, 9, G[2]], [-s * 14, 8, 8, G[1]], [-s * 14, -10, 13, G[2]]);
  });
  for (let k = 0; k < c.fish; k++) t.add(c.key);
  return t;
});
const sea = new Tank(26, 14.5, 12, (o, w, nx, nz) => {
  props.home(o, -31, -8); props.move(o, 26, -7); props.shop(o, 6, 9); props.food(o, -13, 7);
  coral(o, -19, -13, 11, PINK); coral(o, 9, -13, 10, VIO); coral(o, 38, 8, 8, ORG); rock(o, -2, -12, 5, '#8f8ea0'); rock(o, -38, 10, 4, '#8f8ea0');
  for (let k = 0; k < 13; k++) w.push([Math.round(-39 + k * 6.4), -16 + (k % 3), 14 + (k * 7) % 16, G[k % 3]]);
});
cats.forEach(c => { for (let k = 0; k < Math.min(4, c.fish); k++) sea.add(c.key); });
sea.add('whale', true).h = 0.85; sea.add('turtle', true).h = 0.4;
function levels(now) {
  const f = p => 0.29 + 0.60 * p, t = total();
  small.forEach((k, i) => { k.goal = k.H * f(share(cats[i])); if (now) k.level.value = k.goal; });
  sea.goal = sea.H * (0.45 + 0.46 * share(t)); if (now) sea.level.value = sea.goal;
}
levels(true);

// ---------------------------------------------------------------- 擺法與鏡頭
let spin = 0, spinTo = 0, spinV = 0, look = 0, lookTo = 0, dragging = false, W = 1, H = 1;
const R = 11;
function place(dt) {
  if (!dragging) { spinV += ((spinTo - spin) * 70 - spinV * 13) * dt; spin += spinV * dt; }
  look += (lookTo - look) * Math.min(1, dt * 9);
  small.forEach((t, i) => {
    t.g.visible = mode !== 'sea';
    if (mode === 'ring') {
      const a = (i * Math.PI / 2) + spin, c = Math.cos(a);
      t.g.position.set(Math.sin(a) * R * 1.12, 0, c * R - R); t.g.rotation.y = a + 0.42 * Math.max(0, c); t.g.scale.setScalar(1);
      t.dim.value = Math.min(0.82, Math.max(0, (1 - c) * 0.55)); t.g.visible = c > -0.6;
    } else { t.g.position.set((i - 1.5) * 12.6, 0, 0); t.g.rotation.y = 0.38 + look; t.dim.value = 0; }
  });
  sea.g.visible = mode === 'sea'; sea.g.rotation.y = look + (still ? 0.12 : Math.sin(uTime.value * 0.16) * 0.14);
  const v = { ring: [0, 9.2, 30, 2.75, 22.5, 15.2], row: [0, 17, 70, 3.1, 10, 53], sea: [0, 12, 46, 6.4, 26, 31] }[mode];
  cam.fov = v[4]; cam.aspect = W / H;
  // 寬度不夠就往後退，兩邊不會被切掉
  const need = v[5] / (2 * Math.tan(v[4] * Math.PI / 360) * cam.aspect), z = Math.max(v[2], need);
  cam.position.set(0, v[1] * z / v[2], z); cam.lookAt(0, v[3], 0); cam.updateProjectionMatrix();
  const px = H * gl.getPixelRatio() / (2 * Math.tan(v[4] * Math.PI / 360));
  tanks.filter(t => t.g.visible).sort((a, b) => cam.position.distanceTo(b.g.position) - cam.position.distanceTo(a.g.position)).forEach((t, i) => { t.order(i * 10); t.px.value = px; });
}
function size() { const r = $('gl').getBoundingClientRect(); if (!r.width) return; W = r.width; H = r.height; gl.setSize(W, H, false); draw(0); }
const ro = new ResizeObserver(size); ro.observe($('gl'));

function draw(dt) {
  // 掉格的時候拆成幾小步算，轉盤和水才不會慢動作
  const n = Math.max(1, Math.ceil(dt / 0.034)), d = dt / n;
  for (let i = 0; i < n; i++) { uTime.value += d; place(d); for (const t of tanks) if (t.g.visible) t.step(d); stepBits(d); }
  gl.render(scene, cam);
}
let last = 0, seen = true, raf = 0;
const io = new IntersectionObserver(e => { seen = e[0].isIntersecting; }); io.observe($('gl'));
function loop(now) { raf = requestAnimationFrame(loop); const dt = Math.min(0.25, (now - last) / 1000 || 0); last = now; if (seen && !document.hidden) { if (still) { const t = uTime.value; draw(dt); uTime.value = t; } else draw(dt); } }
theme(); size(); raf = requestAnimationFrame(loop);
new MutationObserver(theme).observe(document.documentElement, { attributes: true });
matchMedia('(prefers-color-scheme:dark)').addEventListener('change', () => setTimeout(theme));

// ---------------------------------------------------------------- 操作
function go(i) {
  const n = ((i % 4) + 4) % 4; let d = -n * Math.PI / 2 - spinTo; d = Math.atan2(Math.sin(d), Math.cos(d));
  if (Math.abs(d) > 0.01) small.forEach(t => { t.sv += Math.sign(d) * 4; });
  spinTo += d; front = n; paint();
}
$('tabs').onclick = e => { const b = e.target.closest('[data-i]'); if (b) go(+b.dataset.i); };
$('pick').onclick = e => { const b = e.target.closest('[data-m]'); if (!b) return; mode = b.dataset.m; $('phone').dataset.mode = mode; look = 0.5; lookTo = 0; paint(); theme(); size(); };
const cv = $('gl'); let px0 = 0, moved = 0, lx = 0, lv = 0, sp0 = 0;
cv.onpointerdown = e => { dragging = true; px0 = lx = e.clientX; moved = 0; lv = 0; sp0 = spin; try { cv.setPointerCapture(e.pointerId); } catch (x) { /* 合成事件沒有 */ } };
cv.onpointermove = e => {
  if (!dragging) return;
  const dx = e.clientX - lx; lx = e.clientX; moved += Math.abs(dx); lv = lv * 0.6 + dx * 0.4;
  if (mode === 'ring') spin = sp0 + (e.clientX - px0) / W * 2.1; else lookTo = Math.max(-0.9, Math.min(0.9, (e.clientX - px0) / W * 2));
  for (const t of tanks) t.sv += dx * 0.10;
};
const up = () => {
  if (!dragging) return; dragging = false; lookTo = 0;
  if (moved < 6) { const t = mode === 'sea' ? sea : mode === 'ring' ? small[front] : null; (t ? [t] : small).forEach(k => { k.scare = 1; k.hit.value = 0.22; k.at.value.set(0, k.D * 0.3); }); return; }
  if (mode === 'ring') { const s = spin + lv * 0.03, step = Math.PI / 2; let n = Math.round(s / step); const c = Math.round(sp0 / step); n = Math.max(c - 1, Math.min(c + 1, n)); spinTo = n * step; spinV = 0; front = (((-n) % 4) + 4) % 4; paint(); }
};
cv.onpointerup = up; cv.onpointercancel = up;
cv.onkeydown = e => { const d = { ArrowRight: 1, ArrowLeft: -1 }[e.key]; if (d) { e.preventDefault(); if (mode === 'ring') go(front + d); else { look += d * 0.4; } } };
$('add').onclick = () => {
  const i = mode === 'ring' ? front : addNo % 4, c = cats[i], [n, v] = c.adds[addNo % c.adds.length]; addNo++;
  c.spent += v; list.unshift([n, i, v]); if (list.length > 6) list.pop(); paint(true);
  const t = mode === 'sea' ? sea : small[i];
  // 缸裡太多就先讓最早那條離開，樣品才不會越跑越慢
  if (t.fish.length > 16) { const k = t.fish.findIndex(f => !f.big && !f.drop); t.g.remove(t.fish[k].m); t.fish.splice(k, 1); }
  t.dropFish(c.key); setTimeout(() => levels(), still ? 0 : 650);
};
window.__demo = { tanks, small, sea, go, cam, draw };
}
}
