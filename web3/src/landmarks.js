// Hero landmarks, procedural: the Liberty Bridge pylon + cables over the Reedy River Falls gorge, plus a few park accents.
import * as THREE from 'three';
import { PAL } from './kit.js';
import { mergeVertices } from 'three/examples/jsm/utils/BufferGeometryUtils.js';

const mat = (hex) => new THREE.MeshLambertMaterial({ color: new THREE.Color(hex) });

function tube(a, b, r, m) {
  const d = new THREE.Vector3().subVectors(b, a), c = new THREE.Mesh(new THREE.CylinderGeometry(r, r, d.length(), 5), m);
  c.position.copy(a).addScaledVector(d, 0.5); c.quaternion.setFromUnitVectors(new THREE.Vector3(0, 1, 0), d.clone().normalize());
  c.castShadow = true; return c;
}

export class Landmarks {
  constructor(scene, meta, hf) {
    this.scene = scene; this.hf = hf;
    this.root = new THREE.Group(); scene.add(this.root);
    this.buildLiberty(meta);
    this.buildRocks(meta);
  }
  buildRocks(meta) {
    const R = meta.rocks || []; if (!R.length) return;
    let g = new THREE.IcosahedronGeometry(1, 1); const p = g.attributes.position;
    for (let i = 0; i < p.count; i++) { const j = 1 + (Math.sin(p.getX(i) * 7.3 + p.getY(i) * 3.1) * Math.cos(p.getZ(i) * 5.7)) * 0.16; p.setXYZ(i, p.getX(i) * j, p.getY(i) * j * 0.62, p.getZ(i) * j); }
    g.deleteAttribute('uv'); g.deleteAttribute('normal'); g = mergeVertices(g); g.computeVertexNormals();
    const im = new THREE.InstancedMesh(g, new THREE.MeshLambertMaterial({ color: 0x9a948a }), R.length);
    const m = new THREE.Matrix4(), q = new THREE.Quaternion(), e = new THREE.Euler(), c = new THREE.Color();
    R.forEach(([x, z, y, s, r], i) => { e.set(0, r, 0); q.setFromEuler(e); m.compose(new THREE.Vector3(x, y + s * 0.15, z), q, new THREE.Vector3(s * 1.3, s, s * 1.1)); im.setMatrixAt(i, m); const k = 0.82 + ((i * 37) % 10) / 40; im.setColorAt(i, c.setRGB(k, k * 0.98, k * 0.94)); });
    im.castShadow = im.receiveShadow = true; this.root.add(im);
  }
  // deck curve mirrors tools/convert.py: (-55,70) -> (45,85) bulging +14 m in z; deck height = straight line between the rim heights
  buildLiberty(meta) {
    const A = [-55, 70], B = [45, 85], hf = this.hf, N = 24;
    const pts = [];
    for (let i = 0; i <= N; i++) { const u = i / N; pts.push([A[0] + (B[0] - A[0]) * u, A[1] + (B[1] - A[1]) * u + 14 * Math.sin(Math.PI * u)]); }
    const ya = meta.liberty ? meta.liberty.y0 : hf.at(pts[0][0], pts[0][1]), yb = meta.liberty ? meta.liberty.y1 : hf.at(pts[N][0], pts[N][1]);
    const deck = (i) => new THREE.Vector3(pts[i][0], ya + (yb - ya) * i / N + 0.1, pts[i][1]);
    const white = mat('#f7f4ec'), steel = mat('#dfe4e8');
    // single leaning pylon on the inside of the curve, near mid span
    const m = deck(8), tip = new THREE.Vector3(m.x + 2, m.y + 26, m.z - 10);
    const gy = hf.at(m.x + 1, m.z - 8);
    const base = new THREE.Vector3(m.x + 1, gy - 0.5, m.z - 8);
    // tapered mast standing on the gorge floor and leaning over the deck
    const dvec = new THREE.Vector3().subVectors(tip, base), mast = new THREE.Mesh(new THREE.CylinderGeometry(0.42, 1.0, dvec.length(), 8), white);
    mast.position.copy(base).addScaledVector(dvec, 0.5); mast.quaternion.setFromUnitVectors(new THREE.Vector3(0, 1, 0), dvec.clone().normalize()); this.root.add(mast);
    const foot = new THREE.Mesh(new THREE.CylinderGeometry(1.7, 2.3, 1.6, 8), mat('#cfc8b8')); foot.position.set(base.x, gy + 0.2, base.z); this.root.add(foot);
    for (let i = 2; i <= N - 2; i += 2) {
      const d = deck(i); d.z -= 0.0;
      const a = new THREE.Vector3(d.x, d.y + 1.05, d.z);
      const top = tip.clone().lerp(base, 0.02 + 0.5 * Math.abs(i / N - 0.4));
      this.root.add(tube(a, top, 0.06, steel));
    }
    this.root.traverse(o => { if (o.isMesh) { o.castShadow = true; o.frustumCulled = true; } });
  }
  update(px, pz) {}
}
