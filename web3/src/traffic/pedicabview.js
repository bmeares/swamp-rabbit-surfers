// Bike Taxi model + rig (game/assets/v2/vehicles/pedicab.glb: rider in front on ONE front wheel, passenger bench over TWO rear wheels), procedural. Forward is local -Z like the
// rider rigs (player.js); Group.rotation.y = -heading. The driver is a kit rider with the pedalling pose; wheels spin, cranks turn; a tasselled canopy over the bench.
import * as THREE from 'three';
import { makeRider, PAL } from '../kit.js';
import { kitMaterial } from '../materials.js';
import { box, rbox, cyl, tube, merge, paint } from './geo.js';
import { TAXI } from './pedicab.js';

const V3 = (x, y, z) => new THREE.Vector3(x, y, z);
const BODIES = ['#2f8f8c', '#d9772f', '#7c5aa8', '#c9503f', '#3f6fb0', '#5b9a72'];

function wheelGeo(r) {
  const parts = [paint(new THREE.TorusGeometry(r, 0.035, 6, 20), PAL.tyre)];
  parts[0].rotateY(Math.PI / 2);
  for (let i = 0; i < 3; i++) { const s = paint(new THREE.BoxGeometry(0.012, r * 2 - 0.05, 0.012), '#dddad0'); s.rotateX(i * Math.PI / 3); parts.push(s); }
  parts.push(cyl(0.05, 0.05, 0.07, '#dddad0', { rz: Math.PI / 2, seg: 8 }));
  return merge(parts);
}

export function makePedicab(i) {
  const g = new THREE.Group(), mat = kitMaterial(), body = BODIES[i % BODIES.length];
  const frame = merge([
    tube(V3(0, 0.32, -0.3), V3(0, 0.9, -0.05), 0.03, body), tube(V3(0, 0.32, -0.3), V3(0, 0.84, -0.95), 0.03, body), tube(V3(0, 0.9, -0.05), V3(0, 0.84, -0.95), 0.03, body),
    tube(V3(0, 0.84, -0.95), V3(0, 0.36, -1.28), 0.026, '#2a2c30'),                                   // fork
    tube(V3(-0.28, 0.93, -1.0), V3(0.28, 0.93, -1.0), 0.02, '#2a2c30'),                               // handlebar
    box(0.14, 0.05, 0.26, '#2a2c30', { y: 0.93, z: -0.02 }),                                          // saddle
    tube(V3(0, 0.32, -0.3), V3(0, 0.34, 0.5), 0.035, body),                                           // spine to the rear axle
    tube(V3(-0.6, 0.36, 0.95), V3(0.6, 0.36, 0.95), 0.03, '#2a2c30'),                                 // rear axle
    rbox(1.05, 0.08, 0.62, 0.03, '#efe4cb', { y: 0.5, z: 0.85 }),                                     // passenger bench
    rbox(1.05, 0.42, 0.07, 0.03, '#efe4cb', { y: 0.74, z: 1.14 }),                                    // back rest
    rbox(1.2, 0.16, 0.9, 0.05, body, { y: 0.4, z: 0.85 }),                                            // body under the bench
    cyl(0.025, 0.025, 1.45, '#4d545c', { x: -0.55, y: 1.22, z: 0.58, seg: 5 }), cyl(0.025, 0.025, 1.45, '#4d545c', { x: 0.55, y: 1.22, z: 0.58, seg: 5 }),
    cyl(0.025, 0.025, 1.45, '#4d545c', { x: -0.55, y: 1.22, z: 1.14, seg: 5 }), cyl(0.025, 0.025, 1.45, '#4d545c', { x: 0.55, y: 1.22, z: 1.14, seg: 5 }),
    rbox(1.3, 0.07, 1.0, 0.03, body, { y: 1.97, z: 0.86 }), rbox(1.34, 0.05, 0.08, 0.02, '#f2efe8', { y: 1.9, z: 0.4 }), rbox(1.34, 0.05, 0.08, 0.02, '#f2efe8', { y: 1.9, z: 1.32 }),   // canopy + trim
    box(0.25, 0.06, 0.04, '#fff4c8', { y: 0.7, z: -1.02 }),
  ]);
  const m0 = new THREE.Mesh(frame, mat); m0.castShadow = true; g.add(m0);
  const wg = wheelGeo(0.34), wf = new THREE.Mesh(wg, mat), wl = new THREE.Mesh(wg, mat), wr = new THREE.Mesh(wg, mat);
  wf.position.set(0, 0.34, -1.28); wl.position.set(-0.62, 0.34, 0.95); wr.position.set(0.62, 0.34, 0.95);
  for (const w of [wf, wl, wr]) { w.castShadow = true; g.add(w); }
  const crank = new THREE.Group(); crank.position.set(0, 0.32, -0.3);
  crank.add(new THREE.Mesh(merge([box(0.05, 0.3, 0.04, '#2a2c30', { y: 0 }), box(0.14, 0.03, 0.08, '#2a2c30', { x: 0.08, y: 0.15 }), box(0.14, 0.03, 0.08, '#2a2c30', { x: -0.08, y: -0.15 })]), mat));
  g.add(crank);
  const rider = makeRider(); rider.position.set(0, 0.0, -0.18); rider.scale.setScalar(0.93);
  g.add(rider);
  const U = rider.userData; U.hips.position.y = 0.98; U.torso.rotation.x = -0.35; U.head.rotation.x = 0.25; U.armL.rotation.x = 1.1; U.armR.rotation.x = 1.1;
  g.userData = { wf, wl, wr, crank, U, rider, wheelR: 0.34 };
  return g;
}

