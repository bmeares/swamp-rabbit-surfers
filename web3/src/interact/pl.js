// Adapter over the player API (player.js + modes/physics.js sim state). Writes go to sim (player.pos / vel are mirrors that syncPos() rewrites).
export function put(p, x, y, z) { const s = p.sim; if (s) { s.x = x; s.y = y; s.z = z; s.stepSmooth = 0; p.syncPos(); } else p.pos.set(x, y, z); }
export function settle(p) { const s = p.sim; if (s) { s.vx = s.vz = 0; s.vy = 0; s.speed = 0; s.onFloor = true; s.stepSmooth = 0; p.syncPos(); } }
export const vyOf = (p) => p.sim ? p.sim.vy : p.vy;
export const vxz = (p) => p.sim ? [p.sim.vx, p.sim.vz] : [p.vel.x, p.vel.z];
