// Festival crowds for the crowd module (the hook in crowd.js: `crowd.setZone(id, zone)`, `crowd.clearZone(id)`, agents with mode 'zone').
// A zone is an area where extra pedestrians gather while an event is on. The census (2 Hz, from crowd.doCensus) keeps the count near the rider at the zone's target and
// spawns / retires them beyond sight; each agent is stepped here (`stepZone`). Kinds:
//   path  a closed street (Fall for Greenville, Artisphere, Christmas Parade, Saturday Market): strollers between the two tent rows, browsers at the tents,
//         and audiences in front of the stages (`stages`: {x, z, fx, fz} with the front direction), families with a child
//   disc  a point event (Jazz Fest, Drive game night, Ice on Main, New Year): an audience arc in front of `focus` when there is a stage, else a ring round the centre
//   rink  skaters circling an ice rink (`rect`: centre, half sizes) + spectators at the boards
//   deck  New Year on the Liberty Bridge: people along the deck facing the fireworks
// zone = { id, kind, density, path (Float64Array flat x,z), width, center [x,z], radius, stages [], focus {x,z,fx,fz}, rect {cx,cz,hw,hh}, base (agent count for disc/deck), skaters, ended }
import { POSE } from '../life/people.js';

const rr = (a, b, r) => a + (b - a) * r;
const wrap = (a) => Math.atan2(Math.sin(a), Math.cos(a));
export const SPAWN_R = 165, KEEP_R = 215;

export function prepareZone(z) {
  if (z.path && z.path.length >= 4) {
    const n = z.path.length / 2, cum = new Float64Array(n); for (let i = 1; i < n; i++) cum[i] = cum[i - 1] + Math.hypot(z.path[i * 2] - z.path[i * 2 - 2], z.path[i * 2 + 1] - z.path[i * 2 - 1]);
    z.cum = cum; z.len = cum[n - 1];
  }
  return z;
}
// position + unit direction at arc length s
export function pathAt(z, s) {
  const p = z.path, cum = z.cum, n = cum.length; s = Math.max(0, Math.min(z.len, s));
  let lo = 0, hi = n - 1; while (hi - lo > 1) { const m = (lo + hi) >> 1; if (cum[m] <= s) lo = m; else hi = m; }
  const ax = p[lo * 2], az = p[lo * 2 + 1], bx = p[hi * 2], bz = p[hi * 2 + 1], l = cum[hi] - cum[lo] || 1e-6, u = (s - cum[lo]) / l, dx = (bx - ax) / l, dz = (bz - az) / l;
  return [ax + (bx - ax) * u, az + (bz - az) * u, dx, dz];
}
// nearest arc length + distance to the path from (x, z)
export function nearestOnPath(z, x, y) {
  const p = z.path, n = z.cum.length; let best = 1e18, bs = 0;
  for (let i = 0; i < n - 1; i++) {
    const ax = p[i * 2], az = p[i * 2 + 1], dx = p[i * 2 + 2] - ax, dz = p[i * 2 + 3] - az, l2 = dx * dx + dz * dz || 1e-9, u = Math.max(0, Math.min(1, ((x - ax) * dx + (y - az) * dz) / l2)), d = (ax + dx * u - x) ** 2 + (az + dz * u - y) ** 2;
    if (d < best) { best = d; bs = z.cum[i] + Math.sqrt(l2) * u; }
  }
  return [bs, Math.sqrt(best)];
}
const deckPt = (u, bulge) => [-55 + 100 * u, 70 + 15 * u + 14 * Math.sin(Math.PI * u)];   // web3 Liberty Bridge deck curve (landmarks.js)

function factor(crowd) { return (crowd.quality === 'Low' || crowd.mobile ? (crowd.mobile ? 0.55 : 0.5) : 1) * Math.min(1, (crowd.weatherCrowd ?? 1) + 0.25); }

