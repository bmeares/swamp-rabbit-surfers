extends RefCounted
## On the Reedy greenway the physical concrete beams run below the thin
## collision deck. The normal spring arm only sees the top of that deck.
## Ease down before reaching the beam, preserving the player's orbit angle.
const APPROACH := 10.0
var _limit := INF

func reset():
	_limit = INF

func pitch(world: Node, pivot: Vector3, heading: float, length: float, preference: float, dt: float) -> float:
	if not is_instance_valid(world) or not world.has_method("_bridge_probe") or length<.6:
		reset()
		return preference
	var axis := Vector2(sin(heading),cos(heading))
	var eye := Vector2(pivot.x,pivot.z)+axis*length*cos(preference)
	var limit := INF
	if world._osm_bridge_grid.has(world._cell(eye)):
		# At a divided highway both slabs may be nearby. The one directly
		# overhead has priority over the one the lens has just left.
		var hit: Array = world._bridge_probe(eye,1.75)
		if hit.is_empty(): hit = world._bridge_probe(eye,APPROACH)
		if not hit.is_empty():
			var rec: Array = world._osm_bridge_lines[hit[0]]
			var height: float = world._bridge_deck_y(rec,hit[1],eye)
			var clearance := height-pivot.y
			if clearance>-.05 and clearance<length+.75:
				var edge: float = rec[4]+(rec[10].x if hit[2]>0. else rec[10].y)
				var gap: float = maxf(0.,hit[3]-edge)
				var thick: float = rec[11] if not rec[6].is_empty() else .35
				var below := asin(clampf((clearance-thick-.53)/length,-.13,1.))
				limit = lerpf(below,maxf(.25,preference),smoothstep(1.75,APPROACH,gap))
	if is_finite(_limit) and _limit<preference:
		# Adjacent carriageways can have separate fitted elevations.
		limit = minf(limit,_limit+dt*.36)
	_limit = limit
	return minf(limit,preference)
