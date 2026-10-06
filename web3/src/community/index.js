import * as THREE from 'three';
import data from '../../../game/data/community.json' with { type: 'json' };
import { labelSprite } from '../story/markers.js';
import { state, stage, act } from './state.js';

export class Community {
  constructor(story) {
    this.S = story; this.data = data; this.root = new THREE.Group();
    story.scene.add(this.root); this.crops = new Map(); this.litter = new Map(); this.built = false;
    story.ui.addMapMarkers(() => [{ id: 'mchan_garden', x: data.center[0], z: data.center[1], label: data.name, kind: 'quest' }]);
    story.ui.addSetting({ tab: 'Game', type: 'action', label: 'Visit McHan Street garden', where: 'pause', fn: () => { story.ui.resume(); story.ui.travel(data.center[0], 896, data.name); } });
  }
  get st() { return state(this.S.save.mod('community', {})); }
  build() {
    const S = this.S;
    const box = (group, size, color, x, y, z) => {
      const m = new THREE.Mesh(new THREE.BoxGeometry(...size), new THREE.MeshLambertMaterial({ color }));
      m.position.set(x, y, z); m.castShadow = m.receiveShadow = true; group.add(m); return m;
    };
    for (const p of data.plots) {
      const [x, z] = p.xz, y = S.groundAt(x, z), g = new THREE.Group(); g.position.set(x, y, z); this.root.add(g);
      box(g, [2.8, .25, 1.8], 0x503724, 0, .12, 0);
      for (const side of [-1, 1]) { box(g, [3, .35, .12], 0xa28459, 0, .18, side * .96); box(g, [.12, .35, 2], 0xa28459, side * 1.45, .18, 0); }
      const crops = new THREE.Group(); g.add(crops); this.crops.set(p.id, crops);
      for (const dx of [-.8, 0, .8]) for (const dz of [-.4, .4]) {
        box(crops, [.13, .6, .13], 0x526f38, dx, .52, dz);
        box(crops, [.4, .22, .3], p.crop === 'Sunflowers' ? 0xe7ba48 : 0x789d43, dx, .8, dz);
      }
    }
    for (const p of data.litter) {
      const [x, z] = p.xz;
      const m = box(this.root, [.24, .15, .32], 0xe6dabb, x, S.groundAt(x, z) + .09, z);
      m.rotation.y = x; this.litter.set(p.id, m);
    }
    if (typeof document !== 'undefined') {
    const sign = new THREE.Sprite(new THREE.SpriteMaterial({ map: labelSprite('McHan Street Garden · F / Use', 'gold'), depthWrite: false }));
    sign.scale.set(7, 1, 1);
    sign.position.set(data.center[0], S.groundAt(...data.center) + 2.5, data.center[1]); this.root.add(sign);
    }
    this.built = true;
  }
  update(dt, player) {
    const s = this.st; s.elapsed += dt;
    const near = Math.hypot(player.pos.x - data.center[0], player.pos.z - data.center[1]) < 180;
    if (near && !this.built) this.build();
    this.root.visible = near;
    if (!near || !this.built) return;
    for (const [id, m] of this.litter) m.visible = !s.picked.includes(id);
    for (const [id, m] of this.crops) { const k = stage(s, id, data); m.visible = k !== 'plant'; m.scale.y = k === 'harvest' ? 1 : .45; }
  }
  scan(p) {
    if (p.mode !== 'walk') return null;
    const s = this.st;
    const candidates = [...data.plots, ...data.litter.filter(l => !s.picked.includes(l.id))];
    candidates.sort((a, b) => Math.hypot(a.xz[0] - p.pos.x, a.xz[1] - p.pos.z) - Math.hypot(b.xz[0] - p.pos.x, b.xz[1] - p.pos.z));
    const target = candidates.find(t => Math.hypot(t.xz[0] - p.pos.x, t.xz[1] - p.pos.z) < data.radius && Math.abs(this.S.groundAt(...t.xz) - p.pos.y) < 3);
    if (!target) return null;
    const k = target.crop ? stage(s, target.id, data) : 'pickup';
    const text = k === 'grow' ? `${target.crop}: growing (${Math.ceil(data.grow_seconds - (s.elapsed - s.plots[target.id].watered))}s)` : k === 'pickup' ? `Pick up litter (+${data.litter_bucks} Rabbit Bucks)` : `${k[0].toUpperCase() + k.slice(1)} ${target.crop.toLowerCase()}`;
    return { kind: 'community', id: target.id, text };
  }
  act(t) {
    const result = act(this.st, t.id, data); if (!result) return;
    if (result.bucks) this.S.save.addBucks(result.bucks);
    if (result.kind) this.S.minigames?.note(result.kind, t.id);
    this.S.commit(result.text + (result.bucks ? ` +${result.bucks} Rabbit Bucks` : ''));
  }
}