export class PedicabView {
  constructor(scene, taxi, hf) {
    this.scene = scene; this.taxi = taxi; this.hf = hf; this.groups = taxi.cabs.map((c, i) => { const g = makePedicab(i); g.visible = false; scene.add(g); return g; });
    this.labels = taxi.cabs.map((c) => { const sp = this.makeLabel(c.name); scene.add(sp); return sp; });
  }
  makeLabel(name) {
    const c = document.createElement('canvas'); c.width = 256; c.height = 80; const g = c.getContext('2d');
    g.fillStyle = 'rgba(28,36,32,0.78)'; g.beginPath(); g.roundRect(4, 6, 248, 68, 14); g.fill();
    g.textAlign = 'center'; g.fillStyle = '#fff'; g.font = '700 25px system-ui,sans-serif'; g.fillText(name, 128, 35); g.fillStyle = '#9fe0c4'; g.font = '500 18px system-ui,sans-serif'; g.fillText('Greenville Bike Taxi', 128, 60);
    const sp = new THREE.Sprite(new THREE.SpriteMaterial({ map: new THREE.CanvasTexture(c), transparent: true, depthWrite: false })); sp.scale.set(2.2, 0.69, 1); sp.renderOrder = 5; sp.visible = false; return sp;
  }
  update(px, pz, groundAt) {
    this.taxi.cabs.forEach((cab, i) => {
      const g = this.groups[i], d2 = (cab.x - px) ** 2 + (cab.z - pz) ** 2, vis = d2 < 260 * 260;
      g.visible = vis; this.labels[i].visible = vis && d2 < 42 * 42;
      if (!vis) return;
      cab.y = groundAt(cab.x, cab.z, cab.y || 0);
      g.position.set(cab.x, cab.y, cab.z); g.rotation.y = -cab.heading();
      const u = g.userData, spin = cab.wheel / u.wheelR;
      u.wf.rotation.x = -spin; u.wl.rotation.x = u.wr.rotation.x = -spin;
      const on = cab.moving, ph = cab.wheel * 1.7, sw = on ? Math.sin(ph) : 0;
      u.crank.rotation.x = -(on ? ph : Math.PI / 2);
      u.U.legL.rotation.x = 0.34 + 0.5 * sw; u.U.legR.rotation.x = 0.34 - 0.5 * sw;
      this.labels[i].position.set(cab.x, cab.y + 2.9, cab.z);
    });
  }
  // the passenger's hip point on the bench (local +Z of the model = behind the driver), world coordinates
  seatWorld(cab) {
    const s = TAXI.SEAT, fx = cab.fx, fz = cab.fz, rx = -fz, rz = fx;
    return { x: cab.x - fx * s[2] + rx * s[0], z: cab.z - fz * s[2] + rz * s[0], y: (cab.y || 0) + s[1], heading: cab.heading() };
  }
}
