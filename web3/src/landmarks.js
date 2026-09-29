// Hero landmarks (Liberty Bridge, Falls Park core, Peace Center, Unity Park ...) and v3 hero facades, lazy-loaded by distance.
import * as THREE from 'three';
import { loadGLB } from './models.js';
import { U } from './materials.js';

function fogShader(uniforms, vs, fs) {
  const u = THREE.UniformsUtils.merge([THREE.UniformsLib.fog, uniforms]);
  return new THREE.ShaderMaterial({
    uniforms: u, fog: true, side: THREE.DoubleSide,
    vertexShader: vs.replace('void main(){', '\n#include <fog_pars_vertex>\nvoid main(){').replace(/}\s*$/, '\n#include <fog_vertex>\n}'),
    fragmentShader: fs.replace('void main(){', '\n#include <fog_pars_fragment>\nvoid main(){').replace(/}\s*$/, '\n#include <fog_fragment>\n}'),
  });
}
const NOISE = `
  float h21(vec2 p){ vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
  float vnoise(vec2 p){ vec2 i = floor(p), f = fract(p); f = f*f*(3.0-2.0*f);
    return mix(mix(h21(i), h21(i+vec2(1,0)), f.x), mix(h21(i+vec2(0,1)), h21(i+vec2(1,1)), f.x), f.y); }
  float fbm(vec2 p){ return vnoise(p)*0.55 + vnoise(p*2.1+3.7)*0.3 + vnoise(p*4.3+7.1)*0.15; }`;

// Falls pools and drops: flat teal reaches, white flow-stretched streaks where the surface tips over (port of falls_water.gdshader)
function fallsWater(flow) {
  const m = fogShader({ uTime: U.uTime, uNight: U.uNight, uFlow: { value: flow } },
    `varying vec3 vWP; void main(){ vWP = (modelMatrix * vec4(position, 1.0)).xyz; vec4 mvPosition = viewMatrix * vec4(vWP, 1.0); gl_Position = projectionMatrix * mvPosition; }`,
    `varying vec3 vWP; uniform float uTime, uNight; uniform vec3 uFlow; ${NOISE}
     void main(){
       vec3 fn = normalize(cross(dFdx(vWP), dFdy(vWP)));
       float grade = sqrt(max(0.0, 1.0 - fn.y*fn.y)) / max(0.15, abs(fn.y));
       float steep = smoothstep(0.08, 0.24, grade);
       vec2 fd = normalize(uFlow.xz), fp = vec2(-fd.y, fd.x);
       float spd = mix(0.35, 2.2, steep);
       float pch = fbm(vWP.xz * 0.08 + vec2(3.1, 7.7));
       vec3 deep = vec3(0.07, 0.24, 0.27), shallow = vec3(0.16, 0.40, 0.40), sheet = vec3(0.30, 0.36, 0.34);
       vec3 water = mix(mix(deep, shallow, smoothstep(0.5, 0.8, pch) * 0.6), sheet, steep * 0.6);
       float across = dot(vWP.xz, fp), along = dot(vWP.xz, fd) - vWP.y * 1.4, v = along - uTime * spd;
       float sn = 0.6 * vnoise(vec2(across * 3.2, v * 0.16)) + 0.4 * vnoise(vec2(across * 7.5 + 5.0, v * 0.30 - 2.0));
       float streak = smoothstep(0.52, 0.72, sn) * steep;
       float churn = fbm(vec2(across * 0.7, along * 0.7) + uTime * vec2(0.13, -0.21));
       float pool = (1.0 - steep) * smoothstep(0.72, 0.9, churn) * 0.35;
       float foam = clamp(streak * 0.95 + steep * smoothstep(0.62, 0.9, churn) * 0.35 + pool, 0.0, 1.0);
       vec3 col = mix(water, vec3(0.9, 0.93, 0.95), foam);
       col *= (1.0 - 0.7 * uNight);
       gl_FragColor = vec4(col, 1.0);
       
#include <colorspace_fragment>

     }`);
  m.polygonOffset = true; m.polygonOffsetFactor = -1; m.polygonOffsetUnits = -1;
  return m;
}
// the three cascade sheets (port of falls_sheet.gdshader: thin racing streaks, lip foam, base churn)
function fallsSheet() {
  return Object.assign(fogShader({ uTime: U.uTime, uNight: U.uNight },
    `varying vec2 vUv; void main(){ vUv = uv; vec4 mvPosition = modelViewMatrix * vec4(position, 1.0); gl_Position = projectionMatrix * mvPosition; }`,
    `varying vec2 vUv; uniform float uTime, uNight;
     float h1(float n){ return fract(sin(n * 91.3458) * 47453.5453); }
     float vn(float x){ float i = floor(x), f = fract(x); f = f*f*(3.0-2.0*f); return mix(h1(i), h1(i+1.0), f); }
     void main(){
       float t = vUv.y, lanes = 46.0;
       float x = vUv.x * lanes + 0.6 * vn(t * 6.0 + vUv.x * 3.0);
       float lane = floor(x), fx = fract(x);
       float thin = smoothstep(0.0, 0.25, fx) * (1.0 - smoothstep(0.45, 0.85, fx));
       float sp = 2.4 * (0.7 + 0.6 * h1(lane));
       float face = smoothstep(0.20, 0.25, t) * (1.0 - smoothstep(0.72, 0.78, t));
       float dash = fract(t * 1.6 - uTime * sp * 0.30 + h1(lane + 3.0) * 9.0);
       dash = smoothstep(0.05, 0.4, dash) * (1.0 - smoothstep(0.65, 1.0, dash));
       float streak = thin * dash * (0.4 + 0.6 * h1(lane + 11.0)) * face;
       float wob = 0.65 + 0.35 * vn(vUv.x * 38.0 + uTime * 2.0);
       float lip = (1.0 - smoothstep(0.0, 0.045, abs(t - 0.225))) * (0.55 + 0.45 * wob) * (0.75 + 0.25 * h1(floor(vUv.x * 90.0)));
       float churn = smoothstep(0.64, 0.74, t) * (1.0 - smoothstep(0.80, 0.98, t)) * (0.35 + 0.65 * vn(vUv.x * 30.0 + uTime * 3.0 + t * 12.0));
       float foam = clamp(lip + churn * 0.8 + streak, 0.0, 1.0);
       float ends = smoothstep(0.0, 0.05, t) * (1.0 - smoothstep(0.90, 1.0, t));
       float side = smoothstep(0.0, 0.07, vUv.x) * (1.0 - smoothstep(0.93, 1.0, vUv.x));
       vec3 col = mix(vec3(0.50, 0.70, 0.82), vec3(0.95, 0.98, 1.0), foam);
       col = mix(col, vec3(0.78, 0.9, 0.98), streak * 0.35 * (1.0 - lip)) * (1.0 - 0.55 * uNight);
       gl_FragColor = vec4(col, mix(0.28 * face + 0.12, 0.95, foam) * ends * side);
       
#include <colorspace_fragment>

     }`), { transparent: true, depthWrite: false });
}

