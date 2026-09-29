// Registers the procedural kit (trees, shrubs, street furniture) with the distance-tiered instance field.
import { carGeom, treeLods, shrubLods, lampGeom, lampGeomLow, benchGeom, planterGeom, trailSignGeom, hydrantGeom, bikeRackGeom, fountainGeom, trashGeom, signalGeom, TREE_H } from './kit.js';
import { kitMaterial } from './materials.js';

export const SPECIES = 8;
export const TREE_HEIGHTS = TREE_H.concat([1.6]);

export function setupTrees(field) {
  const mat = kitMaterial();
  for (let sp = 0; sp < 7; sp++) {
    const [a, b, c] = treeLods(sp);
    field.defineKind('tree' + sp, { tint: true, lods: [
      { maxD: 42, cap: 500, cast: true, parts: [{ geometry: a, material: mat }] },
      { maxD: 150, cap: 2200, parts: [{ geometry: b, material: mat }] },
      { maxD: 720, cap: 9000, parts: [{ geometry: c, material: mat }] }] });
  }
  const [s0, s1] = shrubLods();
  field.defineKind('tree7', { tint: true, lods: [{ maxD: 60, cap: 800, parts: [{ geometry: s0, material: mat }] }, { maxD: 220, cap: 2000, parts: [{ geometry: s1, material: mat }] }] });
}

export function setupProps(field) {
  const mat = kitMaterial();
  const def = (id, lods) => field.defineKind(id, { lods: lods.map(([g, maxD, cap, cast]) => ({ maxD, cap, cast, parts: [{ geometry: g, material: mat }] })) });
  def('lamp', [[lampGeom(), 80, 1200, false], [lampGeomLow(), 300, 3500]]);
  def('prop0', [[benchGeom(), 110, 400]]); def('prop1', [[planterGeom(), 110, 400]]); def('prop2', [[trailSignGeom(), 130, 200]]);
  def('prop3', [[hydrantGeom(), 90, 200]]); def('prop4', [[bikeRackGeom(), 90, 200]]); def('prop5', [[fountainGeom(), 110, 100]]); def('prop6', [[trashGeom(), 90, 300]]);
  for (let t = 0; t < 4; t++) field.defineKind('pcar' + t, { tint: true, lods: [{ maxD: 55, cap: 300, parts: [{ geometry: carGeom(t, 1), material: mat }] }, { maxD: 330, cap: 2400, parts: [{ geometry: carGeom(t, 2), material: mat }] }] });
  def('signal', [[signalGeom(), 200, 200, false]]);
}
