// Drawing for buses, the trolley and their stops: instanced Greenlink buses (white with a route-coloured stripe), the trolley, blue stop signs with a route-coloured plate,
// and a nearby stop's text label (a canvas sprite from a small pool). Forward of the models is local +X (kit convention for vehicles).
import * as THREE from 'three';
import { trolleyGeom, PAL } from '../kit.js';
import { kitMaterial } from '../materials.js';
import { box, rbox, cyl, merge } from './geo.js';

export function busModel() {
  const L = [
    rbox(11.6, 2.2, 2.5, 0.32, '#f3f1e8', { y: 1.5, seg: 3 }),                                   // body
    rbox(11.62, 0.55, 2.52, 0.08, '#fff', { y: 0.86, mask: 1 }),                                 // route-coloured stripe (tinted)
    rbox(11.0, 0.95, 2.53, 0.1, PAL.glass, { y: 2.05, x: 0.15 }),                                // window band
    rbox(11.3, 0.22, 2.4, 0.1, '#d9d6c6', { y: 2.72 }),                                          // roof pod
    box(0.05, 0.42, 1.7, '#22303a', { x: 5.79, y: 2.7 }),                                        // destination sign (front)
    box(0.06, 0.16, 0.34, '#fff4c8', { x: 5.8, y: 0.95, z: 0.8 }), box(0.06, 0.16, 0.34, '#fff4c8', { x: 5.8, y: 0.95, z: -0.8 }),
    box(0.06, 0.16, 0.34, '#c23a34', { x: -5.8, y: 0.95, z: 0.8 }), box(0.06, 0.16, 0.34, '#c23a34', { x: -5.8, y: 0.95, z: -0.8 }),
    box(0.06, 1.6, 0.9, '#3d4a52', { x: 4.4, y: 1.5, z: 1.255 }),                                // front door (curb side = +Z of the model)
  ];
  for (const x of [-3.7, 3.6]) for (const sz of [-1, 1]) L.push(cyl(0.5, 0.5, 0.32, PAL.tyre, { x, y: 0.5, z: sz * 1.12, rx: Math.PI / 2, seg: 12 }));
  return merge(L);
}
function stopModel() {
  return merge([cyl(0.045, 0.045, 2.3, '#61727b', { y: 1.15, seg: 6 }), rbox(0.6, 0.72, 0.05, 0.03, '#235477', { y: 2.15 }), box(0.5, 0.18, 0.06, '#fff', { y: 2.36, mask: 1 }),
    box(0.44, 0.06, 0.06, '#e9e7dc', { y: 2.05 }), box(0.44, 0.06, 0.06, '#e9e7dc', { y: 1.93 })]);
}

