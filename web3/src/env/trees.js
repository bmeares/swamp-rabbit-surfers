// Seasonal trees. Each species gets its own uniform set (tint, mix, desaturate, bloom, leaf) shared by its LOD materials, so a season change is a
// handful of uniform writes: foliage blobs re-tint (fall reds and golds), dogwood / crepe myrtle blossom blobs bloom in spring and turn leaf-coloured
// otherwise, and in winter the foliage drops (dithered away, then the material stops drawing) and a bare branch skeleton part takes over near the camera.
// Wind sways everything by height above the root. Same geometry / instancing as content.js (parts share the instance matrices and tints).
import * as THREE from 'three';
import { mergeGeometries } from 'three/examples/jsm/utils/BufferGeometryUtils.js';
import { treeLods, shrubLods, paint, PAL } from '../kit.js';
import { kitMaterial, U } from '../materials.js';
import {loadGLB,flatParts,boundsOf} from '../models.js';
import {TREE_H} from '../kit.js';
import { DECIDUOUS } from './solar.js';

// crown blobs per species (r, x, y, z) as in kit.js treeLods; trunk top y; used to grow the bare branch skeleton
const CROWN = {
  0: { top: 4.9, b: [[1.7, 0, 5.0, 0], [1.4, 1.3, 4.3, .4], [1.4, -1.2, 4.6, -.5], [1.1, .2, 6.0, -.6]] },
  1: { top: 3.7, b: [[2.0, 0, 3.5, 0], [1.0, .9, 4.5, .4], [1.0, -.9, 4.3, -.4], [.8, .1, 4.9, .7]] },
  3: { top: 6.1, b: [[3.4, 0, 7.4, 0], [2.5, 2.3, 6.2, .8], [2.4, -2.2, 6.4, -.9], [2.0, .3, 9.2, .4]] },
  4: { top: 7.3, b: [[2.3, 0, 8.6, 0], [1.9, 1.2, 6.5, .5], [1.8, -1.2, 7.0, -.5]] },
  6: { top: 6.7, b: [[4.2, 0, 9.4, 0], [3.1, 3.0, 7.9, 1.0], [3.0, -2.9, 8.1, -1.1], [2.8, .5, 11.1, -.4], [2.4, .6, 7.6, -3.2]] },
};
const UP = new THREE.Vector3(0, 1, 0), _q = new THREE.Quaternion(), _d = new THREE.Vector3(), _m = new THREE.Matrix4(), _s = new THREE.Vector3(1, 1, 1), _p = new THREE.Vector3();
function limb(a, b, r0, r1, hex, seg) {
  _d.subVectors(b, a); const len = _d.length(); if (len < 1e-3) return null;
  let g = new THREE.CylinderGeometry(r1, r0, len, seg, 1, true);
  g = paint(g, hex, 0, 0);
  _q.setFromUnitVectors(UP, _d.normalize()); _p.copy(a).add(b).multiplyScalar(0.5);
  g.applyMatrix4(_m.compose(_p, _q, _s)); return g;
}
function rand(seed) { let a = seed; return () => (a = (a * 16807) % 2147483647) / 2147483647; }
// bare crown: a leader, one limb per foliage blob, forked twigs. detail 2 = with sub-twigs (near), 1 = coarse (mid)
function bareGeom(sp, detail) {
  const c = CROWN[sp], r = rand(sp * 977 + 13), list = [], col = sp === 4 || sp === 0 ? PAL.trunkLight : '#6b5643';
  const hi = c.b.reduce((m, b) => Math.max(m, b[2]), 0);
  const leader = limb(new THREE.Vector3(0, c.top - 0.6, 0), new THREE.Vector3(0, hi + 0.4, 0), 0.13, 0.03, col, 4); if (leader) list.push(leader);
  for (const [rad, x, y, z] of c.b) {
    const from = new THREE.Vector3(0, Math.min(c.top + (y - c.top) * 0.25, hi), 0), to = new THREE.Vector3(x, y, z);
    const l = limb(from, to, 0.1, 0.04, col, 4); if (l) list.push(l);
    const nt = detail === 2 ? 6 : 4;
    for (let i = 0; i < nt; i++) {
      const a = r() * 6.283, el = (r() - 0.25) * 1.1, len = rad * (0.75 + r() * 0.35);
      const tip = new THREE.Vector3(x + Math.cos(a) * Math.cos(el) * len, y + Math.sin(el) * len * 0.8, z + Math.sin(a) * Math.cos(el) * len);
      const t = limb(to, tip, 0.045, 0.012, col, 3); if (t) list.push(t);
      if (detail === 2) for (let k = 0; k < 2; k++) {
        const a2 = a + (r() - 0.5) * 1.8, e2 = el + (r() - 0.4) * 0.9, l2 = len * 0.5;
        const base = tip.clone().lerp(to, 0.4), t2 = limb(base, new THREE.Vector3(base.x + Math.cos(a2) * l2, base.y + Math.sin(e2) * l2 * 0.7, base.z + Math.sin(a2) * l2), 0.022, 0.006, col, 3);
        if (t2) list.push(t2);
      }
    }
  }
  const g = mergeGeometries(list, false); g.computeBoundingSphere(); g.computeBoundingBox(); return g;
}

