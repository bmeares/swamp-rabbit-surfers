// Registers the game's real glb models (PS2 trees + impostors, street furniture) with the distance-tiered instance field.
import * as THREE from 'three';
import { loadGLB, flatParts } from './models.js';
import { impostorMaterial } from './instfield.js';

export const SPECIES = ['crepe_myrtle', 'dogwood', 'loblolly_pine', 'red_maple', 'river_birch', 'southern_magnolia', 'willow_oak'];
// leaf tint per species (game world_builder CARD_TINT, lifted: the web materials multiply the olive atlas)
const TINT = { willow_oak: '#58703A', red_maple: '#6A7436', southern_magnolia: '#3E5630', loblolly_pine: '#465A33', crepe_myrtle: '#7C7A4A', dogwood: '#5E7440', river_birch: '#6E8440' };

export async function setupTrees(field, base, light) {
  const imp = await (await fetch(base + 'models/impostors.json')).json();
  const tl = new THREE.TextureLoader();
  await Promise.all(SPECIES.map(async (sp, i) => {
    const [g0, g1, tex] = await Promise.all([loadGLB('tree_' + sp + '_0'), loadGLB('tree_' + sp + '_1'), tl.loadAsync(base + 'models/imp_' + sp + '.webp')]);
    const p0 = flatParts(g0), p1 = flatParts(g1);
    const mat = p0[0].material;
    mat.color = new THREE.Color(TINT[sp]).lerp(new THREE.Color(1, 1, 1), 0.72); mat.side = THREE.DoubleSide;
    for (const p of p1) p.material = mat;
    tex.colorSpace = THREE.SRGBColorSpace; tex.flipY = false; tex.anisotropy = 4; tex.generateMipmaps = true; tex.minFilter = THREE.LinearMipmapLinearFilter;
    const quad = new THREE.PlaneGeometry(1, 1);
    const im = impostorMaterial(tex, imp[sp], light);
    im.uniforms.uLight = light;
    field.defineKind('tree' + i, {
      tint: true, castShadow: false,
      lods: [{ maxD: 38, cap: 500, cast: true, parts: p0 }, { maxD: 125, cap: 2200, parts: p1 }, { maxD: 700, cap: 9000, parts: [{ geometry: quad, material: im }] }],
    });
    imp[sp].mat = im;
  }));
  return imp;
}

export async function setupProps(field) {
  const kinds = [['lamp', [['prop_lamp_post_main_st', 75, 1200], ['prop_lamp_lod', 300, 3500]]],
    ['prop0', [['prop_bench', 110, 400]]], ['prop1', [['prop_sidewalk_planter', 110, 400]]], ['prop2', [['prop_trail_sign', 130, 200]]],
    ['prop3', [['prop_fire_hydrant', 90, 200]]], ['prop4', [['prop_bike_rack', 90, 200]]], ['prop5', [['prop_drinking_fountain', 110, 100]]]];
  await Promise.all(kinds.map(async ([id, lods]) => {
    const L = [];
    for (const [glb, maxD, cap] of lods) { const g = await loadGLB(glb); L.push({ maxD, cap, parts: flatParts(g) }); }
    field.defineKind(id, { lods: L });
  }));
}
