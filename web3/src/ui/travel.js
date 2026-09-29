// Fast travel from the map (Godot main.gd map_travel / _travel_open_xz / world.safe_spawn): anywhere inside the web map, never trapped in a building or the
// river. The landing is found from the map geometry (building footprints, water, the map edge, slope) so it works before the destination's tiles stream in:
// the target moves out of a footprint to the nearest open point, else the nearest clear ring spot. A short fade covers the move; a far jump keeps the
// loading veil (ui.veil) until the ring has streamed.
export function safeSpot(ctx, MD, x, z) {
  const hf = ctx.hf, n = [0, 0, 0];
  const clear = (px, pz) => {
    if (MD && MD.ready) {
      if (!MD.inside(px, pz, 14)) return false;
      if (MD.isWater(px, pz)) return false;
      for (const [dx, dz] of [[0, 0], [2, 0], [-2, 0], [0, 2], [0, -2]]) if (MD.inBuilding(px + dx, pz + dz)) return false;
    } else if (px < ctx.meta.bbox[0] + 14 || px > ctx.meta.bbox[2] - 14 || pz < ctx.meta.bbox[1] + 14 || pz > ctx.meta.bbox[3] - 14) return false;
    hf.normal(px, pz, n); return n[1] > 0.65;
  };
  if (clear(x, z)) return [x, z];
  for (let r = 3; r <= 120; r += 3) for (let k = 0; k < 16; k++) { const a = k * Math.PI / 8 + r * 0.7, px = x + Math.cos(a) * r, pz = z + Math.sin(a) * r; if (clear(px, pz)) return [px, pz]; }
  return null;
}

export function fastTravel(ui, x, z, name) {
  const ctx = ui.ctx, toast = t => window.dispatchEvent(new CustomEvent('srs:toast', { detail: { text: t } }));
  if (!ctx) return false;
  const MD = ui.md;
  if (MD && MD.ready ? !MD.inside(x, z, 6) : (x < ctx.meta.bbox[0] || x > ctx.meta.bbox[2] || z < ctx.meta.bbox[1] || z > ctx.meta.bbox[3])) { toast('Greenville ends here. Choose a place inside the map boundary.'); return false; }
  const ix = window.__srs?.interact;
  if (ix && (ix.glide?.active)) { toast('No fast travel mid-glide.'); return false; }
  if (ctx.player.mode === 'plane' && !ctx.player.grounded) { toast('Land the plane before fast travel.'); return false; }
  const at = safeSpot(ctx, MD, x, z);
  if (!at) { toast('No open landing near this map pin.'); return false; }
  const f = ui.fadeEl ||= (() => { const e = document.createElement('div'); e.id = 'tfade'; e.style.cssText = 'position:fixed;inset:0;z-index:35;background:#120b08;opacity:0;pointer-events:none;transition:opacity .28s'; document.body.appendChild(e); return e; })();
  f.style.opacity = 1;
  setTimeout(() => {
    if (ui.mapOpen) ui.toggleMap(false);
    ix?.seats?.seated && ix.seats.stand?.();
    const far = ctx.teleport(at[0], at[1], undefined);
    if (far) { const load = document.getElementById('load'); ui.veil = true; load.style.display = ''; load.classList.add('veil'); load.style.opacity = 1; }
    ctx.player.sim.speed = 0;
    toast('Fast travel: ' + (name || `${Math.round(at[0])}, ${Math.round(at[1])}`));
    setTimeout(() => { f.style.opacity = 0; }, far ? 500 : 120);
  }, 300);
  return true;
}
