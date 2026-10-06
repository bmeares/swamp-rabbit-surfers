// Procedural vehicles + rider rigs for every travel mode (kit style: soft lambert shading, small palette, no glbs).
import * as THREE from 'three';
import { loadGLB, cloneSkinned } from '../models.js';
import { makeRider, makeBike, makeSkates, makeJetpack, PAL } from '../kit.js';

const M = {};
const mat = (hex) => M[hex] || (M[hex] = new THREE.MeshLambertMaterial({ color: new THREE.Color(hex) }));
const mesh = (geo, hex, x = 0, y = 0, z = 0) => { const o = new THREE.Mesh(geo, mat(hex)); o.position.set(x, y, z); o.castShadow = true; return o; };
const box = (w, h, d, hex, x, y, z) => mesh(new THREE.BoxGeometry(w, h, d), hex, x, y, z);
const wheel = (r, x, y, z, tube = 0.035) => {
  const g = new THREE.Group(); g.position.set(x, y, z);
  const t = mesh(new THREE.TorusGeometry(r, tube, 6, 20), PAL.tyre); t.rotation.y = Math.PI / 2; g.add(t);
  const hub = mesh(new THREE.CylinderGeometry(.05, .05, .06, 8), PAL.white); hub.rotation.z = Math.PI / 2; g.add(hub);
  for (let i = 0; i < 3; i++) { const s = box(.012, r * 1.94, .012, PAL.white, 0, 0, 0); s.rotation.x = i * Math.PI / 3; g.add(s); }
  return g;
};
const tube = (a, b, r, hex) => { const d = new THREE.Vector3().subVectors(b, a), c = mesh(new THREE.CylinderGeometry(r, r, d.length(), 6), hex); c.position.copy(a).addScaledVector(d, .5); c.quaternion.setFromUnitVectors(new THREE.Vector3(0, 1, 0), d.clone().normalize()); return c; };
const V = (x, y, z) => new THREE.Vector3(x, y, z);

// Cycle rickshaw: passenger bench and folding hood at the front (like the Godot trishaw), rider pedals behind.
export function makeTrishaw() {
  const g = new THREE.Group(); const body = '#d9a441', trim = '#3f7f6a';
  const wl = wheel(.3, -.5, .3, -.95, .04), wr = wheel(.3, .5, .3, -.95, .04), wrear = wheel(.34, 0, .34, .95);
  g.add(wl, wr, wrear);
  g.add(box(.9, .1, 1.7, body, 0, .48, -.55));                                   // floor / chassis
  g.add(box(.85, .3, .1, trim, 0, .72, -.02));                                    // seat back
  g.add(box(.76, .12, .5, '#f3e6cf', 0, .64, -.6));                               // cushion
  g.add(box(.05, .5, .05, PAL.metal, -.44, .74, -1.35), box(.05, .5, .05, PAL.metal, .44, .74, -1.35));
  const hood = new THREE.Mesh(new THREE.CylinderGeometry(.46, .46, 1.05, 14, 1, true, Math.PI / 2, Math.PI), new THREE.MeshLambertMaterial({ color: trim, side: THREE.DoubleSide }));
  hood.position.set(0, .82, -.7); hood.rotation.x = Math.PI / 2; hood.castShadow = true; g.add(hood);   // folding hood arching over the bench
  g.add(tube(V(0, .5, .1), V(0, .95, .45), .03, PAL.metal), tube(V(0, .5, .1), V(0, .38, .95), .03, PAL.metal), tube(V(0, .95, .45), V(0, .38, .95), .03, PAL.metal));
  g.add(tube(V(-.28, 1.02, -.02), V(.28, 1.02, -.02), .02, PAL.metal), tube(V(0, .5, -.1), V(0, 1.0, -.02), .03, PAL.metal));
  g.add(box(.14, .05, .26, PAL.tyre, 0, .97, .48));                               // saddle
  const crank = new THREE.Group(); crank.position.set(0, .44, .14); g.add(crank);
  g.userData = { wheels: [wl, wr, wrear], crank, r: [.3, .3, .34] };
  return g;
}

// Single-prop trainer, about 8.4 m long with a 10 m wing (origin at the wheel contact level, nose towards -z).
export function makePlane() {
  const g = new THREE.Group(); const paint = '#f2efe8', stripe = PAL.red, glass = PAL.glass;
  const fus = mesh(new THREE.CapsuleGeometry(.62, 4.2, 6, 14), paint, 0, 1.25, .2); fus.rotation.x = Math.PI / 2; fus.scale.set(1, 1, .92); g.add(fus);
  const cowl = mesh(new THREE.CylinderGeometry(.5, .62, .6, 14), stripe, 0, 1.2, -2.5); cowl.rotation.x = Math.PI / 2; g.add(cowl);
  const canopy = mesh(new THREE.SphereGeometry(.55, 12, 8, 0, Math.PI * 2, 0, Math.PI / 2), glass, 0, 1.55, -.05); canopy.scale.set(.95, .9, 1.7); canopy.material = new THREE.MeshLambertMaterial({ color: glass, transparent: true, opacity: .55 }); g.add(canopy);
  const wing = box(10, .12, 1.5, paint, 0, 1.95, -.4); g.add(wing);
  for (const s of [-1, 1]) { g.add(box(2.4, .14, .5, stripe, s * 3.8, 1.95, .4)); g.add(box(.06, .6, .06, PAL.metal, s * 1.3, 1.65, -.4)); }
  g.add(box(3.4, .1, .9, paint, 0, 1.45, 3.8));                                   // tailplane
  g.add(box(.1, 1.3, .9, stripe, 0, 2.05, 3.85));                                 // fin
  const prop = new THREE.Group(); prop.position.set(0, 1.2, -2.85); g.add(prop);
  prop.add(box(.08, 2.0, .05, PAL.tyre, 0, 0, 0), box(2.0, .08, .05, PAL.tyre, 0, 0, 0), mesh(new THREE.SphereGeometry(.14, 8, 6), PAL.white, 0, 0, -.05));
  const gear = [];
  for (const [x, z] of [[-.9, -.6], [.9, -.6], [0, 3.6]]) { const gr = new THREE.Group(); gr.position.set(x, 1.1, z); gr.add(tube(V(0, 0, 0), V(0, -.6, 0), .04, PAL.metal)); const w = wheel(z > 0 ? .2 : .28, 0, -.82, 0, .06); gr.add(w); g.add(gr); gear.push(gr); }
  g.userData = { prop, gear, seat: V(0, .9, .0) };
  return g;
}

