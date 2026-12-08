// Mesa 3D da dieta (three.js r128, 1 unidade = 1 cm). O desenho da mesa vem do protótipo
// alimentos/prototipo-dieta-mesa.html; o Blazor manda as refeições (itens já em gramas) e
// os alimentos com os dados de desenho, e recebe o toque numa refeição.
// Um único renderer WebGL é movido entre os lugares (painel, miniatura, folha) e só
// desenha quando algo muda: câmera em movimento, item novo, tema.
(function () {
"use strict";
// three.js r128 (MIT) servido pelo próprio app: o CSP só aceita script do mesmo domínio e o app roda offline.
const THREE_URL = "_content/SistemaPersonal.Shared/lib/three-r128/three.min.js";
const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
function rng(seed) { let s = 2166136261; for (const ch of String(seed)) s = Math.imul(s ^ ch.charCodeAt(0), 16777619) >>> 0; return () => { s = (Math.imul(s, 1664525) + 1013904223) >>> 0; return s / 4294967296; }; }
const esc = s => String(s).replace(/[&<>"]/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]));
const reducedMotion = () => window.matchMedia && matchMedia("(prefers-reduced-motion: reduce)").matches;
const S = { meals: [], active: null, view: "meal", cam: "3d", ghost: null, justAdded: null };
const BYID = {};
let dotnet = null;
const grams = i => i.g;
const activeMeal = () => S.meals.find(m => m.id === S.active) || S.meals[0] || { id: null, items: [] };

// Alimento sem dados de mesa (o resto da TACO): desenho genérico pela categoria.
const FALLBACK = {
  "Bebidas": ["copo", "beb", "liquido", "#c9a27a"],
  "Frutas": ["pires", "fruta", "pedacos", "#e0a34a"],
  "Laticínios": ["tigela", "outro", "cremoso", "#f2ece0"],
  "Verduras e legumes": ["prato", "veg", "pedacos", "#6f9a4a"],
  "Proteínas": ["prato", "prot", "moida", "#a8643c"],
  "Carboidratos": ["prato", "carb", "grao", "#e8d6b0"],
  "Gorduras e sementes": ["potinho", "gord", "cremoso", "#d9b56a"]
};
function toFood(x) {
  const t = x.tableModel || {};
  const fb = x.isLiquid ? FALLBACK["Bebidas"] : FALLBACK[x.category] || ["prato", "outro", "", "#c9b8a5"];
  const m = (x.servings || []).map(s => [s.name, s.plural || s.name, s.grams, s.source === "estimativa" ? "e" : "u"]);
  return { id: t.chave || x.id, n: x.name, v: t.recipiente || fb[0], role: t.papelNoPrato || fb[1], a: t.desenho || fb[2],
    col: t.cor || fb[3], d: t.densidade || 1, u: t.pesoPeca_g || null, t: t.espessura_cm || null, ml: !!x.isLiquid,
    m: m.length ? m : [["g", "g", 100, "u"]] };
}
function pickMeal(id) {
  S.active = id; S.view = "meal"; aimCamera(true);
  if (dotnet) dotnet.invokeMethodAsync("OnMesaMealPicked", id).catch(() => { });
}

const G3 = { ok: false };
function init3D() {
  if (G3.ok || G3.failed || !window.THREE) return;
  const T = THREE;
  try {
    const renderer = new T.WebGLRenderer({ antialias: true });
    renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));
    renderer.shadowMap.enabled = true; renderer.shadowMap.type = T.PCFSoftShadowMap;
    renderer.outputEncoding = T.sRGBEncoding; renderer.toneMapping = T.ACESFilmicToneMapping; renderer.toneMappingExposure = 1.05;
    const scene = new T.Scene();
    const camera = new T.PerspectiveCamera(30, 1, 2, 2000);
    const hemi = new T.HemisphereLight(0xfff4e6, 0x3a2a20, .62); scene.add(hemi);
    const sun = new T.DirectionalLight(0xfff0da, 1.0); sun.castShadow = true; const shadow = matchMedia("(pointer: coarse)").matches ? 1024 : 2048; sun.shadow.mapSize.set(shadow, shadow); // celular: sombra mais leve
    Object.assign(sun.shadow.camera, { left: -48, right: 48, top: 48, bottom: -48, near: 10, far: 260 }); sun.shadow.bias = -.0004; sun.shadow.normalBias = .03; sun.shadow.radius = 5;
    scene.add(sun, sun.target);
    const fill = new T.DirectionalLight(0xdfe7ff, .28); fill.position.set(60, 50, -40); scene.add(fill);
    const wrap = document.createElement("div"); wrap.className = "c3";
    wrap.appendChild(renderer.domElement);
    const lbls = document.createElement("div"); lbls.className = "lbls"; wrap.appendChild(lbls);
    const hint = document.createElement("div"); hint.className = "hint"; hint.textContent = "Arraste para girar"; wrap.appendChild(hint);
    Object.assign(G3, { ok: true, T, renderer, scene, camera, sun, wrap, lbls, hint, settings: new Map(), table: null, mats: {}, tex: {},
      cur: { tx: 0, ty: 0, tz: 0, az: 0, el: .9, dist: 80 }, want: null, user: { az: 0, el: 0, zoom: 1 }, pops: [], dirty: true, size: [0, 0] });
    buildTable();
    bindCanvas();
    setRoomColor();
    G3.cur = Object.assign(G3.cur, { tx: 0, ty: 2, tz: 32, az: 0, el: .9, dist: 90 });
  } catch (e) { G3.ok = false; G3.failed = true; console.warn("WebGL indisponível", e); }
}
/* ---------- texturas procedurais ---------- */
function canvasTex(w, h, draw, rep) {
  const T = G3.T, c = document.createElement("canvas"); c.width = w; c.height = h; const x = c.getContext("2d"); draw(x, w, h);
  const t = new T.CanvasTexture(c); t.encoding = T.sRGBEncoding; t.anisotropy = 4; if (rep) { t.wrapS = t.wrapT = T.RepeatWrapping; }
  return t;
}
function woodTex() {
  return G3.tex.wood || (G3.tex.wood = canvasTex(1024, 1024, (x, w, h) => {
    const R = rng("wood"); x.fillStyle = "#8a5d3d"; x.fillRect(0, 0, w, h);
    for (let p = 0; p < 6; p++) { const y0 = p * h / 6; x.fillStyle = `rgba(${90 + R() * 40},${55 + R() * 25},${30 + R() * 15},.35)`; x.fillRect(0, y0, w, h / 6); }
    for (let i = 0; i < 520; i++) { const y = R() * h; x.strokeStyle = `rgba(${R() < .5 ? "60,35,20" : "170,120,80"},${.06 + R() * .14})`; x.lineWidth = .6 + R() * 2.2; x.beginPath(); x.moveTo(0, y); for (let xx = 0; xx <= w; xx += 64) x.lineTo(xx, y + Math.sin(xx / 90 + i) * 3 + (R() - .5) * 2); x.stroke(); }
    for (let k = 0; k < 7; k++) { const cx = R() * w, cy = R() * h; for (let r = 4; r < 30; r += 3) { x.strokeStyle = "rgba(55,30,15,.18)"; x.beginPath(); x.ellipse(cx, cy, r * 2.4, r, 0, 0, 7); x.stroke(); } }
    x.fillStyle = "rgba(40,22,12,.55)"; for (let p = 1; p < 6; p++) x.fillRect(0, p * h / 6 - 1.5, w, 3);
  }, true));
}
function linenTex() {
  return G3.tex.linen || (G3.tex.linen = canvasTex(512, 512, (x, w, h) => {
    const R = rng("linen"); x.fillStyle = "#e3d6c3"; x.fillRect(0, 0, w, h);
    for (let i = 0; i < w; i += 2) { x.fillStyle = `rgba(120,95,70,${.04 + R() * .06})`; x.fillRect(i, 0, 1, h); x.fillRect(0, i, w, 1); }
    for (let i = 0; i < 2600; i++) { x.fillStyle = `rgba(${R() < .5 ? "255,255,255" : "110,85,60"},${R() * .12})`; x.fillRect(R() * w, R() * h, 2 + R() * 6, 1); }
  }, true));
}
function speckTex(key, base, specks, n, size = 2) {
  return G3.tex[key] || (G3.tex[key] = canvasTex(256, 256, (x, w, h) => {
    const R = rng(key); x.fillStyle = base; x.fillRect(0, 0, w, h);
    for (let i = 0; i < n; i++) { x.fillStyle = specks[i % specks.length]; x.globalAlpha = .25 + R() * .6; x.beginPath(); x.ellipse(R() * w, R() * h, size * (.4 + R()), size * (.3 + R() * .5), R() * 3, 0, 7); x.fill(); }
    x.globalAlpha = 1;
  }, true));
}
function grillTex(col) {
  const k = "grill" + col;
  return G3.tex[k] || (G3.tex[k] = canvasTex(256, 256, (x, w, h) => {
    const R = rng(k); const g = x.createRadialGradient(w / 2, h / 2, 10, w / 2, h / 2, w * .7); g.addColorStop(0, col); g.addColorStop(1, shadeHex(col, -.25)); x.fillStyle = g; x.fillRect(0, 0, w, h);
    for (let i = 0; i < 900; i++) { x.fillStyle = `rgba(${R() < .5 ? "90,50,20" : "255,240,210"},${R() * .15})`; x.fillRect(R() * w, R() * h, 2 + R() * 3, 1 + R() * 2); }
    x.strokeStyle = "rgba(60,30,12,.65)"; x.lineCap = "round";
    for (let i = -2; i < 6; i++) { x.lineWidth = 9 + R() * 4; x.beginPath(); x.moveTo(i * 52, 0); x.lineTo(i * 52 + 140, h); x.stroke(); }
  }, true));
}
function sliceTex(kind) {
  return G3.tex["sl" + kind] || (G3.tex["sl" + kind] = canvasTex(256, 256, (x, w, h) => {
    const R = rng(kind), c = w / 2;
    if (kind === "tomate") {
      x.fillStyle = "#c92a23"; x.fillRect(0, 0, w, h); x.fillStyle = "#e9554a"; x.beginPath(); x.arc(c, c, 112, 0, 7); x.fill();
      for (let i = 0; i < 4; i++) { const a = i * Math.PI / 2 + .4; x.fillStyle = "#f08a6c"; x.beginPath(); x.ellipse(c + Math.cos(a) * 58, c + Math.sin(a) * 58, 40, 28, a, 0, 7); x.fill(); for (let s = 0; s < 7; s++) { x.fillStyle = "#f6dc8c"; x.beginPath(); x.ellipse(c + Math.cos(a) * (40 + s * 5) + (R() - .5) * 16, c + Math.sin(a) * (40 + s * 5) + (R() - .5) * 16, 5, 3, a, 0, 7); x.fill(); } }
      x.fillStyle = "#e14a3f"; x.beginPath(); x.arc(c, c, 26, 0, 7); x.fill();
    } else if (kind === "pepino") {
      x.fillStyle = "#3f7a2c"; x.fillRect(0, 0, w, h); x.fillStyle = "#cfe3a6"; x.beginPath(); x.arc(c, c, 116, 0, 7); x.fill(); x.fillStyle = "#e4efc8"; x.beginPath(); x.arc(c, c, 70, 0, 7); x.fill();
      for (let i = 0; i < 3; i++) { const a = i * 2.09; for (let s = 0; s < 4; s++) { x.fillStyle = "#f4f6e0"; x.beginPath(); x.ellipse(c + Math.cos(a) * (18 + s * 11), c + Math.sin(a) * (18 + s * 11), 6, 3.5, a, 0, 7); x.fill(); } }
    } else if (kind === "melancia") {
      x.fillStyle = "#e8484a"; x.fillRect(0, 0, w, h); for (let i = 0; i < 14; i++) { x.fillStyle = "#1b1310"; x.beginPath(); x.ellipse(40 + R() * 180, 60 + R() * 150, 5, 8, R() * 3, 0, 7); x.fill(); }
    } else if (kind === "abacaxi") {
      x.fillStyle = "#c8962f"; x.fillRect(0, 0, w, h); x.fillStyle = "#f4d443"; x.beginPath(); x.arc(c, c, 114, 0, 7); x.fill(); x.strokeStyle = "rgba(220,170,40,.6)"; x.lineWidth = 2; for (let i = 0; i < 28; i++) { const a = i / 28 * 6.283; x.beginPath(); x.moveTo(c + Math.cos(a) * 26, c + Math.sin(a) * 26); x.lineTo(c + Math.cos(a) * 110, c + Math.sin(a) * 110); x.stroke(); } x.fillStyle = "#f6e9a8"; x.beginPath(); x.arc(c, c, 22, 0, 7); x.fill();
    } else if (kind === "pao") {
      x.fillStyle = "#f2e2c2"; x.fillRect(0, 0, w, h); for (let i = 0; i < 1600; i++) { x.fillStyle = `rgba(${R() < .5 ? "190,160,110" : "255,250,235"},${R() * .5})`; x.beginPath(); x.ellipse(R() * w, R() * h, 1 + R() * 3, .8 + R() * 2, R() * 3, 0, 7); x.fill(); }
    } else if (kind === "paoint") {
      x.fillStyle = "#c79b67"; x.fillRect(0, 0, w, h); for (let i = 0; i < 1500; i++) { x.fillStyle = `rgba(${R() < .6 ? "120,80,40" : "235,210,170"},${R() * .6})`; x.beginPath(); x.ellipse(R() * w, R() * h, 1 + R() * 3, .8 + R() * 2, R() * 3, 0, 7); x.fill(); }
    }
  }));
}
function shadeHex(hex, amt) { const n = parseInt(hex.slice(1), 16); let r = n >> 16, g = (n >> 8) & 255, b = n & 255; const t = amt < 0 ? 0 : 255, p = Math.abs(amt); r = Math.round((t - r) * p + r); g = Math.round((t - g) * p + g); b = Math.round((t - b) * p + b); return "#" + ((1 << 24) + (r << 16) + (g << 8) + b).toString(16).slice(1); }
/* ---------- materiais ---------- */
function mat(col, rough = .7, o = {}) {
  const k = col + rough + JSON.stringify(o);
  if (G3.mats[k]) return G3.mats[k];
  const T = G3.T; const m = new T.MeshStandardMaterial(Object.assign({ color: new T.Color(col).convertSRGBToLinear(), roughness: rough, metalness: 0 }, o));
  return (G3.mats[k] = m);
}
const CERAMIC = () => mat("#f7f4ee", .22);
/* ---------- geometrias utilitárias ---------- */
function lathe(pts, seg = 64) { const T = G3.T; return new T.LatheGeometry(pts.map(p => new T.Vector2(p[0], p[1])), seg); }
function bump(geo, amp, seed, freq = 1) {
  const p = geo.attributes.position, n = geo.attributes.normal; if (!n) geo.computeVertexNormals();
  const N = geo.attributes.normal, h = (x, y, z) => { const s = Math.sin(x * 12.9898 * freq + y * 78.233 * freq + z * 37.719 * freq + seed) * 43758.5453; return s - Math.floor(s); };
  for (let i = 0; i < p.count; i++) { const x = p.getX(i), y = p.getY(i), z = p.getZ(i), d = (h(Math.round(x * 50) / 50, Math.round(y * 50) / 50, Math.round(z * 50) / 50) - .5) * amp; p.setXYZ(i, x + N.getX(i) * d, y + N.getY(i) * d, z + N.getZ(i) * d); }
  geo.computeVertexNormals(); return geo;
}
function halfEllipsoid(a, h, b, seg = 40) { const g = new G3.T.SphereGeometry(1, seg, Math.round(seg / 2), 0, Math.PI * 2, 0, Math.PI / 2); g.scale(a, h, b); return g; }
function moundFromVolume(V, k = .45, bRatio = .9) { const a = Math.cbrt(V / ((2 / 3) * Math.PI * bRatio * k)); return { a, h: a * k, b: a * bRatio }; }
function mesh(geo, m, shadow = true) { const x = new G3.T.Mesh(geo, m); x.castShadow = shadow; x.receiveShadow = true; return x; }
function pointOnMound(R, mo) { const r = Math.sqrt(R()) * .92, t = R() * Math.PI * 2; const x = Math.cos(t) * r * mo.a, z = Math.sin(t) * r * mo.b; return [x, mo.h * Math.sqrt(Math.max(0, 1 - r * r)), z]; }
function instanced(geo, m, n, place) {
  const T = G3.T, im = new T.InstancedMesh(geo, m, n), M = new T.Matrix4(), q = new T.Quaternion(), e = new T.Euler(), s = new T.Vector3(), p = new T.Vector3();
  for (let i = 0; i < n; i++) { const o = place(i); p.set(o.p[0], o.p[1], o.p[2]); e.set(o.r[0], o.r[1], o.r[2]); q.setFromEuler(e); s.set(o.s[0], o.s[1], o.s[2]); M.compose(p, q, s); im.setMatrixAt(i, M); if (o.c) im.setColorAt(i, new T.Color(o.c).convertSRGBToLinear()); }
  im.castShadow = true; im.receiveShadow = true; return im;
}
/* ---------- recipientes ---------- */
function plateGeo(R = 13) { const s = R / 13; return lathe([[0, .35], [8.4, .35], [8.6, 0], [9.2, 0], [9.7, .42], [11.4, 1.0], [12.9, 1.72], [13.15, 1.86], [12.95, 1.95], [11.3, 1.28], [9.9, .8], [9.4, .66], [0, .64]].map(p => [p[0] * s, p[1] * Math.max(s, .8)])); }
function makePlate(R = 13) {
  const T = G3.T, g = new T.Group(); g.add(mesh(plateGeo(R), CERAMIC()));
  const ring = new T.Mesh(new T.TorusGeometry(R * .945, .07, 6, 96), mat("#c0603d", .4)); ring.rotation.x = -Math.PI / 2; ring.position.y = 1.62 * Math.max(R / 13, .8); g.add(ring);
  g.userData.base = .64 * Math.max(R / 13, .8); return g;
}
function bowlSpec(kind) { return kind === "cumbuca" ? { rt: 5.6, rb: 2.4, h: 4.8, t: .35, col: "#7c4026", rough: .35 } : kind === "potinho" ? { rt: 3.6, rb: 2.8, h: 3.2, t: .3, col: "#f2eee6", rough: .25 } : { rt: 7.2, rb: 3.6, h: 6.2, t: .35, col: "#efe9de", rough: .28 }; }
function makeBowl(kind) {
  const sp = bowlSpec(kind), T = G3.T, g = new T.Group();
  const outer = [[0, 0], [sp.rb - .3, 0], [sp.rb, .25], [sp.rb + .2, .5]], inner = [];
  for (let i = 0; i <= 10; i++) { const t = i / 10, y = .5 + t * (sp.h - .5), r = sp.rb + .2 + (sp.rt - sp.rb) * Math.pow(t, .75); outer.push([r, y]); inner.unshift([r - sp.t, Math.max(.75, y)]); }
  const pts = outer.concat([[sp.rt - sp.t / 2, sp.h + .12]], inner, [[0, .75]]);
  g.add(mesh(lathe(pts), mat(sp.col, sp.rough)));
  if (kind === "cumbuca") { const inside = mesh(lathe(inner.slice().reverse().concat([[0, .76]]).reverse()), mat("#efe6da", .3), false); g.add(inside); }
  g.userData.spec = sp;
  g.userData.fill = V => { let y = .75, vol = 0; const dy = .05; while (vol < V && y < sp.h) { const t = (y - .5) / (sp.h - .5), r = sp.rb + .2 + (sp.rt - sp.rb) * Math.pow(Math.max(t, 0), .75) - sp.t; vol += Math.PI * r * r * dy; y += dy; } const t = (y - .5) / (sp.h - .5); return { y: Math.min(y, sp.h - .2), r: sp.rb + .2 + (sp.rt - sp.rb) * Math.pow(Math.max(t, 0), .75) - sp.t - .05 }; };
  return g;
}
function glassGeo(rb, rt, h, t = .18) { return lathe([[0, 0], [rb, 0], [rb + .1, .3], [rt, h], [rt - t, h], [rb - t + .1, .55], [0, .55]], 48); }
function makeDrink(f, ml) {
  const T = G3.T, g = new T.Group(), col = f.col;
  if (f.v === "xicara") {
    const big = ml > 110, rb = big ? 2.8 : 2.1, rt = big ? 4.3 : 3.1, h = big ? 6.6 : 5;
    g.add(mesh(lathe([[0, 0], [rb + 1.2, 0], [rb + 1.5, .2], [rb + 4, .55], [rb + 4.1, .72], [rb + 3.8, .74], [rb + 1.3, .46], [0, .5]]), CERAMIC()));
    const cup = mesh(lathe([[0, .5], [rb, .5], [rb + .3, .9], [rt, h], [rt - .25, h], [rb, 1.2], [0, 1.2]]), CERAMIC()); g.add(cup);
    const hd = mesh(new T.TorusGeometry(h * .26, .35, 10, 24, Math.PI * 1.1), CERAMIC()); hd.position.set(rt + .2, h * .55, 0); hd.rotation.z = -Math.PI * .55; g.add(hd);
    const lvl = Math.min(h - .5, 1.2 + (h - 1.7) * clamp(ml / (big ? 200 : 80), .2, 1));
    const rr = rb + (rt - rb) * ((lvl - .9) / (h - .9)) - .22;
    const liq = mesh(new T.CircleGeometry(rr, 40), mat(col, .15), false); liq.rotation.x = -Math.PI / 2; liq.position.y = lvl; g.add(liq);
    g.userData.h = h; return g;
  }
  if (f.v === "coqueteleira") {
    const r = 4.2, h = 16, scoops = Math.max(1, ml / 30), vol = 230 * scoops, lvl = clamp(vol / (Math.PI * r * r), 2, h - 2);
    g.add(mesh(new T.CylinderGeometry(r, r * .95, h, 40, 1, true).translate(0, h / 2, 0), mat("#e9eef2", .3, { transparent: true, opacity: .45, side: T.DoubleSide }), false));
    g.add(mesh(new T.CylinderGeometry(r - .15, r * .95 - .15, lvl, 40).translate(0, lvl / 2 + .1, 0), mat(col, .45)));
    g.add(mesh(new T.CylinderGeometry(r + .25, r + .25, 3, 40).translate(0, h + 1.4, 0), mat("#2e3a46", .5)));
    g.add(mesh(new T.CylinderGeometry(1.2, 1.4, 1.6, 24).translate(0, h + 3.6, 0), mat("#1f2832", .5)));
    g.userData.h = h + 4.4; return g;
  }
  const big = ml > 200, rb = big ? 3.1 : 2.9, rt = big ? 4.1 : 3.8, h = big ? 12 : 9.3, cap = big ? 300 : 200;
  const glass = mesh(glassGeo(rb, rt, h), new T.MeshPhysicalMaterial({ color: 0xffffff, roughness: .05, metalness: 0, transparent: true, opacity: .22, side: T.DoubleSide, clearcoat: 1 }), false);
  glass.renderOrder = 2; g.add(glass);
  for (let i = 1; i < 6; i++) { const y = .6 + i * (h - .6) / 6.5; const ri = rb + (rt - rb) * (y / h); const rib = new T.Mesh(new T.TorusGeometry(ri + .02, .05, 4, 40), mat("#ffffff", .1, { transparent: true, opacity: .35 })); rib.rotation.x = Math.PI / 2; rib.position.y = y; g.add(rib); }
  const lvl = clamp(ml / cap, .1, .97) * (h - .7);
  const rTop = rb + (rt - rb) * ((lvl + .55) / h) - .2;
  g.add(mesh(lathe([[0, .56], [rb - .12, .56], [rTop, lvl + .55], [0, lvl + .55]], 40), mat(col, .2, { transparent: col === "#f8f5ee" ? false : true, opacity: .95 }), false));
  g.userData.h = h; return g;
}
/* ---------- alimentos ---------- */
function foodObj(f, g, R, ghostScale = 1) {
  const T = G3.T, grp = new T.Group(), V = g / (f.d || 1), A = f.a;
  const add = o => (grp.add(o), o);
  const count = f.u ? clamp(Math.round(g / f.u), 1, 10) : 1;
  switch (A) {
    case "grao": { const mo = moundFromVolume(V, .42); const m = add(mesh(bump(halfEllipsoid(mo.a, mo.h, mo.b), .18, 3), mat(f.col, .7)));
      const n = clamp(Math.round(mo.a * mo.b * 16), 80, 420); add(instanced(new T.SphereGeometry(1, 6, 4), mat(f.col, .45), n, i => { const p = pointOnMound(R, mo); return { p: [p[0], p[1] + .05, p[2]], r: [R() * 3, R() * 3, R() * 3], s: [.36, .13, .13] }; })); break; }
    case "pure": case "cuscuz": { const k = A === "cuscuz" ? .65 : .35; const mo = moundFromVolume(V, k); add(mesh(bump(halfEllipsoid(mo.a, mo.h, mo.b), A === "cuscuz" ? .25 : .12, 5), A === "cuscuz" ? new T.MeshStandardMaterial({ map: speckTex("cuscuz", f.col, ["#e0a92e", "#fbe38a"], 900, 2), roughness: .85 }) : mat(f.col, .45))); break; }
    case "massa": { const mo = moundFromVolume(V, .45); const m = mat(f.col, .4); const n = clamp(Math.round(V / 6), 12, 40);
      for (let i = 0; i < n; i++) { const pts = []; let a = R() * 6.28; for (let j = 0; j < 7; j++) { a += (R() - .3) * 1.4; const r = (.3 + R() * .7); pts.push(new T.Vector3(Math.cos(a) * r * mo.a, .15 + R() * mo.h * (1 - r * .7), Math.sin(a) * r * mo.b)); } add(mesh(new T.TubeGeometry(new T.CatmullRomCurve3(pts), 40, .12, 5), m)); } break; }
    case "batata": { const piece = f.id === "abobora" ? 2.4 : f.id === "batata" && g >= 60 ? 0 : 2.8;
      if (!piece) { for (let i = 0; i < count; i++) { const s = Math.cbrt((g / count) / .9 / ((4 / 3) * Math.PI * 1.4 * 1 * 1.1)); const o = add(mesh(bump(new T.SphereGeometry(1, 24, 16), .08, i), mat(f.col, .6))); o.scale.set(1.4 * s, 1 * s, 1.1 * s); o.position.set(i * 3.2 * s - (count - 1) * 1.6 * s, s * .9, 0); o.rotation.y = R(); } break; }
      const n = clamp(Math.round(V / (piece ** 3 * .55)), 1, 14); const geo = bump(new T.IcosahedronGeometry(1, 1), .25, 7);
      for (let i = 0; i < n; i++) { const o = add(mesh(geo, mat(f.col, .6))); const s = piece * (.42 + R() * .15); o.scale.set(s * 1.1, s * .85, s); const ring = Math.sqrt(n) * piece * .45; const a = R() * 6.28, d = Math.sqrt(R()) * ring; o.position.set(Math.cos(a) * d, s * .7 + (i > 7 ? piece * .5 : 0), Math.sin(a) * d); o.rotation.set(R() * 3, R() * 3, R() * 3); } break; }
    case "file": { const t = f.t || 1.2; const per = g / count;
      for (let i = 0; i < count; i++) { const area = per / 1.05 / t, b = Math.sqrt(area / (Math.PI * 1.55)), a = b * 1.55; const sh = new T.Shape(); for (let k = 0; k <= 24; k++) { const an = k / 24 * Math.PI * 2, j = 1 + (R() - .5) * .12; const x = Math.cos(an) * a * j, y = Math.sin(an) * b * j * (an > Math.PI ? 1.05 : .95); k ? sh.lineTo(x, y) : sh.moveTo(x, y); }
        const geo = new T.ExtrudeGeometry(sh, { depth: t * .55, bevelEnabled: true, bevelThickness: t * .22, bevelSize: Math.min(.35, b * .15), bevelSegments: 3, curveSegments: 24 }); geo.rotateX(-Math.PI / 2); geo.translate(0, t * .22, 0);
        const tex = grillTex(f.col); tex.repeat.set(1 / (2 * a), 1 / (2 * b)); tex.offset.set(.5, .5);
        const o = add(mesh(geo, [new T.MeshStandardMaterial({ map: tex, roughness: .55 }), mat(shadeHex(f.col, -.12), .6)])); o.position.set(i * 1.6, i * t * .8, i * 1.2); o.rotation.y = (R() - .5) * .6; } break; }
    case "desfiado": case "moida": { const mo = moundFromVolume(V, .42); add(mesh(bump(halfEllipsoid(mo.a, mo.h, mo.b), .3, 9), mat(shadeHex(f.col, -.05), .8)));
      const n = clamp(Math.round(mo.a * mo.b * (A === "moida" ? 9 : 6)), 30, 260);
      add(instanced(A === "moida" ? bump(new T.IcosahedronGeometry(1, 0), .2, 2) : new T.CylinderGeometry(.13, .1, 1.8, 5), mat(f.col, .75), n, i => { const p = pointOnMound(R, mo); const s = A === "moida" ? .32 + R() * .2 : 1; return { p: [p[0], p[1], p[2]], r: [R() * 3, R() * 3, Math.PI / 2 + (R() - .5)], s: [s, s * (A === "moida" ? .8 : .7 + R() * .6), s], c: shadeHex(f.col, (R() - .5) * .25) }; })); break; }
    case "ovo_frito": for (let i = 0; i < count; i++) { const sh = new T.Shape(); for (let k = 0; k <= 20; k++) { const an = k / 20 * 6.283, r = 5.2 * (1 + (R() - .5) * .28); k ? sh.lineTo(Math.cos(an) * r, Math.sin(an) * r) : sh.moveTo(Math.cos(an) * r, Math.sin(an) * r); }
        const geo = new T.ExtrudeGeometry(sh, { depth: .12, bevelEnabled: true, bevelThickness: .18, bevelSize: .5, bevelSegments: 3, curveSegments: 20 }); geo.rotateX(-Math.PI / 2);
        const w = add(mesh(geo, mat("#fbf8f1", .35))); w.position.set(i * 8, .2, (i % 2) * 1.5);
        const y = add(mesh(new T.SphereGeometry(1.65, 24, 16), mat("#f2a91c", .22))); y.scale.y = .55; y.position.set(i * 8 + .6, .55, (i % 2) * 1.5 - .4); } break;
    case "ovo_cozido": case "clara": for (let i = 0; i < count * 2; i++) { const half = new T.Group();
        const shell = mesh(new T.SphereGeometry(1, 24, 12, 0, Math.PI * 2, Math.PI / 2, Math.PI / 2), mat("#fbf9f3", .45)); shell.scale.set(2.75, 1.9, 2.05); half.add(shell);
        const cap = mesh(new T.CircleGeometry(1, 28), mat("#fbf9f3", .4)); cap.rotation.x = -Math.PI / 2; cap.scale.set(2.75, 2.05, 1); half.add(cap);
        if (A === "ovo_cozido") { const yk = mesh(new T.SphereGeometry(1, 20, 10, 0, 6.283, 0, Math.PI / 2), mat("#f2c23a", .7)); yk.scale.set(1.35, .18, 1.25); half.add(yk); }
        half.position.set((i % 2) * 6.2 - 3, 1.9, Math.floor(i / 2) * 4.6); half.rotation.y = (R() - .5) * .5; add(half); } break;
    case "mexido": { const mo = moundFromVolume(V, .5); const n = clamp(Math.round(V / 2.2), 6, 60); const geo = bump(new T.IcosahedronGeometry(1, 1), .35, 4);
      add(instanced(geo, mat(f.col, .55), n, i => { const p = pointOnMound(R, mo); const s = .7 + R() * .7; return { p: [p[0], Math.max(.4, p[1] * .8), p[2]], r: [R() * 3, R() * 3, R() * 3], s: [s * 1.2, s * .7, s], c: shadeHex(f.col, (R() - .5) * .2) }; })); break; }
    case "folhas": case "rucula": { const n = A === "rucula" ? clamp(Math.round(g / f.u), 4, 30) : clamp(Math.round(g / f.u * (f.u > 10 ? 1 : 1)), 1, 8);
      const L = A === "rucula" ? [6, 2.4] : [13, 10];
      const tex = leafTex(A, f.col);
      for (let i = 0; i < n; i++) { const geo = new T.PlaneGeometry(L[0], L[1], 10, 8); const p = geo.attributes.position; for (let k = 0; k < p.count; k++) { const x = p.getX(k), y = p.getY(k); p.setZ(k, (x * x) / (L[0] * 2.4) * 1.6 + Math.sin(x * 1.3 + y * 2.1 + i) * (A === "rucula" ? .1 : .45) + (y * y) / (L[1] * 3)); } geo.computeVertexNormals(); geo.rotateX(-Math.PI / 2);
        const o = add(mesh(geo, new T.MeshStandardMaterial({ map: tex, alphaTest: .5, side: T.DoubleSide, roughness: .55 }))); const a = R() * 6.28, d = Math.sqrt(R()) * (A === "rucula" ? 3.5 : 2.5); o.position.set(Math.cos(a) * d, .25 + i * .35, Math.sin(a) * d); o.rotation.y = R() * 6.28; o.rotation.x = (R() - .5) * .3; } break; }
    case "tomate": case "pepino": { const n = clamp(Math.round(g / f.u), 1, 12), per = g / n, h = A === "tomate" ? .45 : .32, r = Math.sqrt(per / (Math.PI * h)); const top = new T.MeshStandardMaterial({ map: sliceTex(A), roughness: .3 });
      for (let i = 0; i < n; i++) { const o = add(mesh(new T.CylinderGeometry(r, r, h, 32), [mat(A === "tomate" ? "#c22a22" : "#3f7a2c", .35), top, top])); const a = i / n * 2.4 - 1.2; o.position.set(Math.sin(a) * r * 1.6, h / 2 + i * .12, Math.cos(a) * r * .5 - r * .3); o.rotation.set((R() - .5) * .15, R() * 3, (R() - .5) * .15); } break; }
    case "ralado": { const mo = moundFromVolume(V / .35 * .5, .45); const n = clamp(Math.round(g / .1), 40, 360);
      add(instanced(new T.BoxGeometry(f.id === "cenourar" ? .16 : .45, .06, 2.2), mat(f.col, .5), n, i => { const p = pointOnMound(R, mo); return { p: [p[0], p[1] * (.4 + R() * .6), p[2]], r: [(R() - .5) * .8, R() * 3, (R() - .5) * .8], s: [1, 1, .6 + R() * .7], c: shadeHex(f.col, (R() - .5) * .25) }; })); break; }
    case "moedas": { const n = clamp(Math.round(g / 2.5), 2, 20); const top = mat(shadeHex(f.col, .1), .5);
      for (let i = 0; i < n; i++) { const o = add(mesh(new T.CylinderGeometry(1.15, 1.15, .45, 20), [mat(f.col, .5), top, top])); const a = R() * 6.28, d = Math.sqrt(R()) * Math.sqrt(n) * 1.1; o.position.set(Math.cos(a) * d, .25 + (i > 9 ? .45 : 0), Math.sin(a) * d); o.rotation.set((R() - .5) * .4, 0, (R() - .5) * .4); } break; }
    case "pedacos": { const n = clamp(Math.round(V / 3.2), 2, 20); const geo = bump(new T.BoxGeometry(1.5, 1.2, 1.5, 2, 2, 2), .12, 6);
      for (let i = 0; i < n; i++) { const o = add(mesh(geo, mat(shadeHex(f.col, (R() - .5) * .15), .45))); const a = R() * 6.28, d = Math.sqrt(R()) * Math.sqrt(n) * 1.15; o.position.set(Math.cos(a) * d, .6 + (i > 10 ? 1.1 : 0), Math.sin(a) * d); o.rotation.set(R() * .4, R() * 3, R() * .4); } break; }
    case "brocolis": { const n = clamp(Math.round(g / f.u), 1, 10); const stemM = mat("#9cbf6a", .55), crownM = mat(f.col, .8); const cg = bump(new T.SphereGeometry(.62, 10, 8), .18, 3);
      for (let i = 0; i < n; i++) { const fl = new T.Group(); fl.add(mesh(new T.CylinderGeometry(.42, .55, 2.4, 10).translate(0, 1.2, 0), stemM));
        for (let k = 0; k < 9; k++) { const a = k / 9 * 6.28, r = k ? .85 : 0; const c = mesh(cg, crownM); c.position.set(Math.cos(a) * r, 2.6 + (k ? 0 : .35), Math.sin(a) * r); fl.add(c); }
        fl.rotation.z = Math.PI / 2 - .25; const a = R() * 6.28, d = Math.sqrt(R()) * 2.8; fl.position.set(Math.cos(a) * d - 1.2, 1.2, Math.sin(a) * d); fl.rotation.y = R() * 6.28; add(fl); } break; }
    case "milho": { const mo = moundFromVolume(V / .7, .4); add(instanced(new T.BoxGeometry(.7, .55, .5), mat(f.col, .35), clamp(Math.round(g / .3), 20, 220), i => { const p = pointOnMound(R, mo); return { p: [p[0], p[1] * (.5 + R() * .5) + .25, p[2]], r: [R() * 3, R() * 3, R() * 3], s: [1, 1, 1], c: shadeHex(f.col, (R() - .5) * .15) }; })); break; }
    case "oleo": { const n = clamp(Math.round(g / 1.5), 2, 10); for (let i = 0; i < n; i++) { const o = add(mesh(new T.CircleGeometry(.5 + R() * .7, 16), mat(f.col, .02, { transparent: true, opacity: .55 }), false)); o.rotation.x = -Math.PI / 2; const a = R() * 6.28, d = Math.sqrt(R()) * 7; o.position.set(Math.cos(a) * d, 2.2 + R() * .8, Math.sin(a) * d); } break; }
    case "tapioca": { const n = count > 1 ? count : clamp(Math.round(g / f.m[0][2]), 1, 3); const r = f.id === "wrap" ? 11 : 8.5 * Math.cbrt((g / n) / 100); const tex = speckTex("tap" + f.id, f.id === "wrap" ? f.col : "#f3e8d2", ["#c98e45", "#b8742e", "#fbf3e2"], 700, 4);
      for (let i = 0; i < n; i++) { const sh = new T.Shape(); sh.moveTo(-r, 0); sh.absarc(0, 0, r, Math.PI, 0, true); sh.lineTo(-r, 0); const geo = new T.ExtrudeGeometry(sh, { depth: .5, bevelEnabled: true, bevelThickness: .4, bevelSize: .4, bevelSegments: 4, curveSegments: 32 }); geo.rotateX(-Math.PI / 2); tex.repeat.set(1 / (2 * r), 1 / (2 * r));
        const o = add(mesh(geo, [new T.MeshStandardMaterial({ map: tex, roughness: .8 }), mat(f.id === "wrap" ? "#c9944f" : "#e6cf9f", .8)])); o.position.set(0, .4 + i * 1.3, r * .45 + i * 1.2); o.rotation.y = (R() - .5) * .3; } break; }
    case "fatia": { const tex = sliceTex(f.id === "paoint" ? "paoint" : "pao"); const W = 10.5, H = 10, t = 1.2 * Math.cbrt(f.m[0][2] / 25);
      for (let i = 0; i < count; i++) { const sh = new T.Shape(); sh.moveTo(-W / 2, -H / 2); sh.lineTo(W / 2, -H / 2); sh.lineTo(W / 2, H * .18); sh.bezierCurveTo(W / 2 + 1.2, H * .5, W * .2, H * .62, 0, H * .58); sh.bezierCurveTo(-W * .2, H * .62, -W / 2 - 1.2, H * .5, -W / 2, H * .18); sh.lineTo(-W / 2, -H / 2);
        const geo = new T.ExtrudeGeometry(sh, { depth: t, bevelEnabled: true, bevelThickness: .25, bevelSize: .35, bevelSegments: 2, curveSegments: 18 }); geo.rotateX(-Math.PI / 2); tex.wrapS = tex.wrapT = T.RepeatWrapping; tex.repeat.set(1 / W, 1 / H);
        const o = add(mesh(geo, [new T.MeshStandardMaterial({ map: tex, roughness: .9 }), mat(f.id === "paoint" ? "#7a4f2a" : "#b5793c", .75)])); o.position.set(i * 2.2, .25 + i * (t + .5), i * 1.6); o.rotation.y = (i - (count - 1) / 2) * .25; } break; }
    case "paofrances": case "bisnaga": { const b = A === "bisnaga"; for (let i = 0; i < count; i++) { const s = Math.cbrt((g / count) / (b ? 20 : 50)), L = (b ? 3.6 : 6.6) * s, W = (b ? 1.9 : 3.3) * s, H = (b ? 1.7 : 2.7) * s;
        const o = add(mesh(bump(new T.SphereGeometry(1, 32, 20), .04, i), mat(f.col, .62))); o.scale.set(L, H, W);
        const p = add(mesh(new T.SphereGeometry(1, 20, 10), mat("#f0c98a", .7))); p.scale.set(L * .75, .35 * s, W * .28); p.position.y = H * .97;
        const x = (i % 3) * W * 2.3 - (Math.min(count, 3) - 1) * W * 1.15, z = Math.floor(i / 3) * L * 1.1; o.position.set(x, H * .9, z); p.position.x = x; p.position.z = z; p.position.y = H * 1.82; } break; }
    case "paoqueijo": for (let i = 0; i < count; i++) { const r = Math.cbrt(3 * (g / count) / .55 / (4 * Math.PI)); const o = add(mesh(bump(new T.SphereGeometry(r, 24, 16), .22, i), mat(f.col, .7))); o.scale.y = .82; const a = i / count * 6.28, d = count > 1 ? r * 1.4 : 0; o.position.set(Math.cos(a) * d, r * .8, Math.sin(a) * d); } break;
    case "queijo": { const minas = f.id === "minas"; for (let i = 0; i < count; i++) { const per = g / count, t = minas ? 1.1 * Math.cbrt(per / 30) : .2 * (per / 15), w = minas ? 7.6 : 8.6; const o = add(mesh(new T.BoxGeometry(w, Math.max(t, .15), minas ? w * .85 : w, 2, 1, 2), mat(f.col, minas ? .65 : .4))); o.position.set(i * 1.6, t / 2 + i * (t + .05), i * 1.3); o.rotation.y = .3 + i * .25; } break; }
    case "frios": for (let i = 0; i < count; i++) { const geo = new T.CylinderGeometry(5.2, 5.2, .16, 36, 1); const p = geo.attributes.position; for (let k = 0; k < p.count; k++) { const x = p.getX(k), z = p.getZ(k); p.setY(k, p.getY(k) + Math.sin(Math.atan2(z, x) * 5) * .22 * Math.min(1, Math.hypot(x, z) / 5)); } geo.computeVertexNormals();
        const o = add(mesh(geo, mat(f.col, .4))); o.position.set(i * 1.8 - 1, .3 + i * .3, i * 1.4); o.rotation.set(.05, R(), .04); } break;
    case "castanhas": { const n = clamp(Math.round(g / f.u), 1, 24); const sz = f.id === "castanha" ? [1.9, .95, 1.15] : f.id === "amendoa" ? [1.2, .45, .75] : [.62, .38, .38]; const geo = bump(new T.SphereGeometry(1, 16, 10), .06, 2);
      for (let i = 0; i < n; i++) { const o = add(mesh(geo, mat(shadeHex(f.col, (R() - .5) * .2), .7))); o.scale.set(...sz); const a = R() * 6.28, d = Math.sqrt(R()) * Math.sqrt(n) * sz[0] * .9; o.position.set(Math.cos(a) * d, sz[1] * .9 + (i > 12 ? sz[1] : 0), Math.sin(a) * d); o.rotation.y = R() * 6.28; } break; }
    case "barra": { add(mesh(new T.BoxGeometry(11, 1.6, 3.6, 4, 1, 1).translate(0, .8, 0), mat(f.col, .25))); const b = add(mesh(new T.BoxGeometry(4, 1.62, 3.62).translate(-1.5, .8, 0), mat("#e8b44c", .3))); break; }
    case "banana": for (let i = 0; i < count; i++) { const s = Math.cbrt((g / count) / 60) * 1.0, Rr = 8.5 * s, ang = 1.45; const pts = []; for (let k = 0; k <= 12; k++) { const a = -ang / 2 + ang * k / 12; pts.push(new T.Vector3(Math.sin(a) * Rr, 1.7 * s + Math.cos(a * 2) * .3, Rr - Math.cos(a) * Rr)); }
        const curve = new T.CatmullRomCurve3(pts), seg = 48, rad = 10, geo = new T.TubeGeometry(curve, seg, 1.75 * s, rad, false); const p = geo.attributes.position;
        for (let v = 0; v < p.count; v++) { const ii = Math.floor(v / (rad + 1)), t = ii / seg, c = curve.getPointAt(Math.min(t, 1)); const k = .25 + .75 * Math.pow(Math.sin(Math.PI * t), .55); p.setXYZ(v, c.x + (p.getX(v) - c.x) * k, c.y + (p.getY(v) - c.y) * k, c.z + (p.getZ(v) - c.z) * k); } geo.computeVertexNormals();
        const o = add(mesh(geo, mat(f.col, .45))); o.position.set(0, 0, i * 4.2);
        [0, 1].forEach(e => { const tip = add(mesh(new T.SphereGeometry(.45 * s, 8, 6), mat("#4a3a22", .8))); const c = curve.getPointAt(e); tip.position.set(c.x, c.y, c.z + i * 4.2); }); } break;
    case "maca": case "laranja": for (let i = 0; i < count; i++) { const s = Math.cbrt((g / count) / (A === "maca" ? 120 : 150)); let o;
        if (A === "maca") { o = add(mesh(lathe([[0, .25], [1.6, .2], [2.9, 1.1], [3.3, 2.7], [3.0, 4.3], [1.8, 5.0], [.6, 4.6], [0, 4.3]], 40), mat(f.col, .35))); const st = add(mesh(new T.CylinderGeometry(.1, .14, 1.4, 6), mat("#5b3a1e", .8))); st.position.set(i * 7.4, 4.9 * s, 0); st.rotation.z = .3; st.scale.setScalar(s); }
        else { o = add(mesh(bump(new T.SphereGeometry(3.7, 40, 28), .05, 1, 3), new T.MeshStandardMaterial({ map: speckTex("laranja", f.col, ["#d9771d", "#ffc069"], 2400, 1.4), roughness: .55 }))); o.position.y = 3.6; }
        o.scale.multiplyScalar(s); o.position.x = i * 7.4; } break;
    case "morango": { const n = clamp(Math.round(g / f.u), 1, 12); const geo = lathe([[0, 0], [.7, .5], [1.3, 1.6], [1.4, 2.6], [1, 3.2], [0, 3.3]], 20); const leaf = mat("#3f7d33", .6);
      for (let i = 0; i < n; i++) { const o = new T.Group(); o.add(mesh(geo, new T.MeshStandardMaterial({ map: speckTex("morango", f.col, ["#f4d27a"], 500, 1.4), roughness: .35 }))); const c = mesh(new T.ConeGeometry(1.3, .5, 8), leaf); c.position.y = 3.35; o.add(c);
        o.rotation.z = Math.PI / 2 + (R() - .5) * .4; o.rotation.y = R() * 6.28; const a = R() * 6.28, d = Math.sqrt(R()) * Math.sqrt(n) * 1.5; o.position.set(Math.cos(a) * d, 1.35, Math.sin(a) * d); add(o); } break; }
    case "uva": { const n = clamp(Math.round(g / f.u), 1, 30); const geo = new T.SphereGeometry(1, 20, 14); for (let i = 0; i < n; i++) { const o = add(mesh(geo, mat(shadeHex(f.col, (R() - .5) * .2), .25))); o.scale.set(1.2, 1.1, 1.4); const a = R() * 6.28, d = Math.sqrt(R()) * Math.sqrt(n) * 1.3; o.position.set(Math.cos(a) * d, 1.1 + (i > 14 ? 1.8 : 0), Math.sin(a) * d); o.rotation.y = R() * 3; } break; }
    case "mamao": case "manga": for (let i = 0; i < count; i++) { const per = g / count, s = Math.cbrt(per / (A === "mamao" ? 90 : 120)); const L = (A === "mamao" ? 11 : 9.5) * s, W = (A === "mamao" ? 3.6 : 6.2) * s, H = (A === "mamao" ? 2.4 : 3) * s;
        const sh = new T.Shape(); sh.moveTo(-L / 2, 0); sh.quadraticCurveTo(0, -W * (A === "mamao" ? .9 : 1.05), L / 2, 0); sh.quadraticCurveTo(0, W * (A === "mamao" ? .25 : 1.05), -L / 2, 0);
        const geo = new T.ExtrudeGeometry(sh, { depth: H * .6, bevelEnabled: true, bevelThickness: H * .2, bevelSize: .4, bevelSegments: 3, curveSegments: 20 }); geo.rotateX(-Math.PI / 2);
        const o = add(mesh(geo, [mat(f.col, .35), mat(A === "mamao" ? "#e6a23b" : "#8fae3c", .45)])); o.position.set(0, H * .25, i * W * 1.4);
        if (A === "mamao") { add(instanced(new T.SphereGeometry(.22, 8, 6), mat("#1b1411", .3), 14, k => ({ p: [(R() - .5) * L * .5, H * .85, i * W * 1.4 - W * .18 + (R() - .5) * .5], r: [0, 0, 0], s: [1, .7, 1] }))); } } break;
    case "melancia": for (let i = 0; i < count; i++) { const per = g / count, t = 2.6, r = Math.sqrt(per / (t * Math.PI / 6 * .98)); const sh = new T.Shape(); sh.moveTo(0, 0); sh.absarc(0, 0, r, Math.PI / 2 - Math.PI / 6, Math.PI / 2 + Math.PI / 6, false); sh.lineTo(0, 0);
        const geo = new T.ExtrudeGeometry(sh, { depth: t, bevelEnabled: true, bevelThickness: .2, bevelSize: .2, bevelSegments: 2, curveSegments: 24 }); geo.rotateX(-Math.PI / 2); const tex = sliceTex("melancia"); tex.wrapS = tex.wrapT = T.RepeatWrapping; tex.repeat.set(1 / r, 1 / r);
        const o = add(mesh(geo, [new T.MeshStandardMaterial({ map: tex, roughness: .35 }), mat("#3d8a3a", .45)])); o.position.set(0, .2, r * .55 + i * 3); } break;
    case "abacaxi": for (let i = 0; i < count; i++) { const per = g / count, t = 1.5, r = Math.sqrt(per / (Math.PI * t) + .64); const sh = new T.Shape(); sh.absarc(0, 0, r, 0, Math.PI * 2, false); const hole = new T.Path(); hole.absarc(0, 0, .8, 0, Math.PI * 2, true); sh.holes.push(hole);
        const geo = new T.ExtrudeGeometry(sh, { depth: t, bevelEnabled: false, curveSegments: 32 }); geo.rotateX(-Math.PI / 2); const tex = sliceTex("abacaxi"); tex.repeat.set(1 / (2 * r), 1 / (2 * r)); tex.offset.set(.5, .5); tex.wrapS = tex.wrapT = T.RepeatWrapping;
        const o = add(mesh(geo, [new T.MeshStandardMaterial({ map: tex, roughness: .4 }), mat("#b88a2c", .6)])); o.position.set(i * 1.5, i * (t + .1), i * 1.2); } break;
    case "po": { const o = add(mesh(halfEllipsoid(1.6, .9, 1.6, 20), mat(f.col, .9))); break; }
    default: { const mo = moundFromVolume(V, .4); add(mesh(halfEllipsoid(mo.a, mo.h, mo.b), mat(f.col, .5))); }
  }
  if (ghostScale !== 1) grp.scale.setScalar(ghostScale);
  return grp;
}
function leafTex(kind, col) {
  const k = "leaf" + kind + col;
  return G3.tex[k] || (G3.tex[k] = canvasTex(256, 256, (x, w, h) => {
    const R = rng(k); x.clearRect(0, 0, w, h); x.fillStyle = col; x.beginPath();
    if (kind === "rucula") { x.moveTo(8, h / 2); for (let i = 0; i <= 10; i++) { const t = i / 10, X = 8 + t * (w - 16), lob = Math.sin(t * Math.PI * 4) * 14 + 40 * Math.sin(Math.PI * t); x.lineTo(X, h / 2 - lob - 20 * Math.sin(Math.PI * t)); } for (let i = 10; i >= 0; i--) { const t = i / 10, X = 8 + t * (w - 16), lob = Math.sin(t * Math.PI * 4 + 1) * 14 + 40 * Math.sin(Math.PI * t); x.lineTo(X, h / 2 + lob + 20 * Math.sin(Math.PI * t)); } }
    else { for (let i = 0; i <= 60; i++) { const a = i / 60 * Math.PI * 2, r = (w / 2 - 10) * (.86 + Math.sin(a * 9) * .05 + R() * .07); x.lineTo(w / 2 + Math.cos(a) * r, h / 2 + Math.sin(a) * r * .9); } }
    x.closePath(); x.fill();
    const gr = x.createRadialGradient(w / 2, h / 2, 10, w / 2, h / 2, w / 2); gr.addColorStop(0, "rgba(240,255,210,.55)"); gr.addColorStop(1, "rgba(30,70,20,.25)"); x.globalCompositeOperation = "source-atop"; x.fillStyle = gr; x.fillRect(0, 0, w, h);
    x.strokeStyle = "rgba(235,250,215,.75)"; x.lineWidth = 5; x.beginPath(); x.moveTo(12, h / 2); x.lineTo(w - 20, h / 2); x.stroke(); x.lineWidth = 1.5;
    for (let i = 1; i < 8; i++) { const X = 12 + i * (w - 30) / 8; x.beginPath(); x.moveTo(X, h / 2); x.lineTo(X + 30, h / 2 - 70); x.moveTo(X, h / 2); x.lineTo(X + 30, h / 2 + 70); x.stroke(); }
    x.globalCompositeOperation = "source-over";
  }));
}
/* ---------- um lugar à mesa (jogo americano 56 x 38 cm) ---------- */
const SLOTS = { L1: [-21.5, -8], L2: [-21.5, 9.5], R1: [21.5, -8], R2: [21.5, 9.5], T1: [-9, -15], T2: [9, -15] };
function buildSetting(m, ghostFid) {
  const T = G3.T, root = new T.Group();
  const sh = new T.Shape(); const W = 56, H = 38, r = 3; sh.moveTo(-W / 2 + r, -H / 2); sh.lineTo(W / 2 - r, -H / 2); sh.quadraticCurveTo(W / 2, -H / 2, W / 2, -H / 2 + r); sh.lineTo(W / 2, H / 2 - r); sh.quadraticCurveTo(W / 2, H / 2, W / 2 - r, H / 2); sh.lineTo(-W / 2 + r, H / 2); sh.quadraticCurveTo(-W / 2, H / 2, -W / 2, H / 2 - r); sh.lineTo(-W / 2, -H / 2 + r); sh.quadraticCurveTo(-W / 2, -H / 2, -W / 2 + r, -H / 2);
  const lt = linenTex(); lt.repeat.set(1 / 30, 1 / 30);
  const matGeo = new T.ExtrudeGeometry(sh, { depth: .12, bevelEnabled: false }); matGeo.rotateX(-Math.PI / 2);
  const pm = mesh(matGeo, [new T.MeshStandardMaterial({ map: lt, roughness: .95 }), mat("#cdbfa9", .9)], false); root.add(pm);
  const steel = mat("#dfe2e4", .3, { metalness: .35 }); const fork = new T.Group(); fork.add(mesh(new T.BoxGeometry(.55, .12, 12).translate(0, .2, 3), steel)); fork.add(mesh(new T.BoxGeometry(1.9, .12, 1.6).translate(0, .2, -3.6), steel)); for (let k = 0; k < 4; k++) fork.add(mesh(new T.BoxGeometry(.22, .12, 3.4).translate(-.75 + k * .5, .2, -6), steel)); fork.position.x = -15.6; const knife = new T.Group(); knife.add(mesh(new T.BoxGeometry(.7, .2, 9).translate(0, .25, 6), steel)); knife.add(mesh(new T.BoxGeometry(1.4, .08, 10).translate(-.2, .18, -3.6), steel)); knife.position.x = 15.6;
  const items = m.items.map(i => ({ ...i })); if (ghostFid && BYID[ghostFid.fid]) items.push({ key: "ghost", fid: ghostFid.fid, g: ghostFid.g, ghost: true });
  const groups = { prato: [], cumbuca: [], tigela: [], pires: [], mesa: [] }, singles = [];
  items.forEach(i => { const f = BYID[i.fid]; if (!f) return; if (groups[f.v]) groups[f.v].push(i); else singles.push(i); });
  const center = groups.prato.length ? "prato" : groups.tigela.length ? "tigela" : groups.pires.length ? "pires" : groups.cumbuca.length ? "cumbuca" : null;
  const free = Object.keys(SLOTS); const take = pref => { const k = pref.find(p => free.includes(p)) || free[0]; if (!k) return null; free.splice(free.indexOf(k), 1); return SLOTS[k]; };
  const tag = (o, i) => { o.userData.key = i.key; if (i.ghost) ghostify(o); if (i.key === S.justAdded && !reducedMotion()) G3.pops.push({ o, t0: performance.now() }); return o; };
  const at = (o, x, y, z) => (o.position.set(x, y, z), o);
  const PC = [0, 2];
  if (center === "prato") {
    root.add(at(makePlate(13), PC[0], .12, PC[1])); root.add(fork, knife);
    const base = .12 + .64; const plate = groups.prato; const hasVeg = plate.some(i => BYID[i.fid].role === "veg"); const solo = plate.filter(i => BYID[i.fid].role !== "gord").length === 1;
    const REG = hasVeg ? { veg: [[0, -4.6], [4.6, -3.2], [-4.6, -3.2], [1.5, -6.5]], carb: [[-4.4, 4.2], [-6.4, 1.2]], prot: [[4.4, 4.2], [6.4, 1.2]], outro: [[0, 1]] } : { carb: [[-4.2, 0], [-4.5, 4.5]], prot: [[4.2, 0], [4.5, 4.5]], veg: [[0, -5]], outro: [[0, 0]] };
    const used = {};
    plate.forEach(i => { const f = BYID[i.fid], R = rng(i.key + i.fid);
      const o = foodObj(f, grams(i), R); let x = 0, z = 0;
      if (f.role !== "gord" && !solo) { const role = REG[f.role] ? f.role : "outro", n = used[role] = (used[role] || 0); used[role]++; [x, z] = REG[role][n % REG[role].length]; if (n >= REG[role].length) { x += (R() - .5) * 3; z += (R() - .5) * 3; } }
      o.rotation.y += f.a === "file" ? -.5 : 0; root.add(tag(at(o, PC[0] + x, base + (f.role === "veg" && f.a !== "folhas" ? .5 : 0), PC[1] + z), i)); });
  } else if (center === "tigela" || center === "cumbuca") { const b = makeBowl(center === "tigela" ? "tigela" : "cumbuca"); b.scale.setScalar(center === "tigela" ? 1.25 : 1.5); root.add(at(b, PC[0], .12, PC[1])); fillBowl(root, b, groups[center], tag, PC[0], PC[1]); groups[center] = [];
  } else if (center === "pires") { root.add(at(makePlate(10), PC[0], .12, PC[1])); groups.pires.forEach((i, n) => root.add(tag(at(foodObj(BYID[i.fid], grams(i), rng(i.key)), PC[0] + (n - (groups.pires.length - 1) / 2) * 6, .12 + .62, PC[1] + (n % 2) * 2), i))); groups.pires = [];
  } else if (!singles.length && !groups.mesa.length) { const ghostP = new T.Mesh(plateGeo(13), mat("#ffffff", .3, { transparent: true, opacity: .35 })); ghostP.position.set(PC[0], .12, PC[1]); root.add(ghostP); root.add(fork, knife); }
  if (groups.cumbuca.length) { const p = take(["L1", "T1"]); const b = makeBowl("cumbuca"); root.add(at(b, p[0], .12, p[1])); fillBowl(root, b, groups.cumbuca, tag, p[0], p[1]); }
  if (groups.tigela.length) { const p = take(["L1", "L2", "T1"]); const b = makeBowl("tigela"); b.scale.setScalar(.9); root.add(at(b, p[0], .12, p[1])); fillBowl(root, b, groups.tigela, tag, p[0], p[1]); }
  if (groups.pires.length) { const p = take(["L2", "L1", "R2"]); root.add(at(makePlate(9), p[0], .12, p[1])); groups.pires.forEach((i, n) => root.add(tag(at(foodObj(BYID[i.fid], grams(i), rng(i.key), .62), p[0] + (n - (groups.pires.length - 1) / 2) * 3.2, .12 + .55 + n * .05, p[1] + (n % 2) * 1.5), i))); }
  singles.forEach(i => { const f = BYID[i.fid];
    if (f.v === "potinho") { const p = take(["T1", "T2", "R2", "L2"]); if (!p) return; const b = makeBowl("potinho"); root.add(at(b, p[0], .12, p[1])); fillBowl(root, b, [i], tag, p[0], p[1]); }
    else { const p = take(["R1", "T2", "R2"]); if (!p) return; root.add(tag(at(makeDrink(f, grams(i)), p[0], .12, p[1]), i)); } });
  if (groups.mesa.length) { const p = take(["R2", "T2", "L2", "R1"]); if (p) groups.mesa.forEach((i, n) => { const o = foodObj(BYID[i.fid], grams(i), rng(i.key)); o.rotation.y = -.4; root.add(tag(at(o, p[0] + (n % 2 ? 2 : -3), .12, p[1] + (n - (groups.mesa.length - 1) / 2) * 5.5), i)); }); }
  return root;
}
function fillBowl(root, bowl, list, tag, x, z) {
  const T = G3.T, sc = bowl.scale.x, sp = bowl.userData.spec;
  const BASE = ["cremoso", "po", "feijao"]; const base = list.filter(i => BASE.includes(BYID[i.fid].a)), tops = list.filter(i => !BASE.includes(BYID[i.fid].a));
  const baseVol = base.reduce((s, i) => s + grams(i) / (BYID[i.fid].d || 1), 0) / (sc ** 3);
  let fl = bowl.userData.fill(Math.max(baseVol, 1));
  if (base.length) { const f = BYID[base[0].fid]; const surf = mesh(new T.CircleGeometry(fl.r, 40), mat(f.col, f.id === "acai" ? .35 : f.id === "mel" ? .1 : .4), false); surf.rotation.x = -Math.PI / 2; surf.scale.setScalar(sc); surf.position.set(x, .12 + fl.y * sc, z); root.add(tag(surf, base[0]));
    if (f.a === "feijao") { const R = rng(base[0].key), y = .12 + fl.y * sc + .08, rr = fl.r * sc * .92; const N = clamp(Math.round(rr * rr * 3.2), 20, 260);
      root.add(tag(instanced(new T.SphereGeometry(1, 10, 8), mat(f.col, .45), N, () => { const a = R() * 6.28, d = Math.sqrt(R()) * rr; return { p: [x + Math.cos(a) * d, y + R() * .25, z + Math.sin(a) * d], r: [R() * .5, R() * 3, R() * .5], s: [.62, .3, .4], c: shadeHex(f.col, (R() - .5) * .35) }; }), base[0])); surf.material = mat(shadeHex(f.col, -.35), .25); }
    if (f.id === "pamend" || f.id === "iogg") { const sw = mesh(new T.TorusGeometry(fl.r * .45, .12, 6, 40), mat(shadeHex(f.col, -.08), .4), false); sw.rotation.x = -Math.PI / 2; sw.scale.setScalar(sc); sw.position.set(x, .12 + fl.y * sc + .05, z); root.add(sw); }
    base.slice(1).forEach(i => root.add(tag(new T.Group(), i))); }
  else if (tops.length) { const v = tops.reduce((s, i) => s + grams(i) / (BYID[i.fid].d || .5), 0) / (sc ** 3) * .55; fl = bowl.userData.fill(Math.max(v, 1)); }
  else fl = { y: .8, r: sp.rb };
  tops.forEach((i, n) => { const f = BYID[i.fid], R = rng(i.key), g = grams(i), y = .12 + fl.y * sc + .02, rr = fl.r * sc * .88;
    if (f.a === "granular" || f.a === "chia") { const chia = f.a === "chia"; const N = chia ? clamp(Math.round(g * 60), 40, 700) : clamp(Math.round(g * (f.id === "aveia" ? 9 : 4)), 20, 320);
      const geo = chia ? new T.SphereGeometry(.09, 5, 4) : f.id === "aveia" ? new T.CylinderGeometry(.42, .42, .07, 7) : bump(new T.IcosahedronGeometry(.5, 0), .2, 3);
      const cx = tops.length > 1 && !chia ? Math.cos(n * 2.3) * rr * .35 : 0, cz = tops.length > 1 && !chia ? Math.sin(n * 2.3) * rr * .35 : 0, spread = chia ? rr * .8 : rr * (tops.length > 1 ? .55 : .85);
      root.add(tag(instanced(geo, mat(f.col, .8), N, () => { const a = R() * 6.28, d = Math.sqrt(R()) * spread; return { p: [x + cx + Math.cos(a) * d, y + R() * .5, z + cz + Math.sin(a) * d], r: [R() * .6, R() * 3, R() * .6], s: [1, 1, 1], c: shadeHex(f.col, (R() - .5) * .3) }; }), i)); }
    else { const o = foodObj(f, g, R, .7); o.position.set(x + Math.cos(n * 2) * rr * .3, y, z + Math.sin(n * 2) * rr * .3); root.add(tag(o, i)); } });
}
function ghostify(o) { o.traverse(c => { if (c.material) { const mm = Array.isArray(c.material) ? c.material : [c.material]; const cl = mm.map(x => { const k = x.clone(); k.transparent = true; k.opacity = .45; k.depthWrite = false; return k; }); c.material = Array.isArray(c.material) ? cl : cl[0]; c.castShadow = false; } }); }
function disposeTree(o) { o.traverse(c => { if (c.geometry) c.geometry.dispose(); if (c.material) (Array.isArray(c.material) ? c.material : [c.material]).forEach(m => { if (!Object.values(G3.mats).includes(m)) m.dispose(); }); }); }
/* ---------- mesa comprida ---------- */
function tableLayout() {
  const n = S.meals.length, front = Math.ceil(n / 2), sp = 66, pos = {};
  S.meals.forEach((m, i) => { const isF = i < front, k = isF ? i : n - 1 - i, cnt = isF ? front : n - front; const x = (k - (cnt - 1) / 2) * sp; pos[m.id] = isF ? { x, z: 30, rot: 0 } : { x, z: -30, rot: Math.PI }; });
  return { pos, w: Math.max(front * sp + 24, 150), d: 126 };
}
function buildTable() {
  const T = G3.T; if (G3.table) { G3.scene.remove(G3.table); disposeTree(G3.table); }
  const L = tableLayout(), wt = woodTex(); wt.repeat.set(L.w / 160, L.d / 160);
  const top = mesh(new T.BoxGeometry(L.w, 4, L.d), [mat("#5a3a26", .6), mat("#5a3a26", .6), new T.MeshStandardMaterial({ map: wt, roughness: .55 }), mat("#4a2e1d", .7), mat("#5a3a26", .6), mat("#5a3a26", .6)], false);
  top.position.y = -2; top.receiveShadow = true; G3.table = top; G3.scene.add(top); G3.tableSize = L;
}
function update3D() {
  if (!G3.ok) return;
  const L = tableLayout(); if (!G3.tableSize || L.w !== G3.tableSize.w) buildTable();
  const ids = new Set(S.meals.map(m => m.id));
  for (const [id, s] of G3.settings) if (!ids.has(id)) { G3.scene.remove(s.obj); disposeTree(s.obj); G3.settings.delete(id); }
  S.meals.forEach(m => {
    const ghost = m.id === S.active && S.ghost ? S.ghost : null;
    const sig = JSON.stringify(m.items.map(i => [i.key, i.fid, i.g])) + JSON.stringify(ghost) + (m.items.some(i => i.key === S.justAdded) ? S.justAdded : "");
    let s = G3.settings.get(m.id);
    if (!s || s.sig !== sig) { if (s) { G3.scene.remove(s.obj); disposeTree(s.obj); } const obj = buildSetting(m, ghost); obj.userData.meal = m.id; G3.scene.add(obj); s = { obj, sig }; G3.settings.set(m.id, s); }
    const p = L.pos[m.id]; s.obj.position.set(p.x, 0, p.z); s.obj.rotation.y = p.rot;
  });
  aimCamera(); G3.dirty = true; kick();
}
function aimCamera(resetUser) {
  if (resetUser) G3.user = { az: 0, el: 0, zoom: 1 };
  const L = tableLayout(), cam = G3.camera, asp = Math.max(.5, G3.size[0] / Math.max(1, G3.size[1]));
  const vf = cam.fov * Math.PI / 180, hf = 2 * Math.atan(Math.tan(vf / 2) * asp);
  let w;
  if (S.view === "day") { w = { tx: 0, ty: 0, tz: 0, az: 0, el: S.cam === "top" ? 1.55 : 1.0, dist: Math.max((L.w + 10) / 2 / Math.tan(hf / 2), (L.d + 10) / 2 / Math.tan(vf / 2)) * 1.02 };
  } else { const p = L.pos[activeMeal().id], c = Math.cos(p.rot), s = Math.sin(p.rot); const fab = G3.host === "fab", fitW = (fab ? 34 : asp < 1.3 ? 50 : 58) / 2 / Math.tan(hf / 2), fitH = (fab ? 26 : 38) / 2 / Math.tan(vf / 2);
    w = { tx: p.x, ty: 2, tz: p.z + 2 * c, az: p.rot, el: S.cam === "top" ? 1.55 : .9, dist: Math.max(fitW, fitH) * (S.cam === "top" ? 1 : 1.12) }; void s; }
  w.az += G3.user.az; w.el = clamp(w.el + G3.user.el, .32, 1.55); w.dist *= G3.user.zoom;
  G3.want = w; G3.dirty = true; kick();
}
function kick() { if (G3.ok && !G3.raf) G3.raf = requestAnimationFrame(loop); }
function loop() {
  G3.raf = 0;
  if (!G3.ok || !G3.want || !G3.wrap.isConnected) return;
  const c = G3.cur, w = G3.want; let moving = false;
  const now = performance.now(), dt = Math.min(.1, (now - (G3.lastT || now)) / 1000); G3.lastT = now; const kf = reducedMotion() ? 1 : 1 - Math.exp(-dt * 7);
  for (const k of ["tx", "ty", "tz", "el", "dist"]) { const d = w[k] - c[k]; if (Math.abs(d) > .002) { c[k] += d * kf; moving = true; } else c[k] = w[k]; }
  let da = w.az - c.az; while (da > Math.PI) da -= 2 * Math.PI; while (da < -Math.PI) da += 2 * Math.PI; if (Math.abs(da) > .001) { c.az += da * kf; moving = true; } else c.az = w.az;
  G3.pops = G3.pops.filter(p => { const t = clamp((now - p.t0) / 550, 0, 1), e = t === 1 ? 1 : 1 - Math.pow(2, -9 * t) * Math.cos(t * 9); p.o.scale.setScalar(Math.max(.01, e) * (p.base || 1)); if (!p.base) p.base = 1; return t < 1; });
  if (G3.pops.length) moving = true;
  if (!moving && !G3.dirty) return;
  const cam = G3.camera, ce = Math.cos(c.el);
  cam.position.set(c.tx + c.dist * Math.sin(c.az) * ce, c.ty + c.dist * Math.sin(c.el), c.tz + c.dist * Math.cos(c.az) * ce);
  cam.lookAt(c.tx, c.ty, c.tz);
  G3.sun.position.set(c.tx - 40, 95, c.tz + 45); G3.sun.target.position.set(c.tx, 0, c.tz); G3.sun.target.updateMatrixWorld();
  if (G3.scene.fog) { G3.scene.fog.near = c.dist * (S.view === "day" ? 1.4 : .95); G3.scene.fog.far = c.dist * (S.view === "day" ? 3 : 2.1); }
  G3.renderer.render(G3.scene, cam);
  placeLabels();
  G3.dirty = false;
  if (moving) kick();
}
function placeLabels() {
  if (G3.host === "fab") { G3.lbls.innerHTML = ""; return; }
  const L = tableLayout(), v = new G3.T.Vector3(), [W, H] = G3.size; let html = "";
  S.meals.forEach(m => { if (S.view === "meal" && m.id === S.active) return; const p = L.pos[m.id]; v.set(p.x, 3, p.z - 22 * Math.cos(p.rot)); v.project(G3.camera); if (v.z > 1) return;
    const x = (v.x + 1) / 2 * W, y = (1 - v.y) / 2 * H; if (x < 30 || x > W - 30 || y < 14 || y > H - 14) return;
    const kc = Math.round(m.items.reduce((a, i) => a + (i.kcal || 0), 0)); html += `<button type="button" class="pill" data-act="pickmeal" data-m="${m.id}" style="left:${x.toFixed(0)}px;top:${y.toFixed(0)}px">${esc(m.name)}<span>${S.view === "day" ? kc + " kcal" : esc(m.time)}</span></button>`; });
  if (html !== G3.lastL) { G3.lbls.innerHTML = html; G3.lastL = html; }
}
function bindCanvas() {
  const el = G3.renderer.domElement; let drag = null;
  el.addEventListener("pointerdown", e => { if (G3.host === "fab") return; drag = { x: e.clientX, y: e.clientY, az: G3.user.az, el: G3.user.el, moved: false }; el.setPointerCapture(e.pointerId); G3.hint.hidden = true; });
  el.addEventListener("pointermove", e => { if (!drag) return; const dx = e.clientX - drag.x, dy = e.clientY - drag.y; if (Math.abs(dx) + Math.abs(dy) > 4) drag.moved = true; G3.user.az = clamp(drag.az - dx * .006, -1.3, 1.3); G3.user.el = clamp(drag.el + dy * .005, -.6, .7); aimCamera(); });
  el.addEventListener("pointerup", e => { if (drag && !drag.moved) pickAt(e); drag = null; });
  el.addEventListener("wheel", e => { if (G3.host === "fab") return; e.preventDefault(); G3.user.zoom = clamp(G3.user.zoom * (1 + e.deltaY * .001), .45, 1.8); aimCamera(); }, { passive: false });
  let pinch = null;
  el.addEventListener("touchstart", e => { if (e.touches.length === 2) pinch = { d: Math.hypot(e.touches[0].clientX - e.touches[1].clientX, e.touches[0].clientY - e.touches[1].clientY), z: G3.user.zoom }; }, { passive: true });
  el.addEventListener("touchmove", e => { if (pinch && e.touches.length === 2) { const d = Math.hypot(e.touches[0].clientX - e.touches[1].clientX, e.touches[0].clientY - e.touches[1].clientY); G3.user.zoom = clamp(pinch.z * pinch.d / d, .45, 1.8); aimCamera(); } }, { passive: true });
  el.addEventListener("touchend", () => pinch = null);
  new ResizeObserver(() => resize3D()).observe(G3.wrap);
}
function pickAt(e) {
  const T = G3.T, r = G3.renderer.domElement.getBoundingClientRect(), v = new T.Vector2((e.clientX - r.left) / r.width * 2 - 1, -(e.clientY - r.top) / r.height * 2 + 1), rc = new T.Raycaster(); rc.setFromCamera(v, G3.camera);
  const hits = rc.intersectObjects([...G3.settings.values()].map(s => s.obj), true); if (!hits.length) return;
  let o = hits[0].object; while (o && !o.userData.meal) o = o.parent; if (o && o.userData.meal !== S.active) pickMeal(o.userData.meal);
}
function resize3D() { if (!G3.ok) return; const w = G3.wrap.clientWidth, h = G3.wrap.clientHeight; if (!w || !h) return; G3.size = [w, h]; G3.renderer.setSize(w, h, false); G3.camera.aspect = w / h; G3.camera.updateProjectionMatrix(); aimCamera(); }
function mount3D(host, kind) {
  if (!host) return;
  if (!G3.ok) { if (!host.querySelector(".fail")) host.innerHTML = `<div class="c3"><div class="fail">Seu navegador não mostra a mesa 3D (sem WebGL). A dieta funciona igual.</div></div>`; return; }
  if (G3.wrap.parentElement !== host) host.appendChild(G3.wrap);
  G3.host = kind; G3.lastL = null; if (kind === "fab" && S.view !== "meal") S.view = "meal"; requestAnimationFrame(resize3D);
}
function setRoomColor() { if (!G3.ok) return; const c = getComputedStyle(document.documentElement).getPropertyValue("--bg").trim() || "#262120"; G3.scene.background = new G3.T.Color(c); G3.scene.fog = new G3.T.Fog(c, 80, 200); G3.dirty = true; kick(); }

/* ======================= EDITOR ======================= */

function loadThree() {
  if (window.THREE) return Promise.resolve(true);
  if (!G3.loading) G3.loading = new Promise(resolve => {
    const sc = document.createElement("script"); sc.src = THREE_URL; sc.async = true;
    sc.onload = () => resolve(true); sc.onerror = () => resolve(false);
    document.head.appendChild(sc);
  });
  return G3.loading;
}

new MutationObserver(() => setRoomColor()).observe(document.documentElement, { attributes: true, attributeFilter: ["data-theme"] });

async function mount(host, kind) {
  if (await loadThree()) init3D(); else G3.failed = true;
  mount3D(host, kind);
  if (!G3.ok) return false;
  G3.lbls.onclick = e => { const b = e.target.closest("[data-m]"); if (b) pickMeal(b.dataset.m); };
  if (S.meals.length) update3D();
  return true;
}

// Painel lateral no computador, miniatura no celular: vale o que estiver visível. Ao cruzar
// o breakpoint, a mesa muda de lugar sozinha.
let placed = null;
const visible = el => !!el && el.getClientRects().length > 0;
matchMedia("(min-width: 1000px)").addEventListener("change", () => { if (placed) window.clutchMesa.place(...placed); });

window.clutchMesa = {
  // sheet: folha aberta no celular (vence os outros); side: painel; fab: miniatura sem toque.
  place(sheet, side, fab, ref) {
    if (ref) dotnet = ref;
    placed = [sheet, side, fab];
    if (sheet) return mount(sheet, "sheet");
    if (visible(side)) return mount(side, "side");
    if (visible(fab)) return mount(fab, "fab");
    return Promise.resolve(false);
  },
  // state: { meals: [{ id, name, time, items: [{ key, fid, g, kcal }] }], foods, active, view, cam, ghost: { fid, g }, justAdded }
  update(state) {
    for (const x of state.foods || []) BYID[x.id] = toFood(x);
    S.meals = (state.meals || []).map(m => ({ ...m, items: m.items.filter(i => BYID[i.fid] && i.g > 0) }));
    const moved = state.active !== S.active || state.view !== S.view || state.cam !== S.cam;
    S.active = state.active || (S.meals[0] && S.meals[0].id) || null;
    S.view = state.view || "meal"; S.cam = state.cam || "3d";
    S.ghost = state.ghost || null; S.justAdded = state.justAdded || null;
    if (!G3.ok || !S.meals.length) return;
    if (moved) G3.user = { az: 0, el: 0, zoom: 1 };
    update3D();
  },
  unmount(host) {
    if (G3.wrap && host && G3.wrap.parentElement === host) G3.wrap.remove();
  }
};
})();