export class TransitView {
  constructor(scene, transit, hf) {
    this.scene = scene; this.T = transit; this.hf = hf;
    const buses = transit.vehicles.filter(v => v.kind === 'bus'), trolleys = transit.vehicles.filter(v => v.kind === 'trolley');
    this.buses = buses; this.trolleys = trolleys;
    const mat = kitMaterial();
    const mk = (geo, n) => { const m = new THREE.InstancedMesh(geo, mat, Math.max(1, n)); m.instanceColor = new THREE.InstancedBufferAttribute(new Float32Array(Math.max(1, n) * 3).fill(1), 3); m.instanceMatrix.setUsage(THREE.DynamicDrawUsage); m.frustumCulled = false; m.castShadow = true; m.count = n; scene.add(m); return m; };
    this.busMesh = mk(busModel(), buses.length); this.trolleyMesh = mk(trolleyGeom(), trolleys.length);
    buses.forEach((v, i) => { const c = new THREE.Color(v.color || '#2a7f62'); this.busMesh.setColorAt(i, c); });
    trolleys.forEach((v, i) => this.trolleyMesh.setColorAt(i, new THREE.Color('#fff')));
    // stop signs
    const stops = transit.stops, n = stops.length;
    this.signs = mk(stopModel(), n); this.signs.castShadow = false;
    const m4 = new THREE.Matrix4();
    stops.forEach((s, i) => {
      const rx = -s.fz, rz = s.fx, x = s.x + rx * 0.4, z = s.z + rz * 0.4;   // just off the kerb, plate along the street
      m4.set(s.fx, 0, rx, x, 0, 1, 0, hf.at(x, z), s.fz, 0, rz, z, 0, 0, 0, 1);
      this.signs.setMatrixAt(i, m4);
      const v = s.v; this.signs.setColorAt(i, new THREE.Color(v.kind === 'trolley' ? '#b3363f' : (v.color || '#2a7f62')));
    });
    this.signs.instanceMatrix.needsUpdate = true; this.signs.instanceColor.needsUpdate = true;
    this.q = new THREE.Quaternion(); this.p = new THREE.Vector3(); this.s1 = new THREE.Vector3(1, 1, 1); this.up = new THREE.Vector3(0, 1, 0); this.m = new THREE.Matrix4();
    this.labels = []; this.labelFor = new Map();
  }
  place(mesh, i, v, y) {
    const a = mesh.instanceMatrix.array, o = i * 16, c = v.fx, sn = -v.fz;   // rotation about Y so local +X -> (fx, fz): column 0 (cos, 0, -sin), column 2 (sin, 0, cos)
    a[o] = c; a[o + 1] = 0; a[o + 2] = -sn; a[o + 3] = 0; a[o + 4] = 0; a[o + 5] = 1; a[o + 6] = 0; a[o + 7] = 0; a[o + 8] = sn; a[o + 9] = 0; a[o + 10] = c; a[o + 11] = 0; a[o + 12] = v.x; a[o + 13] = y; a[o + 14] = v.z; a[o + 15] = 1;
  }
  update(groundAt) {
    this.buses.forEach((v, i) => { v.y = groundAt(v.x, v.z, v.y) + 0.1; this.place(this.busMesh, i, v, v.suspended ? -50 : v.y); });   // a suspended service is parked out of sight
    this.trolleys.forEach((v, i) => { v.y = groundAt(v.x, v.z, v.y) + 0.1; this.place(this.trolleyMesh, i, v, v.suspended ? -50 : v.y); });
    this.busMesh.instanceMatrix.needsUpdate = true; this.trolleyMesh.instanceMatrix.needsUpdate = true;
  }
  // text labels on the 3 nearest stops within 32 m ("GREENLINK 504 . Pleasantburg")
  updateLabels(px, pz) {
    const near = this.T.stops.filter(s => (s.x - px) ** 2 + (s.z - pz) ** 2 < 32 * 32).sort((a, b) => ((a.x - px) ** 2 + (a.z - pz) ** 2) - ((b.x - px) ** 2 + (b.z - pz) ** 2)).slice(0, 3);
    while (this.labels.length < 3) { const sp = this.makeLabel(); this.labels.push(sp); this.scene.add(sp); }
    this.labels.forEach((sp, i) => {
      const s = near[i]; sp.visible = !!s; if (!s) return;
      const key = (s.kind === 'trolley' ? 'TROLLEY' : 'BUS ' + s.route) + '|' + s.name + '|' + (s.detour ? 'D' : '');
      if (sp.userData.key !== key) { sp.userData.key = key; this.paintLabel(sp, s.detour ? 'DETOUR' : s.kind === 'trolley' ? 'TROLLEY STOP' : 'GREENLINK ' + s.route, s.detour ? 'Closed for the festival' : s.name, s.detour); }
      sp.position.set(s.x + -s.fz * 0.4, this.hf.at(s.x, s.z) + 2.95, s.z + s.fx * 0.4);
    });
  }
  makeLabel() {
    const c = document.createElement('canvas'); c.width = 256; c.height = 96;
    const sp = new THREE.Sprite(new THREE.SpriteMaterial({ map: new THREE.CanvasTexture(c), transparent: true, depthWrite: false }));
    sp.scale.set(2.4, 0.9, 1); sp.userData.canvas = c; sp.renderOrder = 5; return sp;
  }
  paintLabel(sp, a, b, detour = false) {
    const c = sp.userData.canvas, g = c.getContext('2d'); g.clearRect(0, 0, 256, 96);
    g.fillStyle = detour ? 'rgba(120,32,28,0.88)' : 'rgba(20,40,52,0.82)'; g.beginPath(); g.roundRect(4, 8, 248, 80, 16); g.fill();
    g.fillStyle = '#fff'; g.textAlign = 'center'; g.font = '700 26px system-ui,sans-serif'; g.fillText(a, 128, 40);
    g.fillStyle = '#cfe3ee'; g.font = '500 19px system-ui,sans-serif'; const t = b.length > 26 ? b.slice(0, 25) + '...' : b; g.fillText(t, 128, 70);
    sp.material.map.needsUpdate = true;
  }
}
