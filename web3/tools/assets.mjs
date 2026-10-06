// Optimise the game's real glbs for the web: prune, weld, meshopt-simplify to a budget, textures -> WebP (resized), meshopt-compress.
// usage: node tools/assets.mjs   -> writes web3/public/models/*.glb + models/manifest.json
import { NodeIO, Logger } from '@gltf-transform/core';
import { ALL_EXTENSIONS, EXTMeshoptCompression, EXTTextureWebP } from '@gltf-transform/extensions';
import { prune, dedup, weld, simplify, textureCompress, meshopt, resample, quantize, flatten, join, reorder, dequantize } from '@gltf-transform/functions';
import { MeshoptEncoder, MeshoptDecoder, MeshoptSimplifier } from 'meshoptimizer';
import sharp from 'sharp';
import crypto from 'node:crypto';
import fs from 'fs'; import path from 'path';

const ROOT = path.resolve(import.meta.dirname, '..', '..');
const G = ROOT + '/game/assets';
const OUT = ROOT + '/web3/public/models';
fs.mkdirSync(OUT, { recursive: true });
await MeshoptEncoder.ready; await MeshoptDecoder.ready; await MeshoptSimplifier.ready;

const io = new NodeIO().setLogger(new Logger(Logger.Verbosity.WARN)).registerExtensions(ALL_EXTENSIONS).registerDependencies({ 'meshopt.decoder': MeshoptDecoder, 'meshopt.encoder': MeshoptEncoder });

function tris(doc) { let t = 0; for (const m of doc.getRoot().listMeshes()) for (const p of m.listPrimitives()) t += (p.getIndices()?.getCount() ?? p.getAttribute('POSITION').getCount()) / 3; return t; }
const manifest = {};
const manifestFile = OUT + '/manifest.json';
const previous = fs.existsSync(manifestFile) ? JSON.parse(fs.readFileSync(manifestFile)) : {};

// job: {src, out, tris (target), tex (max px), keepAnims:[names], noTex, q}
async function run(j) {
  const src = j.src.startsWith('/') ? j.src : G + '/' + j.src;
  if (!fs.existsSync(src)) { console.log('MISSING', src); return; }
  const signature = crypto.createHash('sha256').update(fs.readFileSync(src)).update(JSON.stringify(j)).update(fs.readFileSync(import.meta.filename)).digest('hex');
  if (previous[j.out]?.signature === signature && fs.existsSync(OUT + '/' + j.out + '.glb')) { manifest[j.out] = previous[j.out]; return; }
  const doc = await io.read(src); doc.setLogger(new Logger(Logger.Verbosity.WARN));
  for (const n of doc.getRoot().listNodes()) if (/colonly|-col$/i.test(n.getName())) { const m = n.getMesh(); n.setMesh(null); n.dispose(); }
  await doc.transform(prune());
  const t0 = tris(doc);
  if (j.keepAnims) for (const a of doc.getRoot().listAnimations()) if (!j.keepAnims.includes(a.getName())) a.dispose();
  await doc.transform(prune(), dedup());
  if (j.noTex) for (const t of doc.getRoot().listTextures()) { for (const m of doc.getRoot().listMaterials()) { if (m.getBaseColorTexture() === t) m.setBaseColorTexture(null); if (m.getNormalTexture() === t) m.setNormalTexture(null); if (m.getEmissiveTexture() === t) m.setEmissiveTexture(null); if (m.getOcclusionTexture() === t) m.setOcclusionTexture(null); if (m.getMetallicRoughnessTexture() === t) m.setMetallicRoughnessTexture(null); } t.dispose(); }
  else {
    // only the base colour (and emissive if wanted) survive: normal + ORM are not used by the web materials
    for (const m of doc.getRoot().listMaterials()) { m.setNormalTexture(null); m.setOcclusionTexture(null); m.setMetallicRoughnessTexture(null); if (!j.emissive) { m.setEmissiveTexture(null); m.setEmissiveFactor([0, 0, 0]); } }
  }
  await doc.transform(prune());
  await doc.transform(weld());
  if (j.tris && t0 > j.tris) {
    const ratio = j.tris / t0;
    await doc.transform(simplify({ simplifier: MeshoptSimplifier, ratio, error: j.err ?? 0.02, lockBorder: !!j.lockBorder }));
  }
  if (j.tris && tris(doc) > j.tris * 1.25) {   // UV-island-limited meshes: sloppy (position clustering) fallback, per primitive
    const want = j.tris / tris(doc);
    for (const m of doc.getRoot().listMeshes()) for (const p of m.listPrimitives()) {
      const idx = p.getIndices(); if (!idx) continue;
      const pos = p.getAttribute('POSITION').getArray(); const ia = new Uint32Array(idx.getArray());
      if (ia.length < 900) continue;
      const target = Math.min(ia.length, Math.max(300, Math.floor(ia.length * want / 3) * 3));
      const [out] = MeshoptSimplifier.simplifySloppy(ia, new Float32Array(pos), 3, null, target, 0.08);
      idx.setArray(out.length < 65536 * 3 && idx.getArray() instanceof Uint16Array ? new Uint16Array(out) : new Uint32Array(out));
    }
  }
  if (!j.noTex && j.tex) await doc.transform(textureCompress({ encoder: sharp, targetFormat: 'webp', resize: [j.tex, j.tex], quality: j.q ?? 80, slots: /./ }));
  await doc.transform(resample(), prune());
  await doc.transform(meshopt({ encoder: MeshoptEncoder, level: 'high' }));
  const out = OUT + '/' + j.out + '.glb';
  await io.write(out, doc);
  const kb = fs.statSync(out).size / 1024 | 0;
  manifest[j.out] = { signature, kb, tris: Math.round(tris(doc)), from: Math.round(t0) };
  console.log(j.out.padEnd(34), String(Math.round(t0)).padStart(7), '->', String(Math.round(tris(doc))).padStart(6), 'tris', String(kb).padStart(6), 'KB');
}

