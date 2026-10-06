// Hero landmarks, procedural: the Liberty Bridge pylon + cables over the Reedy River Falls gorge, plus a few park accents.
import * as THREE from 'three';
import { loadGLB } from './models.js';
import {U} from './materials.js';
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
    this.scene = scene; this.hf = hf; this.meta = meta; this.live = new Map(); this.failed = new Set(); this.loading = 0;
    this.root = new THREE.Group(); scene.add(this.root);
    this.bridge = new THREE.Group(); this.root.add(this.bridge);
    this.fallsPaths=new THREE.Group();this.root.add(this.fallsPaths);
    this.buildFallsWalks(meta);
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
  buildFallsWalks(meta) {
    for (const walk of meta.falls_walks || []) {
      if (!walk.visible) continue;
      const positions=[];
      const points=walk.points;
      const edges=points.map((p,i)=>{
        const a=points[Math.max(0,i-1)],b=points[Math.min(points.length-1,i+1)];
        const dx=b[0]-a[0],dz=b[2]-a[2],length=Math.hypot(dx,dz)||1,h=walk.width/2;
        return [[p[0]-dz/length*h,p[1],p[2]+dx/length*h],[p[0]+dz/length*h,p[1],p[2]-dx/length*h]];
      });
      for(let i=1;i<edges.length;i++) {
        const [a,b]=edges[i-1],[c,d]=edges[i];
        positions.push(...a,...c,...b,...b,...c,...d);
      }
      const g=new THREE.BufferGeometry();g.setAttribute('position',new THREE.Float32BufferAttribute(positions,3));g.computeVertexNormals();
      const m=new THREE.Mesh(g,new THREE.MeshStandardMaterial({color:'#d7d4c8',roughness:.92,side:THREE.DoubleSide}));
      m.receiveShadow=true;this.fallsPaths.add(m);
    }
  }
  update(px, pz) {
    for (const l of this.meta.lm_models || []) {
      const distance = Math.hypot(px - l.x, pz - l.z);
      const live = this.live.get(l.id);
      if (live) { live.visible = distance < 850; continue; }
      if (distance > 650 || this.failed.has(l.id) || this.loading >= 2) continue;
      this.failed.add(l.id); this.loading++;
      loadGLB(l.model).then(gltf => {
        const model = gltf.scene.clone(true), pivot = new THREE.Group();
        pivot.rotation.y = -l.h * Math.PI / 180;
        pivot.position.set(l.world_space?0:l.x, l.fixed_y ?? this.hf.at(l.x, l.z), l.world_space?0:l.z);
        if(l.matrix){pivot.matrix.fromArray(l.matrix);pivot.matrixAutoUpdate=false;}
        if(l.id==='falls_park')U.uFallsReady.value=1;
        if(l.id==='falls_district')this.fallsPaths.visible=false;
        if (l.id === 'liberty_bridge') {
          pivot.position.y = this.meta.liberty.origin_y;
          model.position.y = 5.7;
          model.rotation.z = this.meta.liberty.angle;
          this.bridge.visible = false;
        }
        model.traverse(o => { if (o.isMesh) { o.castShadow = o.receiveShadow = true; } });
        pivot.add(model); this.root.add(pivot); this.live.set(l.id, pivot);
      }).catch(error => console.warn('landmark', l.id, error)).finally(() => { this.loading--; });
    }
  }
}