export class Landmarks {
  constructor(scene, meta, hf, root) {
    this.scene = scene; this.hf = hf; this.list = []; this.root = new THREE.Group(); scene.add(this.root);
    for (const l of meta.lm_models || []) this.list.push({ ...l, kind: 'lm', R: /statue|memorial/.test(l.glb) ? 260 : /falls|liberty/.test(l.glb) ? 900 : 700 });
    for (const h of meta.heroes || []) this.list.push({ id: h.id, glb: h.glb, x: h.pos[0], z: h.pos[2], y: h.pos[1], h: 0, kind: 'hero', R: 650 });
    this.state = new Map();
    this.loaded = 0;
  }
  yAround(x, z) { const v = []; for (const r of [45, 62]) for (let a = 0; a < 12; a++) v.push(this.hf.at(x + Math.cos(a * .5236) * r, z + Math.sin(a * .5236) * r)); v.sort((a, b) => a - b); return v[Math.floor(v.length * 0.7)]; }
  async load(l) {
    const st = { obj: null, state: 'loading' }; this.state.set(l.id, st);
    try {
      const g = await loadGLB(l.glb);
      const obj = g.scene.clone(true);
      const rot = -l.h * Math.PI / 180;
      obj.rotation.y = rot;
      const gy = l.kind === 'hero' ? l.y : (/falls|liberty/.test(l.glb) ? this.yAround(l.x, l.z) : this.hf.at(l.x, l.z));
      obj.position.set(l.x, gy, l.z);
      const flow = new THREE.Vector3(0, 0, -1).applyAxisAngle(new THREE.Vector3(0, 1, 0), rot);
      obj.traverse(o => {
        if (!o.isMesh) return;
        o.castShadow = o.receiveShadow = true;
        if (o.name === 'water') { o.material = fallsWater(flow); o.castShadow = false; }
        else if (o.name === 'cascade_sheets') { o.material = fallsSheet(); o.castShadow = false; o.receiveShadow = false; o.renderOrder = 3; }
        else if (o.name === 'whitewater') { o.visible = false; }
        o.frustumCulled = true;
      });
      st.obj = obj; st.state = 'on'; this.root.add(obj); this.loaded++;
    } catch (e) { console.warn('landmark', l.id, e); st.state = 'failed'; }
  }
  update(px, pz) {
    for (const l of this.list) {
      const d = Math.hypot(l.x - px, l.z - pz), st = this.state.get(l.id);
      if (!st && d < l.R) this.load(l);
      else if (st && st.obj) { const vis = d < l.R + 250; if (st.obj.visible !== vis) st.obj.visible = vis; }
    }
  }
}
