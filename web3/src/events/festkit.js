// Festival props in the procedural style kit (game/events/festival_props.gd, stylised): pop-up tents, food trucks, banners, stages, barricades, sculptures, stadium
// towers, ice-rink boards, wreaths, parade floats and the small crowd figures that man them. Every geometry is a merged BufferGeometry with the kit's attributes
// (color = linear vertex colour, aMask 1 = tinted by the instance colour, 3 = warm emissive that glows with U.uNight, aPart = 0), built once, drawn instanced.
// Local frame: y up, the FRONT of every prop faces +Z (place with yaw = atan2(fx, fz) for the direction the front should face); origin at the ground centre.
import * as THREE from 'three';
import { mergeGeometries } from 'three/examples/jsm/utils/BufferGeometryUtils.js';
import { paint, xf, PAL, personGeom } from '../kit.js';

const box = (w, h, d, hex, o = {}) => xf(paint(new THREE.BoxGeometry(w, h, d), hex, o.mask || 0, 0), o.x || 0, o.y || 0, o.z || 0, o.rx || 0, o.ry || 0, o.rz || 0);
const cyl = (rt, rb, h, hex, o = {}) => xf(paint(new THREE.CylinderGeometry(rt, rb, h, o.seg || 6), hex, o.mask || 0, 0), o.x || 0, o.y || 0, o.z || 0, o.rx || 0, o.ry || 0, o.rz || 0);
const sph = (r, hex, o = {}) => xf(paint(new THREE.IcosahedronGeometry(r, o.det ?? 1), hex, o.mask || 0, 0), o.x || 0, o.y || 0, o.z || 0, 0, 0, 0, o.sx || 1, o.sy || 1, o.sz || 1);
const pyr = (r, h, hex, o = {}) => xf(paint(new THREE.ConeGeometry(r, h, o.seg || 4, 1), hex, o.mask || 0, 0), o.x || 0, o.y || 0, o.z || 0, 0, o.ry ?? Math.PI / 4, 0);
const tor = (R, r, hex, o = {}) => xf(paint(new THREE.TorusGeometry(R, r, o.ts || 5, o.rs || 14), hex, o.mask || 0, 0), o.x || 0, o.y || 0, o.z || 0, o.rx || 0, o.ry || 0, o.rz || 0);
const merge = (l) => { const g = mergeGeometries(l, false); g.computeBoundingSphere(); g.computeBoundingBox(); return g; };
const WARM = '#ffdf9a', CREAM = '#f2ead6', CANVAS = '#f6f0e0', POLE = '#e6e3da', DARK = '#2b2f36';

