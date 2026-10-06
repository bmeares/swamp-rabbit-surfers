// Reproducible release: regenerate every runtime data file before bundling.
import { spawnSync } from 'node:child_process';
import fs from 'node:fs';
import crypto from 'node:crypto';
import path from 'node:path';
const root = path.resolve(import.meta.dirname, '../..');
const web = path.join(root, 'web3');
function run(bin, args, cwd = root) {
  const result = spawnSync(bin, args, { cwd, stdio: 'inherit' });
  if (result.error) throw result.error;
  if (result.status !== 0) process.exit(result.status || 1);
}
const fallsInputs=['game/data/falls_district.json','game/world/falls_district.gd','game/world/world_builder.gd','game/assets/v3/falls_core.glb','tools/bake_falls_web.gd','tools/bake_native_scenery.gd','game/assets/v3/heroes/falls_tower.glb','game/world/terrain.gd','game/assets/v2/landmarks/hampton_station.glb'];
const fallsSignature=crypto.createHash('sha256');for(const file of fallsInputs)fallsSignature.update(fs.readFileSync(path.join(root,file)));
const signature=fallsSignature.digest('hex'),stamp=path.join(root,'assets-src/falls_district.web.json');
if(!fs.existsSync(stamp)||JSON.parse(fs.readFileSync(stamp)).signature!==signature||!fs.existsSync(path.join(web,'public/data/falls_surfaces.json'))){
 const result=spawnSync('godot',['--headless','--path','game','--script','res://../tools/bake_falls_web.gd','--','--build-cache'],{cwd:root,env:{...process.env,XDG_DATA_HOME:'/tmp/srs-falls-web-bake'},stdio:'inherit'});
 if(result.status!==0)process.exit(result.status||1);
 fs.writeFileSync(stamp,JSON.stringify({signature}));
}
run(process.execPath,['web3/tools/native_assets.mjs']);
run('python3', ['tools/bake_landmark_bounds.py']);
for (const script of ['convert', 'ui_data', 'map_data', 'life_data', 'story_data', 'shops_data', 'bake_loop']) run('python3', [`web3/tools/${script}.py`]);
for (const script of ['bake_areas', 'bake_events']) run(process.execPath, [`web3/tools/${script}.mjs`]);
run(process.execPath, ['tools/assets.mjs'], web);
const names = ['wind_light', 'river_falls_near', 'river_falls_far', 'river_reach', 'bicycle_bell', 'coin_pickup', 'bird_cardinal_1'];
const audioDir = path.join(web, 'public/audio'); fs.mkdirSync(audioDir, { recursive: true });
const manifest = JSON.parse(fs.readFileSync(path.join(root, 'game/assets/v2/audio/manifest.json')));
const audio = {};
for (const name of names) {
  fs.copyFileSync(path.join(root, `game/assets/v2/audio/${name}.ogg`), path.join(audioDir, `${name}.ogg`));
  audio[name] = manifest[name];
}
fs.writeFileSync(path.join(audioDir, 'manifest.json'), JSON.stringify(audio));
const loadingDir=path.join(web,'public/ui/loading');fs.mkdirSync(loadingDir,{recursive:true});
for(const name of ['b7_falls_ultra','b7_unity_ultra','b7_mchan_ultra'])fs.copyFileSync(path.join(root,`game/ui/loading/${name}.png`),path.join(loadingDir,`${name}.png`));
run(process.execPath, ['node_modules/vite/bin/vite.js', 'build'], web);
