// Small geometry helpers for the traffic / transit models (the shared kit's box / cyl helpers are file-private in kit.js). Same conventions as kit.js: linear vertex colour,
// aMask (1 = tinted by the instance colour, 2 = tinted variant, 3 = emissive, 0 fixed), aPart 0.
import * as THREE from 'three';
import { mergeGeometries } from 'three/examples/jsm/utils/BufferGeometryUtils.js';
import { RoundedBoxGeometry } from 'three/examples/jsm/geometries/RoundedBoxGeometry.js';
import { paint, xf } from '../kit.js';

export const box = (w, h, d, hex, o = {}) => xf(paint(new THREE.BoxGeometry(w, h, d), hex, o.mask || 0, 0, o.grad || 0), o.x || 0, o.y || 0, o.z || 0, o.rx || 0, o.ry || 0, o.rz || 0);
export const rbox = (w, h, d, r, hex, o = {}) => xf(paint(new RoundedBoxGeometry(w, h, d, o.seg || 2, r), hex, o.mask || 0, 0, o.grad || 0), o.x || 0, o.y || 0, o.z || 0, o.rx || 0, o.ry || 0, o.rz || 0);
export const cyl = (rt, rb, h, hex, o = {}) => xf(paint(new THREE.CylinderGeometry(rt, rb, h, o.seg || 8), hex, o.mask || 0, 0), o.x || 0, o.y || 0, o.z || 0, o.rx || 0, o.ry || 0, o.rz || 0);
export const merge = (list) => { const g = mergeGeometries(list, false); g.computeBoundingSphere(); g.computeBoundingBox(); return g; };
// a tube between two points
export function tube(a, b, r, hex, seg = 6) {
  const d = new THREE.Vector3().subVectors(b, a), g = paint(new THREE.CylinderGeometry(r, r, d.length(), seg), hex);
  const q = new THREE.Quaternion().setFromUnitVectors(new THREE.Vector3(0, 1, 0), d.clone().normalize()), m = new THREE.Matrix4().compose(a.clone().addScaledVector(d, 0.5), q, new THREE.Vector3(1, 1, 1));
  g.applyMatrix4(m); return g;
}
export { paint, xf, THREE };