// pop-up tent 3.5 x 3.5 m canopy (tinted), cream valance, front counter; style 'food' (pumpkins, cooler), 'art' (panels), 'market' (crates of produce)
export function tentGeom(style = 'food') {
  const L = [];
  for (const sx of [-1, 1]) for (const sz of [-1, 1]) L.push(cyl(.035, .04, 2.05, POLE, { x: sx * 1.6, z: sz * 1.6, y: 1.02 }));
  L.push(pyr(2.62, 1.0, '#ffffff', { y: 2.55, mask: 1 }));
  for (const [x, z, w, d] of [[0, 1.75, 3.5, .04], [0, -1.75, 3.5, .04], [1.75, 0, .04, 3.5], [-1.75, 0, .04, 3.5]]) L.push(box(w, .3, d, CREAM, { x, z, y: 2.0 }));
  L.push(box(3.0, .9, .7, PAL.wood, { z: 1.1, y: .45 }), box(3.06, .05, .76, CANVAS, { z: 1.1, y: .92 }));
  L.push(box(2.8, .9, .5, PAL.woodDark, { z: -1.2, y: .45 }));
  L.push(box(.22, .2, .22, WARM, { y: 1.95, mask: 3 }));
  L.push(box(.7, .8, .04, '#2f4640', { x: 1.9, z: 2.15, y: .42, rx: -.15 }), box(.5, .04, .04, '#f0e8d0', { x: 1.9, z: 2.17, y: .55 }), box(.4, .04, .04, '#f0e8d0', { x: 1.9, z: 2.17, y: .4 }));
  if (style === 'food') {
    for (const [x, s] of [[-1.0, .17], [-.55, .12], [.9, .15]]) L.push(sph(s, '#e8842a', { x, z: 1.1, y: .98 + s * .8, sy: .85 }));
    L.push(box(.6, .5, .5, '#48657a', { x: 1.0, z: -1.2, y: 1.13 }), box(.5, .12, .4, '#d94c3c', { x: -.9, z: -1.2, y: .98 }));
  } else if (style === 'art') {
    const cols = ['#d94f5a', '#3f8fb0', '#e7b93f', '#6aa66b', '#8b6bb5'];
    for (let i = 0; i < 5; i++) L.push(box(.5, .62 + (i % 2) * .16, .05, cols[i], { x: -1.2 + i * .6, z: -1.62, y: 1.0 + (i % 2) * .08 }));
    for (let i = 0; i < 3; i++) L.push(sph(.1, cols[(i + 2) % 5], { x: -.9 + i * .9, z: 1.1, y: 1.05, det: 0 }));
  } else {
    const prod = ['#d8482f', '#e9a53a', '#7fb04f', '#c9482f', '#f0c94d'];
    for (let i = 0; i < 5; i++) { const x = -1.2 + i * .6; L.push(box(.5, .16, .5, '#b78b58', { x, z: 1.1, y: 1.0 }), sph(.19, prod[i], { x, z: 1.1, y: 1.17, sy: .7, det: 1 })); }
  }
  return merge(L);
}
// festival food truck (long side on X, serving window on +Z)
export function truckGeom() {
  const L = [box(4.4, 2.3, 2.6, '#fff', { x: .8, y: 1.55, mask: 1 }), box(1.7, 1.75, 2.45, '#fff', { x: -2.35, y: 1.28, mask: 1 }), box(1.1, .6, 2.42, PAL.glass, { x: -2.9, y: 1.85 }), box(6.2, .22, 2.5, DARK, { x: 0, y: .4 })];
  L.push(box(2.6, .9, .05, WARM, { x: .9, y: 1.85, z: 1.31, mask: 3 }), box(3.0, .08, 1.0, '#fff', { x: .9, y: 2.45, z: 1.75, rx: .28, mask: 1 }), box(3.2, .34, .04, CREAM, { x: .9, y: 2.72, z: 1.33 }));
  L.push(box(.8, .6, .04, '#2b3a36', { x: 2.55, y: 1.6, z: 1.31 }), box(1.1, .3, .9, '#c9c6bd', { x: 0, y: 2.85 }), box(.06, 1.0, .06, POLE, { x: -.5, y: 1.95, z: 2.2 }), box(.06, 1.0, .06, POLE, { x: 2.3, y: 1.95, z: 2.2 }));
  for (const x of [-2.4, 1.6]) for (const s of [-1, 1]) L.push(cyl(.48, .48, .3, PAL.tyre, { x, z: s * 1.1, y: .48, rx: Math.PI / 2, seg: 9 }));
  return merge(L);
}
// street-pole banner: pole, crossarm and a hanging pennant (tinted) with gold trim
export function bannerGeom() {
  return merge([cyl(.05, .07, 5.2, PAL.metal, { y: 2.6 }), box(1.25, .06, .06, PAL.metal, { y: 4.92 }), box(.9, 2.9, .03, '#fff', { y: 3.4, z: .06, mask: 1 }), box(.9, .14, .04, '#e5b649', { y: 4.78, z: .07 }), box(.9, .14, .04, '#e5b649', { y: 2.06, z: .07 }),
    box(.42, .42, .04, CREAM, { y: 3.6, z: .08, rz: Math.PI / 4 }), box(.2, .2, .05, '#fff', { y: 3.6, z: .09, rz: Math.PI / 4, mask: 1 })]);
}
// stage 12 x 8 m: deck, truss towers, roof, rear wall with a tinted banner, coloured light cans (emissive), speaker stacks
export function stageGeom() {
  const L = [box(12, 1.0, 8, '#383a44', { y: .5 }), box(12.2, .06, 8.2, '#54525d', { y: 1.02 }), box(1.6, .8, 1.4, '#54525d', { x: 5.6, y: .4, z: 4.6 }), box(1.6, .5, 1.0, '#54525d', { x: 5.6, y: .25, z: 5.6 })];
  for (const s of [-1, 1]) L.push(box(.3, 6.4, .3, PAL.metal, { x: s * 5.9, y: 4.2, z: -3.5 }), box(1.3, 2.7, 1.1, '#1f2024', { x: s * 6.5, y: 2.35, z: 2.0 }), box(1.1, .5, .8, '#1f2024', { x: s * 3.2, y: 1.3, z: 3.6, rx: .35 }));
  L.push(box(12.2, .36, .36, PAL.metal, { y: 7.4, z: -3.5 }), box(12.6, .2, 5.2, '#2a2c33', { y: 7.7, z: -1.0, rx: .08 }), box(11.6, 4.8, .16, '#25262d', { y: 3.7, z: -3.9 }), box(9.6, 2.5, .06, '#fff', { y: 4.4, z: -3.78, mask: 1 }));
  L.push(box(9.6, .16, .07, '#e5b649', { y: 5.7, z: -3.76 }), box(9.6, .16, .07, '#e5b649', { y: 3.1, z: -3.76 }));
  L.push(box(11.4, .28, .32, PAL.metal, { y: 6.35, z: 2.3 }));
  const cans = ['#ffb35c', '#ff6f91', '#7fd8ff', '#c69bff', '#ffe27a', '#8dffb0'];
  for (let i = 0; i < 6; i++) L.push(box(.42, .34, .5, cans[i], { x: -5 + i * 2, y: 6.1, z: 2.3, mask: 3 }));
  for (let i = 0; i < 4; i++) L.push(box(.4, .3, .4, WARM, { x: -4.4 + i * 2.9, y: 7.1, z: -3.2, mask: 3 }));
  return merge(L);
}
// road-closed barricade: striped boards on A-frame legs
export function barrierGeom() {
  const L = [];
  for (const y of [.55, .9]) for (let i = 0; i < 6; i++) L.push(box(.42, .28, .06, i % 2 ? '#d9d5c8' : '#cf4a3f', { x: -1.05 + i * .42, y }));
  for (const s of [-1, 1]) L.push(box(.08, 1.2, .08, PAL.metal, { x: s * 1.15, y: .6, z: .22, rx: -.22 }), box(.08, 1.2, .08, PAL.metal, { x: s * 1.15, y: .6, z: -.22, rx: .22 }));
  L.push(box(.5, .16, .06, '#f2c230', { x: 0, y: 1.32, mask: 3 }));
  return merge(L);
}
export function pedestalGeom() {
  return merge([box(.95, 1.0, .95, '#e9e4d6', { y: .5 }), box(1.05, .1, 1.05, '#d8d2c2', { y: 1.05 }),
    xf(paint(new THREE.TorusKnotGeometry(.5, .13, 44, 6, 2, 3), '#ffffff', 1, 0), 0, 2.05, 0, .3, .2, 0), sph(.2, '#e7b93f', { y: 2.75, det: 1 })]);
}
export function towerGeom() {   // stadium light tower 30 m, head faces +Z
  const L = [cyl(.34, .55, 30, '#8f9398', { y: 15, seg: 8 }), box(5.4, 3.0, .35, '#a9adb3', { y: 30.3, z: .1 })];
  for (let i = 0; i < 4; i++) for (let j = 0; j < 3; j++) L.push(box(.9, .7, .1, '#fffbe8', { x: -2 + i * 1.33, y: 29.4 + j * .82, z: .32, mask: 3 }));
  return merge(L);
}
export function wreathGeom() {
  const L = [tor(.36, .075, '#2e6b30', { rs: 12 }), box(.26, .1, .06, '#c8352d', { y: -.36, z: .07, rz: .6 }), box(.26, .1, .06, '#c8352d', { y: -.36, z: .07, rz: -.6 }), sph(.05, '#c8352d', { y: -.36, z: .08, det: 0 })];
  for (let i = 0; i < 7; i++) { const a = i / 7 * 6.283; L.push(sph(.035, WARM, { x: Math.cos(a) * .36, y: Math.sin(a) * .36, z: .07, det: 0, mask: 3 })); }
  return merge(L);
}
export function floatGeom() {   // parade float 3 x 7 m (front +Z), tinted skirt, lit evergreen with poinsettias
  const L = [box(3.0, .5, 7, '#fff', { y: .78, mask: 1 }), box(3.06, .14, 7.06, '#e5b649', { y: 1.1 }), box(3.0, .12, 7, DARK, { y: .48 }), box(2.6, .1, 6.6, '#f4efe2', { y: 1.2 })];
  for (const z of [-2.3, 2.3]) for (const s of [-1, 1]) L.push(cyl(.5, .5, .3, PAL.tyre, { x: s * 1.3, z, y: .5, rx: 0, rz: Math.PI / 2, seg: 9 }));
  L.push(pyr(1.4, 2.4, '#2f6b3c', { y: 2.5, z: -.3, seg: 8, ry: 0 }), pyr(1.05, 2.0, '#2f6b3c', { y: 3.6, z: -.3, seg: 8, ry: 0 }), pyr(.7, 1.5, '#2f6b3c', { y: 4.6, z: -.3, seg: 8, ry: 0 }), sph(.24, '#f5d55a', { y: 5.55, z: -.3, mask: 3 }));
  for (let i = 0; i < 14; i++) { const a = i * 2.4, h = 1.6 + (i % 5) * .6, r = 1.25 - h * .18; L.push(sph(.09, i % 2 ? '#ffe29a' : '#ff8f7a', { x: Math.cos(a) * r, y: h + 1.0, z: -.3 + Math.sin(a) * r, det: 0, mask: 3 })); }
  for (const [x, z] of [[-1.1, 2.4], [1.1, 2.5], [-1.0, -2.8], [1.05, -2.9], [0, 2.9], [-1.15, .4], [1.15, 0]]) L.push(sph(.3, '#c0392b', { x, z, y: 1.42, sy: .5 }), sph(.09, '#f2d15b', { x, z, y: 1.55, det: 0 }));
  L.push(box(3.0, 1.3, .1, '#fff', { y: 1.95, z: 3.5, mask: 1 }), box(2.6, .1, .12, '#e5b649', { y: 2.5, z: 3.5 }));
  return merge(L);
}
// a static figure (kit personGeom) with an optional held instrument; shirt tint = instance colour
export function figureGeom(instrument = 0) {
  const L = [personGeom()];
  if (instrument === 1) L.push(cyl(.06, .06, .8, '#d9b04a', { x: .26, y: 1.15, z: .22, rz: .25, rx: 1.0 }), cyl(.11, .06, .16, '#d9b04a', { x: .3, y: .8, z: .42, rx: 1.0 }));
  if (instrument === 2) L.push(box(.3, .34, .08, '#a8532d', { x: .1, y: 1.0, z: .22, rx: .3 }), box(.06, .7, .05, '#4a3428', { x: .3, y: 1.2, z: .26, rz: -.5, rx: .3 }));
  if (instrument === 3) L.push(cyl(.25, .25, .06, '#f0ede4', { y: 1.08, z: .32, rx: 1.3 }), cyl(.02, .02, .5, '#f0ede4', { x: .3, y: 1.35, z: .2 }));
  return merge(L);
}
export function poleGeom() { return merge([cyl(.05, .07, 5.4, PAL.metal, { y: 2.7 }), box(.28, .12, .28, WARM, { y: 5.45, mask: 3 })]); }
// ice rink 30 x 15 m: white boards with a red rail, the ice, four corner lamps (emissive)
export function rinkGeom() {
  const L = [box(29.8, .06, 14.8, '#e6f5ff', { y: .05 })];
  for (const [w, d, x, z] of [[30, .14, 0, 7.5], [30, .14, 0, -7.5], [.14, 15, 15, 0], [.14, 15, -15, 0]]) L.push(box(w, 1.05, d, '#f4f2ea', { x, z, y: .55 }), box(w + (w > d ? 0 : .06), .1, d + (d > w ? 0 : .06), '#cf4a3f', { x, z, y: 1.1 }));
  for (const sx of [-1, 1]) for (const sz of [-1, 1]) L.push(cyl(.07, .09, 4.4, PAL.metal, { x: sx * 15.3, z: sz * 7.8, y: 2.2 }), box(.5, .22, .5, WARM, { x: sx * 15.3, z: sz * 7.8, y: 4.5, mask: 3 }));
  L.push(box(3.4, 2.4, 2.2, '#e6ded0', { x: 12, z: 10.6, y: 1.2 }), box(3.6, .2, 2.4, '#8a3a35', { x: 12, z: 10.6, y: 2.5 }), box(2.2, .8, .05, WARM, { x: 12, z: 9.5, y: 1.55, mask: 3 }));
  return merge(L);
}
export const PALETTES = {
  food: ['#d4622e', '#b8452c', '#e0a537', '#7f9c48', '#f0e2c2', '#a3532f'],
  art: ['#f6f0e0', '#f0e6cf', '#ede4d0', '#d9e6e4', '#f2e0d6'],
  market: ['#5f9a4a', '#f6f0e0', '#e0a537', '#cf5548', '#f6f0e0'],
  truck: ['#c95b43', '#3f9aa5', '#e9b84a', '#7c9b4a', '#b0604a', '#5d6b7a'],
  banner: ['#c95b43', '#3f9aa5', '#e9b84a', '#5f9a4a', '#8b6bb5'],
  float: ['#b03a2e', '#2e7f8c', '#3f7f52', '#8f5aa8', '#c98a2e', '#a83a5a'],
  fig: ['#c85b45', '#d6a15e', '#4f7b8e', '#779762', '#e8d6ae', '#8a6b95'],
};