const rigCache = {};
// A rig: root group (faces -z), rider figure, moving parts. Cheap: shared materials, ~40 meshes.
export function buildRig(mode) {
  const rig = { mode, root: new THREE.Group(), rider: makeRider(), wheels: [], wr: [], crank: null, flame: null, prop: null, gear: null };
  rig.root.add(rig.rider); rig.rider.scale.setScalar(0.93);
  if (mode === 'bike' || mode === 'ebike' || mode === 'cargo_bike') {
    const b = makeBike(mode === 'ebike'); rig.root.add(b);
    rig.wheels = [b.userData.wf, b.userData.wr]; rig.wr = [.36, .36]; rig.crank = b.userData.crank; rig.rider.position.set(0, 0, .3);
    upgradeCycle(rig, b, mode==='cargo_bike'?'bike':mode);
    if(mode==='cargo_bike'){rig.root.add(box(.65,.08,.55,'#9b7551',0,.9,-.75));for(const x of [-.32,.32])rig.root.add(box(.035,.3,.55,'#9b7551',x,1.05,-.75));for(const z of [-1.02,-.48])rig.root.add(box(.65,.3,.035,'#9b7551',0,1.05,z));}
  } else if(mode==='scooter'){
    rig.root.add(box(.3,.12,1.25,'#47947c',0,.15,0),box(.05,1.15,.05,'#50585d',0,.75,-.53),box(.65,.05,.05,'#292f34',0,1.3,-.53));for(const z of [-.53,.53]){const w=wheel(.14,0,.14,z);rig.root.add(w);rig.wheels.push(w);rig.wr.push(.14);}rig.rider.position.y=.15;
  } else if (mode === 'trishaw') {
    const t = makeTrishaw(); rig.root.add(t); rig.wheels = t.userData.wheels; rig.wr = t.userData.r; rig.crank = t.userData.crank; rig.rider.position.set(0, 0, .5);
  } else if (mode === 'skates') { rig.root.add(makeSkates()); rig.rider.position.y = 0.08; }
  else if (mode === 'jetpack') {
    const j = makeJetpack(); rig.root.add(j);
    const flame = new THREE.Mesh(new THREE.ConeGeometry(.1, .6, 6), new THREE.MeshBasicMaterial({ color: 0xffb040, transparent: true, opacity: .9 }));
    flame.rotation.x = Math.PI; flame.visible = false; rig.flames = [];
    for (const x of [-.12, .12]) { const f = flame.clone(); f.position.set(x, .62, .26); rig.root.add(f); rig.flames.push(f); }
  } else if (mode === 'plane') {
    const p = makePlane(); rig.root.add(p); rig.prop = p.userData.prop; rig.gear = p.userData.gear;
    rig.rider.scale.setScalar(.8); rig.rider.position.set(0, .3, .1);
    const U = rig.rider.userData; U.hips.position.y = .62; U.torso.rotation.x = -.05; U.legL.rotation.x = U.legR.rotation.x = 1.45; U.armL.rotation.x = U.armR.rotation.x = .9; U.head.rotation.x = .0;
  }
  if(mode!=='plane')upgradeRider(rig);
  rig.root.traverse(o => { if (o.isMesh) o.frustumCulled = false; });
  return rig;
}

// Load authored cycles after the procedural rig is usable, keeping wardrobe and input responsive.
function upgradeCycle(rig, fallback, name) {
  rig.modelReady = loadGLB(name).then(gltf => {
    const model = cloneSkinned(gltf);
    model.traverse(o => { if (o.isMesh) { o.castShadow = o.receiveShadow = true; o.frustumCulled = false; } });
    const front = model.getObjectByName('wheel_front'), rear = model.getObjectByName('wheel_rear');
    if (front && rear) rig.wheels = [front, rear];
    rig.crank = model.getObjectByName('crank') || rig.crank;
    rig.root.add(model); rig.vehicle = model; fallback.visible = false;
    return model;
  }).catch(error => { console.warn('cycle model', name, error); return null; });
}

function upgradeRider(rig) {
  const name=['bike','ebike','trishaw'].includes(rig.mode)?'cycling':rig.mode==='skates'?'skater':'casual';
  rig.riderReady=loadGLB('rider_'+name).then(g=>{
    const visual=cloneSkinned(g);visual.scale.copy(rig.rider.scale);
    visual.position.copy(rig.rider.position);
    visual.traverse(o=>{if(o.isMesh){o.castShadow=o.receiveShadow=true;o.frustumCulled=false;}});
    rig.root.add(visual);rig.rider.visible=false;rig.authoredRider=visual;
    rig.mixer=new THREE.AnimationMixer(visual);rig.actions={};
    for(const clip of g.animations)rig.actions[clip.name]=rig.mixer.clipAction(clip);
  }).catch(e=>console.warn('rider',name,e));
}