export function zoneTarget(crowd, z, px, pz) {
  const f = factor(crowd);
  if (z.kind === 'path') {
    const [s, d] = nearestOnPath(z, px, pz); if (d > 250) return { n: 0 };
    const a = Math.max(0, s - SPAWN_R), b = Math.min(z.len, s + SPAWN_R);
    return { n: Math.round((b - a) * 0.42 * z.density * f), a, b };
  }
  const d = Math.hypot(px - z.center[0], pz - z.center[1]);
  if (d > (z.radius || 60) + SPAWN_R) return { n: 0 };
  return { n: Math.round(z.base * f) };
}

function spawnOne(crowd, z, px, pz, tg) {
  const r = () => crowd.rand();
  let x, zz, type = 'walker', st = 'walk', focus = null;
  if (z.kind === 'rink') {
    const th = r() * 6.283; type = 'skater'; x = z.rect.cx + Math.cos(th) * z.rect.hw * 0.8; zz = z.rect.cz + Math.sin(th) * z.rect.hh * 0.8; st = 'skate';
  } else if (z.kind === 'path') {
    const s = rr(tg.a, tg.b, r()), [cx, cz, dx, dz] = pathAt(z, s), lat = rr(-1, 1, r()) * Math.min(4.6, z.width * 0.42);
    x = cx - dz * lat; zz = cz + dx * lat;
    if (z.stages && z.stages.length && r() < 0.32) { const S = z.stages[(r() * z.stages.length) | 0]; if (Math.hypot(S.x - px, S.z - pz) < SPAWN_R + 30) { const d = rr(9, 21, r()), w = rr(-7, 7, r()); x = S.x + S.fx * d - S.fz * w; zz = S.z + S.fz * d + S.fx * w; st = 'watch'; focus = S; } }
  } else if (z.kind === 'deck') {
    const u = rr(0.06, 0.94, r()), [bx, bz] = deckPt(u), off = rr(-2.2, 2.2, r()); x = bx; zz = bz + off; st = 'watch';
  } else {
    const c = z.center; let a, d;
    if (z.focus) { const F = z.focus, base = Math.atan2(F.fz, F.fx); a = base + rr(-0.8, 0.8, r()); d = rr(9, 9 + 2.6 * 3, r()); x = F.x + Math.cos(a) * d; zz = F.z + Math.sin(a) * d; st = 'watch'; focus = F; }
    else { a = r() * 6.283; d = z.ring ? rr(z.ring[0], z.ring[1], r()) : rr(13, 25, r()); x = c[0] + Math.cos(a) * d; zz = c[1] + Math.sin(a) * d; st = r() < 0.5 ? 'stroll' : 'watch'; }
  }
  if (Math.hypot(x - px, zz - pz) > SPAWN_R + 20) return 0;
  if (z.kind !== 'rink' && !crowd.walkable(x, zz)) return 0;
  const ag = crowd.agent(type, 'fest', x, zz);
  ag.mode = 'zone'; ag.zone = z; ag.zs = st; ag.zt = r() * 3; ag.gx = x; ag.gz = zz; ag.v0 = type === 'skater' ? rr(2.4, 3.6, r()) : rr(0.85, 1.35, r()); ag.dirS = r() < 0.5 ? 1 : -1; ag.gy = 0; ag.gt = 0; ag.wait = r() * 4;
  if (z.kind === 'deck') { const y0 = (crowd.ctx.meta && crowd.ctx.meta.liberty) ? crowd.ctx.meta.liberty.y0 + 0.5 : 0; ag.gy = y0; ag.y = y0; ag.gInit = 0; }
  if (ag.zs === 'watch') { ag.focus = focus || z.focus || null; ag.pose = POSE.IDLE; }
  if (type === 'skater') { ag.ang = Math.atan2((zz - z.rect.cz) / z.rect.hh, (x - z.rect.cx) / z.rect.hw); ag.rad = rr(0.45, 0.95, r()); }
  if (type === 'walker' && st === 'walk' && r() < 0.1 && z.kind === 'path') { ag.type = 'parent'; ag.shape = ag.shape === 4 || ag.shape === 5 ? 1 : ag.shape; ag.v0 = rr(0.8, 1.0, r()); crowd.addKid(ag); ag.kid.mode = 'follow'; }
  z.agents.add(ag); return 1 + (ag.kid ? 1 : 0);
}