// ---- materials ----
const uniformSets = [];
function foliageMaterial(set, lod) {
  const m = kitMaterial();
  const base = m.onBeforeCompile;
  m.onBeforeCompile = (sh) => {
    base(sh);
    Object.assign(sh.uniforms, { uTime: U.uTime, uWind: U.uWind, uTint: set.uTint, uMix: set.uMix, uDesat: set.uDesat, uBloom: set.uBloom, uLeaf: set.uLeaf, uFar: { value: lod === 2 ? 1 : 0 } });
    sh.vertexShader = sh.vertexShader
      .replace('#include <common>', 'uniform float uTime, uWind, uMix, uDesat, uBloom, uLeaf; uniform vec3 uTint; varying float vFol;\n#include <common>')
      .replace('#include <begin_vertex>', `#include <begin_vertex>
        float fol = step(0.5, aMask) * step(aMask, 1.5);
        vFol = fol;
        { vec3 c = vColor.rgb;
          float lum = dot(c, vec3(0.2126, 0.7152, 0.0722));
          float bl = smoothstep(0.08, 0.16, c.r - c.g) * fol;
          vec3 leafFull = uTint * clamp(lum * 5.2, 0.6, 1.6);
          vec3 nb = mix(c, leafFull, uMix);
          nb = mix(nb, vec3(dot(nb, vec3(0.2126, 0.7152, 0.0722))), uDesat);
          vec3 lf = mix(leafFull, vec3(dot(leafFull, vec3(0.2126, 0.7152, 0.0722))), uDesat);
          vec3 res = mix(nb, lf, bl * (1.0 - uBloom));
          res = mix(res, c * 1.1, bl * uBloom * 0.5);
          vColor.rgb = mix(c, res, fol); }
        { vec3 ip = instanceMatrix[3].xyz;
          float hgt = max(transformed.y - 1.2, 0.0);
          float ph = uTime * 1.7 + ip.x * 0.31 + ip.z * 0.23;
          float sw = sin(ph) + 0.45 * sin(ph * 2.3 + 1.7);
          float amp = uWind * 0.03 * hgt * (0.35 + 0.65 * fol);
          transformed.x += sw * amp; transformed.z += cos(ph * 0.83) * amp * 0.6;
          transformed.xz += fol * uWind * 0.05 * vec2(sin(uTime * 4.3 + position.y * 3.1 + ip.x), cos(uTime * 3.7 + position.x * 2.9 + ip.z)); }`);
    sh.fragmentShader = sh.fragmentShader
      .replace('#include <common>', 'uniform float uLeaf, uFar; varying float vFol;\n#include <common>')
      .replace('#include <map_fragment>', `#include <map_fragment>
        if (vFol > 0.5 && uFar < 0.5 && uLeaf < 0.999) { float hh = fract(sin(dot(floor(gl_FragCoord.xy * 0.5), vec2(12.9898, 78.233))) * 43758.5453); if (hh > uLeaf) discard; }`);
  };
  m.customProgramCacheKey = () => 'tree' + lod;
  return m;
}
function branchMaterial() {
  const m = new THREE.MeshLambertMaterial({ vertexColors: true });
  const base = { uTime: U.uTime, uWind: U.uWind };
  m.onBeforeCompile = (sh) => {
    Object.assign(sh.uniforms, base);
    sh.vertexShader = sh.vertexShader.replace('#include <common>', 'uniform float uTime, uWind;\n#include <common>')
      .replace('#include <begin_vertex>', `#include <begin_vertex>
        { vec3 ip = instanceMatrix[3].xyz; float hgt = max(transformed.y - 1.2, 0.0); float ph = uTime * 1.7 + ip.x * 0.31 + ip.z * 0.23;
          float sw = sin(ph) + 0.45 * sin(ph * 2.3 + 1.7); float amp = uWind * 0.03 * hgt * 0.35; transformed.x += sw * amp; transformed.z += cos(ph * 0.83) * amp * 0.6; }`);
  };
  m.customProgramCacheKey = () => 'branch'; m.visible = false;
  return m;
}

function newSet() {
  return { uTint: { value: new THREE.Color(1, 1, 1) }, uMix: { value: 0 }, uDesat: { value: 0 }, uBloom: { value: 1 }, uLeaf: { value: 1 }, mats: [], branch: [], evergreen: false, bare: false };
}