const jobs = [];
for (const id of ['sofa','table','shelf','plant','rug','chair']) jobs.push({src:`v3/interiors/${id}.glb`,out:`interior_${id}`,tex:256});
// riders + vehicles carrying them (skinned, full animation sets trimmed to what the web game plays)
const RA = ['idle', 'walk', 'run', 'sprint', 'jump', 'pedal', 'coast', 'skate', 'fly'];
for (const r of ['casual', 'cycling', 'skater']) jobs.push({ src: `v2/rider/rider_${r}.glb`, out: `rider_${r}`, tris: 7000, tex: 256, keepAnims: RA });
jobs.push({ src: 'v2/vehicles/ebike.glb', out: 'ebike', tris: 4500, tex: 1024 });
jobs.push({ src: 'v2/vehicles/bike.glb', out: 'bike', tris: 4500, tex: 1024 });
jobs.push({ src: 'v2/vehicles/skates.glb', out: 'skates', tris: 2500, tex: 512 });
jobs.push({ src: 'v2/vehicles/jetpack.glb', out: 'jetpack', tris: 4000, tex: 512 });
jobs.push({ src: 'v2/vehicles/pedicab.glb', out: 'pedicab', tris: 2800, tex: 1024 });
// NPC bodies: near (real skinned, AnimationMixer) + far (baked into a vertex-animation texture at runtime)
const NA = ['idle', 'walk', 'run'];
for (const n of [['average', 'v2/npc/average.glb'], ['slim', 'v2/npc/slim.glb'], ['sturdy', 'v2/npc/sturdy.glb'], ['athletic', 'v2/npc/athletic.glb'], ['jogger', 'v2/rider/rider_jogger.glb'], ['casual', 'v2/rider/rider_casual.glb']]) {
  jobs.push({ src: n[1], out: `npc_${n[0]}_near`, tris: 4500, tex: 256, keepAnims: NA });
  jobs.push({ src: n[1], out: `npc_${n[0]}_far`, tris: 1100, tex: 256, keepAnims: NA, err: 0.05 });
}
// traffic (lod1 meshes are already ~4k tris) + transit
for (const v of ['sedan', 'small_suv', 'pickup', 'delivery_van']) jobs.push({ src: `v2/vehicles/${v}_lod1.glb`, out: `car_${v}`, tris: 2600, tex: 1024, q: 78 });
jobs.push({ src: 'v2/vehicles/greenlink_bus.glb', out: 'bus', tris: 6000, tex: 1024, err: 1 });
jobs.push({ src: 'v2/vehicles/trolley_lod1.glb', out: 'trolley', tris: 5000, tex: 1024 });
// PS2 trees: lod0 (with atlas), lod1 (geometry only), impostor sheet converted separately
for (const s of ['crepe_myrtle', 'dogwood', 'loblolly_pine', 'red_maple', 'river_birch', 'southern_magnolia', 'willow_oak']) {
  jobs.push({ src: `v2/foliage/ps2/${s}_medium.glb`, out: `tree_${s}_0`, tex: 512, q: 82 });
  jobs.push({ src: `v2/foliage/ps2/${s}_medium_lod1.glb`, out: `tree_${s}_1`, noTex: true });
}
// street props
for (const p of [['lamp_post_main_st', 2500], ['lamp_post_cobra', 2500], ['bench', 1800], ['sidewalk_planter', 1500], ['bus_stop_shelter', 3000], ['trail_sign', 800], ['bike_rack', 800], ['drinking_fountain', 900], ['traffic_signal', 1500], ['stop_sign', 500], ['fire_hydrant', 500], ['picnic_table', 900], ['trailhead_kiosk', 1500], ['mailbox_post', 300], ['park_sign', 800], ['gazebo', 3000], ['park_swing_set', 1500], ['playground_slide_tower', 2500], ['statue_shoeless_joe', 5000], ['statue_vardry_mcbee', 5000], ['statue_joel_poinsett', 5000], ['statue_charles_townes', 5000], ['statue_max_heller', 5000], ['sterling_high_memorial', 5000], ['trail_gate_bollards', 600], ['traffic_cone', 200], ['bcycle_station', 2500], ['picnic_shelter', 2500]])
  jobs.push({ src: `v2/props/${p[0]}.glb`, out: `prop_${p[0]}`, tris: p[1], tex: 256, q: 76 });
