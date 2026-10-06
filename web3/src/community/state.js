// Pure activity rules, shared values and locations come from Godot's community.json.
export function state(save) {
  save.plots ||= {}; save.picked ||= []; save.harvests ||= 0;
  save.elapsed = Math.max(0, Number(save.elapsed) || 0);
  return save;
}
export function stage(s, id, data) {
  const p = s.plots[id];
  if (!p) return 'plant';
  if (p.watered == null) return 'water';
  return s.elapsed - p.watered >= data.grow_seconds ? 'harvest' : 'grow';
}
export function act(s, id, data) {
  state(s);
  if (data.plots.some(p => p.id === id)) {
    const step = stage(s, id, data);
    if (step === 'plant') { s.plots[id] = {}; return { bucks: 0, text: 'Seeds planted. Water the bed next.' }; }
    if (step === 'water') { s.plots[id].watered = s.elapsed; return { bucks: 0, text: 'Watered! Crops grow during play; explore while they grow.' }; }
    if (step === 'harvest') { delete s.plots[id]; s.harvests++; return { kind: 'garden', bucks: data.harvest_bucks, text: 'Harvest shared with your neighbors!' }; }
    return null;
  }
  if (!data.litter.some(p => p.id === id) || s.picked.includes(id)) return null;
  s.picked.push(id);
  const complete = s.picked.length === data.litter.length;
  const bonus = complete && !s.cleanupDone ? data.cleanup_bonus : 0;
  if (complete) s.cleanupDone = true;
  return { kind: 'litter', bucks: data.litter_bucks + bonus, text: complete ? 'McHan Street cleaned up! Cleanup bonus earned.' : `Litter collected: ${s.picked.length} / ${data.litter.length}` };
}