export function zoneCensus(crowd, px, pz) {
  for (const z of crowd.zones.values()) {
    if (!z.agents) z.agents = new Set();
    for (const ag of z.agents) if (ag.dead) z.agents.delete(ag);
    if (z.ended) { if (!z.agents.size) crowd.zones.delete(z.id); continue; }
    const tg = zoneTarget(crowd, z, px, pz), cap = Math.round((crowd.quality === 'Low' ? 60 : 150) * (crowd.mobile ? 0.6 : 1));
    const want = Math.min(tg.n, cap); let have = 0;
    for (const ag of z.agents) { if (Math.hypot(ag.x - px, ag.z - pz) > KEEP_R) { crowd.kill(ag); z.agents.delete(ag); } else have += 1 + (ag.kid ? 1 : 0); }
    let tries = 30; z.first = true;
    while (have < want && tries-- > 0) have += spawnOne(crowd, z, px, pz, tg);
    if (have > want + 6) { let extra = have - want; for (const ag of z.agents) { if (extra <= 0) break; if (Math.hypot(ag.x - px, ag.z - pz) > 45) { extra -= 1 + (ag.kid ? 1 : 0); crowd.kill(ag); z.agents.delete(ag); } } }
  }
}
export function endZone(crowd, id) {
  const z = crowd.zones.get(id); if (!z) return;
  z.ended = true; if (!z.agents) { crowd.zones.delete(id); return; }
  for (const ag of z.agents) { if (ag.dead) continue; ag.zs = 'leave'; ag.leaveT = 6 + crowd.rand() * 14; const a = crowd.rand() * 6.283; ag.gx = ag.x + Math.cos(a) * 60; ag.gz = ag.z + Math.sin(a) * 60; ag.wait = 0; }
}