jobs.push({ src: 'v2/props/lamp_post_main_st.glb', out: 'prop_lamp_lod', tris: 350, tex: 64, q: 60 });
jobs.push({src:ROOT+'/assets-src/falls_district.glb',out:'lm_falls_district',tex:1024});
// hero landmarks
jobs.push({ src: 'v2/landmarks/liberty_bridge.glb', out: 'lm_liberty_bridge', tex: 1024 });
jobs.push({ src: 'v3/falls_core.glb', out: 'lm_falls_core', tris: 30000, tex: 2048, err: 0.03 });
for (const [id, t] of [['peace_center', 16000], ['rusty_the_rabbit', 6000], ['unity_park_bridge', 8000], ['unity_park_bridge_west', 6000], ['unity_park_observation_tower', 6000], ['unity_park_playground', 8000], ['unity_park_splash_pad', 3000], ['greenville_zoo_gate', 3000], ['fluor_field', 12000], ['sirrine_stadium', 8000], ['hughes_main_library', 6000], ['childrens_museum_upstate', 8000], ['upcountry_history_museum', 6000], ['greenville_county_museum_of_art', 6000], ['sigal_music_museum', 6000], ['hyatt_regency', 8000], ['hampton_station', 5000]])
  jobs.push({ src: `v2/landmarks/${id}.glb`, out: `lm_${id}`, tris: t * 2, tex: 1024, q: 78, err: 1 });
jobs.push({ src: 'v2/landmarks/springer_street_tunnel.glb', out: 'lm_springer_street_tunnel', tris: 5000, tex: 512, err: 0.03 });
// v3 hero facades (replace the extruded massing under them)
for (const id of ['falls_tower', 'city_hall', 'landmark_building', 'main_st_block', 'one_insignia', 'ubs_mcbee', 'westin_poinsett']) jobs.push({ src: `v3/heroes/${id}.glb`, out: `hero_${id}`, tris: 4000, tex: 512, emissive: false });

const native=JSON.parse(fs.readFileSync(ROOT+'/web3/public/data/native_scenery.json'));
for(const [id,source] of new Map(native.kits.map(k=>[k.id,k.source]))){
 jobs.push({src:source,out:'native_'+id,tex:512,emissive:true});
 const lower=source.replace('.glb','_lod1.glb');
 jobs.push({src:fs.existsSync(G+'/'+lower)?lower:source,out:'native_'+id+'_far',tris:700,tex:256,emissive:true});
}
for (const s of ['crepe_myrtle','dogwood','loblolly_pine','red_maple','river_birch','southern_magnolia','willow_oak']) jobs.push({src:`v2/foliage/${s}_medium.glb`,out:`tree_${s}_ultra`,tex:1024,emissive:false});
const only = process.argv[2];
let failed = false;
for (const j of jobs) { if (only === '--landmarks' && !j.out.startsWith('lm_')) continue; if (only && only !== '--landmarks' && !j.out.includes(only)) continue; try { await run(j); } catch (e) { failed = true; console.log('FAIL', j.out, e.message.slice(0, 200)); } }
const mf = OUT + '/manifest.json';
const old = fs.existsSync(mf) ? JSON.parse(fs.readFileSync(mf)) : {};
fs.writeFileSync(mf, JSON.stringify({ ...old, ...manifest }, null, 1));
let tot = 0; for (const f of fs.readdirSync(OUT)) if (f.endsWith('.glb')) tot += fs.statSync(OUT + '/' + f).size;
console.log('total glb MB', (tot / 1048576).toFixed(1));

if (failed) process.exit(1);
if (only === '--landmarks') process.exit(0);

// tree impostor sheets (8 azimuth x 2 elevation, 256x512 frames) -> webp + params
{
  const imp = {};
  for (const s of ['crepe_myrtle', 'dogwood', 'loblolly_pine', 'red_maple', 'river_birch', 'southern_magnolia', 'willow_oak']) {
    const base = G + `/v2/foliage/ps2/${s}_medium_impostor`;
    const j = JSON.parse(fs.readFileSync(base + '.json'));
    await sharp(base + '.png').webp({ quality: 80, alphaQuality: 90 }).toFile(OUT + `/imp_${s}.webp`);
    imp[s] = { h: j.tree_height_m, fw: j.frame_width_m, fh: j.frame_height_m, cy: j.center_height_m, cols: j.columns, rows: j.rows, az: j.azimuth_degrees, el: j.elevation_degrees };
  }
  fs.writeFileSync(OUT + '/impostors.json', JSON.stringify(imp));
  console.log('impostors ok');
}
