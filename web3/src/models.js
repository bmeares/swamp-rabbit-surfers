// glb loading (GLTFLoader + meshopt), material conversion to cheap Lambert, static-part flattening.
import * as THREE from 'three';
import { GLTFLoader } from 'three/examples/jsm/loaders/GLTFLoader.js';
import { MeshoptDecoder } from 'three/examples/jsm/libs/meshopt_decoder.module.js';
import * as SkeletonUtils from 'three/examples/jsm/utils/SkeletonUtils.js';

let BASE = '';
export const setBase = (b) => { BASE = b; };
const loader = new GLTFLoader().setMeshoptDecoder(MeshoptDecoder);
const cache = new Map();
export const loadGLB = (name) => {
  if (!cache.has(name)) cache.set(name, loader.loadAsync(BASE + 'models/' + name + '.glb').then(g => { g.scene.traverse(o => {
    if (!o.material) return;
    // These Godot texture atlases use matte surfaces. glTF's omitted metallic
    // factor defaults to 1, which turns them black without reflection probes.
    for (const m of Array.isArray(o.material) ? o.material : [o.material])
      if (m.metalness === 1 && m.roughness === 1 && !m.metalnessMap) m.metalness = 0;
    if (['Basic','Low'].includes(window.__srs?.ui?.settings?.quality || (matchMedia('(pointer:coarse)').matches ? 'Basic' : 'High')))
      o.material = Array.isArray(o.material) ? o.material.map(lambert) : lambert(o.material);
  }); return g; }));
  return cache.get(name);
};
const matCache = new Map();
export function lambert(m) {
  if (m.isMeshLambertMaterial) return m;
  if (matCache.has(m)) return matCache.get(m);
  const n = new THREE.MeshLambertMaterial({ map: m.map, color: m.color, vertexColors: m.vertexColors, side: m.side === THREE.DoubleSide ? THREE.DoubleSide : THREE.FrontSide,
    emissive: m.emissive, emissiveMap: m.emissiveMap, emissiveIntensity: m.emissiveIntensity, transparent: m.transparent, opacity: m.opacity });
  if (m.alphaTest > 0 || m.userData?.gltfExtensions?.alphaMode === 'MASK') n.alphaTest = m.alphaTest || 0.5;
  if (m.map) { m.map.anisotropy = 4; }
  n.name = m.name; matCache.set(m, n); return n;
}
// all static meshes of a glb with node transforms baked in (relative to the glb root): [{geometry, material}]
export function flatParts(gltf, skinnedToo = false) {
  const out = [];
  gltf.scene.updateMatrixWorld(true);
  gltf.scene.traverse(o => {
    if (o.isMesh && (skinnedToo || !o.isSkinnedMesh)) { const g = o.geometry.clone(); g.applyMatrix4(o.matrixWorld); out.push({ geometry: g, material: o.material }); }
  });
  return out;
}
export const cloneSkinned = (gltf) => SkeletonUtils.clone(gltf.scene);
export function boundsOf(parts) { const b = new THREE.Box3(); for (const p of parts) { p.geometry.computeBoundingBox(); b.union(p.geometry.boundingBox); } return b; }