export function stepZone(crowd, ag, dt) {
  const z = ag.zone; if (!z) { crowd.kill(ag); return; }
  if (z.kind === 'pack') { z.stepAgent(crowd, ag, dt); return; }   // a group-ride member (events/rides.js)
  const walkTo = (gx, gz, sp) => {
    const dx = gx - ag.x, dz = gz - ag.z, d = Math.hypot(dx, dz); if (d < 0.5) return true;
    const st = Math.min(d, sp * dt), nx = ag.x + dx / d * st, nz = ag.z + dz / d * st;
    if (!crowd.walkable(nx, nz)) return null;
    ag.x = nx; ag.z = nz; ag.yaw += wrap(Math.atan2(dx, dz) - ag.yaw) * Math.min(1, dt * 6); ag.v = sp; ag.amp += (1 - ag.amp) * Math.min(1, dt * 5); ag.pose = POSE.WALK; ag.moving = true; return false;
  };
  const stand = (pose) => { ag.v = 0; ag.moving = false; ag.amp += (0 - ag.amp) * Math.min(1, dt * 5); ag.pose = ag.wave > 0 ? POSE.WAVE : pose; if (ag.wave > 0) ag.wave -= dt; };
  const r = () => crowd.rand();
  if (ag.zs === 'skate') {
    const R = z.rect; ag.ang += ag.v0 / (Math.max(R.hw, R.hh) * ag.rad) * dt; const a = ag.ang;
    ag.x = R.cx + Math.cos(a) * R.hw * (0.55 + 0.4 * ag.rad); ag.z = R.cz + Math.sin(a) * R.hh * (0.55 + 0.4 * ag.rad); ag.yaw = Math.atan2(-Math.sin(a) * R.hw, Math.cos(a) * R.hh);
    ag.v = ag.v0; ag.moving = true; ag.amp = 1; ag.pose = POSE.SKATE; ag.y = (R.y ?? 0) + 0.02; ag.gy = ag.y; return;
  }
  crowd.groundY(ag, dt);
  if (ag.zs === 'leave') {
    ag.leaveT -= dt; if (ag.leaveT <= 0) { crowd.kill(ag); return; }
    if (walkTo(ag.gx, ag.gz, ag.v0) !== false) { const a = r() * 6.283; ag.gx = ag.x + Math.cos(a) * 40; ag.gz = ag.z + Math.sin(a) * 40; } return;
  }
  ag.wait -= dt;
  if (ag.zs === 'watch') {
    const F = ag.focus; if (F) { const want = Math.atan2(F.x - ag.x, F.z - ag.z); ag.yaw += wrap(want - ag.yaw) * Math.min(1, dt * 3); }
    stand(POSE.IDLE);
    if (ag.wave <= 0 && r() < dt * 0.09) ag.wave = 1.2 + r() * 1.5;   // a cheer
    if (ag.wait <= -8 - (ag.zt || 0) * 8) { ag.zs = 'walk'; ag.wait = 0; nextGoal(crowd, ag, z); }
    return;
  }
  if (ag.zs === 'still') { stand(ag.still || POSE.IDLE); if (ag.wait <= -(ag.stillT || 4)) { ag.zs = 'walk'; ag.wait = 0; nextGoal(crowd, ag, z); } return; }
  if (ag.zs === 'stroll' || ag.zs === 'walk') {
    const res = walkTo(ag.gx, ag.gz, ag.v0 * (ag.aside > 0 ? 0.35 : 1)); if (ag.aside > 0) ag.aside -= dt;
    if (res === null) { nextGoal(crowd, ag, z); ag.wait = 0; return; }
    if (res === true) {
      const q = r();
      if (ag.watchOnArrive) { ag.watchOnArrive = false; ag.zs = 'watch'; ag.wait = 0; ag.zt = r(); }
      else if (z.kind === 'path' && ag.browseSide && q < 0.75) { ag.zs = 'still'; ag.still = r() < 0.12 ? POSE.PHONE : POSE.IDLE; ag.stillT = 3 + r() * 6; ag.wait = 0; ag.yaw = ag.browseYaw; ag.browseSide = 0; }
      else if (q < 0.2) { ag.zs = 'still'; ag.still = r() < 0.25 ? POSE.PHONE : POSE.IDLE; ag.stillT = 2 + r() * 5; ag.wait = 0; }
      else nextGoal(crowd, ag, z);
    }
  }
}
// next stroll goal: along the street (keeps its direction, a third of the time turns round), sometimes to a tent front; rings for discs
function nextGoal(crowd, ag, z) {
  const r = () => crowd.rand();
  if (z.kind === 'path') {
    const [s0] = nearestOnPath(z, ag.x, ag.z); if (r() < 0.3) ag.dirS = -ag.dirS;
    let s = s0 + ag.dirS * rr(10, 45, r()); if (s < 0 || s > z.len) { ag.dirS = -ag.dirS; s = Math.max(0, Math.min(z.len, s0 + ag.dirS * 20)); }
    const [cx, cz, dx, dz] = pathAt(z, s); let lat;
    if (r() < 0.33) { const side = r() < 0.5 ? 1 : -1; lat = side * 4.3; ag.browseSide = side; }
    else lat = rr(-1, 1, r()) * Math.min(4.2, z.width * 0.4);
    ag.gx = cx - dz * lat; ag.gz = cz + dx * lat;
    if (ag.browseSide) { const side = ag.browseSide; ag.browseYaw = Math.atan2(-dz * side, dx * side); }   // faces the tent row on that side
  } else if (z.kind === 'deck') { const u = rr(0.06, 0.94, r()), [bx, bz] = deckPt(u); ag.gx = bx; ag.gz = bz + rr(-2.2, 2.2, r()); }
  else if (z.focus && r() < 0.92) { const F = z.focus, a = Math.atan2(F.fz, F.fx) + rr(-0.8, 0.8, r()), d = rr(9, 17, r()); ag.gx = F.x + Math.cos(a) * d; ag.gz = F.z + Math.sin(a) * d; ag.focus = F; ag.watchOnArrive = true; }
  else { const a = r() * 6.283, d = z.ring ? rr(z.ring[0], z.ring[1], r()) : rr(12, 28, r()); ag.gx = z.center[0] + Math.cos(a) * d; ag.gz = z.center[1] + Math.sin(a) * d; }
  if (!crowd.walkable(ag.gx, ag.gz)) { ag.gx = ag.x; ag.gz = ag.z; }
}
