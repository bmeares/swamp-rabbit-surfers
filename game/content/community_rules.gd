extends RefCounted

static func state(s: Dictionary) -> Dictionary:
	if not s.get("plots") is Dictionary: s.plots = {}
	if not s.get("picked") is Array: s.picked = []
	s.elapsed = maxf(0.0, float(s.get("elapsed", 0.0)))
	s.harvests = int(s.get("harvests", 0))
	return s

static func stage(s: Dictionary, id: String, data: Dictionary) -> String:
	if not s.plots.has(id): return "plant"
	if not s.plots[id].has("watered"): return "water"
	return "harvest" if s.elapsed - s.plots[id].watered >= data.grow_seconds else "grow"

static func act(s: Dictionary, id: String, data: Dictionary) -> Dictionary:
	state(s)
	if data.plots.any(func(p): return p.id == id):
		match stage(s, id, data):
			"plant":
				s.plots[id] = {}
				return {"bucks": 0, "text": "Seeds planted. Water the bed next."}
			"water":
				s.plots[id].watered = s.elapsed
				return {"bucks": 0, "text": "Watered! Crops grow during play; explore while they grow."}
			"harvest":
				s.plots.erase(id)
				s.harvests += 1
				return {"kind": "garden", "bucks": data.harvest_bucks, "text": "Harvest shared with your neighbors!"}
		return {}
	if not data.litter.any(func(p): return p.id == id) or id in s.picked: return {}
	s.picked.append(id)
	var complete: bool = s.picked.size() == data.litter.size()
	var bonus: int = data.cleanup_bonus if complete and not s.get("cleanupDone", false) else 0
	if complete: s.cleanupDone = true
	return {"kind": "litter", "bucks": data.litter_bucks + bonus, "text": "McHan Street cleaned up! Cleanup bonus earned." if complete else "Litter collected: %d / %d" % [s.picked.size(), data.litter.size()]}