// content.js setupTrees() calls this instead of building plain kit materials
export function setupSeasonTrees(field) {
  for (let sp = 0; sp < 7; sp++) {
    const set = newSet(); set.evergreen = !DECIDUOUS.includes(sp); set.sp = sp; uniformSets[sp] = set;
    const [a, b, c] = treeLods(sp);
    const mats = [foliageMaterial(set, 0), foliageMaterial(set, 1), foliageMaterial(set, 2)];
    set.mats = mats;
    const bm = set.evergreen ? null : branchMaterial(); if (bm) set.branch.push(bm);
    const part = (g, m) => ({ geometry: g, material: m });
    field.defineKind('tree' + sp, { tint: true, lods: [
      { maxD: 42, cap: 500, cast: true, parts: bm ? [part(a, mats[0]), part(bareGeom(sp, 2), bm)] : [part(a, mats[0])] },
      { maxD: 150, cap: 2200, parts: bm ? [part(b, mats[1]), part(bareGeom(sp, 1), bm)] : [part(b, mats[1])] },
      { maxD: 720, cap: 9000, parts: [part(c, mats[2])] }] });
  }
  // Stream the same species meshes used by Godot after the initial frame is available.
  const species=['crepe_myrtle','dogwood','loblolly_pine','red_maple','river_birch','southern_magnolia','willow_oak'];
  const branches=species.map((_,sp)=>field.kinds.get('tree'+sp).lods.map(l=>l.meshes.slice(1).map(m=>({geometry:m.geometry,material:m.material}))));
  const loadTrees=()=>species.forEach((name,sp)=>loadGLB('tree_'+name+((window.__srs?.ui?.settings?.quality || JSON.parse(localStorage.getItem('srs.settings.v1')||'{}').quality)==='Ultra'?'_ultra':'_0')).then(g=>{
    const parts=flatParts(g),bounds=boundsOf(parts),scale=TREE_H[sp]/(bounds.max.y-bounds.min.y);
    const set=uniformSets[sp];
    for(const part of parts){
      part.geometry.translate(0,-bounds.min.y,0);part.geometry.scale(scale,scale,scale);
      const material=part.material=part.material.clone();const previous=material.onBeforeCompile;
      material.onBeforeCompile=sh=>{
        previous?.(sh);Object.assign(sh.uniforms,{uTime:U.uTime,uWind:U.uWind,uTint:set.uTint,uMix:set.uMix,uLeaf:set.uLeaf});
        sh.vertexShader=sh.vertexShader.replace('#include <common>','uniform float uTime,uWind; varying float vTreeHeight;\n#include <common>').replace('#include <begin_vertex>',`#include <begin_vertex>
          vTreeHeight=position.y;transformed.x+=sin(uTime*1.2+position.y*.4)*uWind*.025*position.y;`);
        sh.fragmentShader=sh.fragmentShader.replace('#include <common>','uniform vec3 uTint; uniform float uMix,uLeaf; varying float vTreeHeight;\n#include <common>').replace('#include <color_fragment>',`#include <color_fragment>
          if(vTreeHeight>2.5){diffuseColor.rgb=mix(diffuseColor.rgb,uTint*clamp(dot(diffuseColor.rgb,vec3(.2126,.7152,.0722))*4.,.4,1.5),uMix);
          if(fract(sin(dot(gl_FragCoord.xy,vec2(12.9898,78.233)))*43758.5453)>uLeaf)discard;}`);
      };
      material.customProgramCacheKey=()=> 'godot-tree-season-v1';
    }
    const branch=branches[sp][0];
    field.kinds.get('tree'+sp).lods[0].maxD=window.__srs?.ui?.settings?.quality==='Ultra'?85:42;
    field.replaceLOD('tree'+sp,0,[...parts,...branch]);
  }).catch(e=>console.warn('tree model',name,e)));
  setTimeout(loadTrees,1200);
  window.addEventListener('srs:settings',e=>{if(e.detail.key==='quality')loadTrees();});
  const set = newSet(); set.evergreen = true; set.sp = 7; uniformSets[7] = set;
  const [s0, s1] = shrubLods(); const sm = [foliageMaterial(set, 0), foliageMaterial(set, 1)]; set.mats = sm;
  field.defineKind('tree7', { tint: true, lods: [{ maxD: 60, cap: 800, parts: [{ geometry: s0, material: sm[0] }] }, { maxD: 220, cap: 2000, parts: [{ geometry: s1, material: sm[1] }] }] });
}

// season parameters -> uniforms. p = { tint: {sp: [r,g,b linear]}, mix:{sp}, desat:{sp}, bloom:{sp}, leaf } (env/index.js eases these)
export function applyTreeParams(p) {
  for (const set of uniformSets) {
    if (!set) continue; const sp = set.sp;
    if (set.evergreen) {
      // pines / magnolia / shrubs stay green; winter cools and dulls them a little
      set.uTint.value.setRGB(0.2, 0.42, 0.2); set.uMix.value = 0; set.uDesat.value = p.evergreenDesat; set.uLeaf.value = 1; set.uBloom.value = 1;
    } else {
      const t = p.tint[sp]; set.uTint.value.setRGB(t[0], t[1], t[2]); set.uMix.value = p.mix[sp]; set.uDesat.value = p.desat[sp]; set.uBloom.value = p.bloom[sp]; set.uLeaf.value = p.leaf;
      // deciduous foliage stops drawing once the leaves are gone (near / mid LODs; the far crown stays as a thin brown cloud); branches show as the leaves go
      const gone = p.leaf < 0.02;
      set.mats[0].visible = set.mats[1].visible = !gone; set.mats[2].visible = true;
      for (const b of set.branch) b.visible = p.leaf < 0.9;
    }
  }
}
