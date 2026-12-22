extends RefCounted
## On the Reedy greenway the physical concrete beams run below the thin
## collision deck. The normal spring arm only sees the top of that deck.
## Ease down before reaching the beam, preserving the player's orbit angle.
## The two arched bridges of Unity Park pass over the trail in the same way (world._span_geo), and the red truss bridges
## (world.trail_bridges) have beams overhead while she rides across them.
const APPROACH := 10.0
const LOOK_ROUND := .3      # s between two looks for park bridges nearby
const SPAN_WIDE := 3.05     # m, half a park bridge with its railings
const SPAN_BEAM := .5       # m from its deck down to the underside of the beams
const SPAN_RISE := .35      # m the deck arches up in the middle
const TRUSS_SPANS := [30., 60.]  # only the two truss models have these lengths
var _limit := INF
var _spans: Array = []
var _trusses: Array = []
var _look_t := 0.

func reset():
	_limit = INF
	_look_t = 0.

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
	_look_t -= dt
	if _look_t<=0.: _look_round(world,eye)
	for g: Array in _spans:
		var d: Vector2 = eye-g[0]
		var along := d.dot(g[1])
		var gap := maxf(0.,absf(d.dot(g[1].orthogonal()))-SPAN_WIDE)
		if absf(along)>g[2] or gap>APPROACH: continue
		var deck := lerpf(g[3],g[4],(along+g[2])/(2.*g[2]))+SPAN_RISE*(1.-pow(along/g[2],2.))
		var clearance := deck-pivot.y
		if clearance< -.05 or clearance>length+.75: continue
		var below := asin(clampf((clearance-SPAN_BEAM-.53)/length,-.13,1.))
		limit = minf(limit,lerpf(below,maxf(.25,preference),smoothstep(1.75,APPROACH,gap)))
	for b: Array in _trusses:
		var d: Vector2 = eye-b[4]
		var gap := maxf(0.,absf(d.dot(b[5]))-b[1]*.5)
		if absf(d.dot(b[5].orthogonal()))>4. or gap>APPROACH or pivot.y<minf(b[2],b[3])+1.: continue
		# The lens stays two and a half meters above the boards, under the top beams.
		limit = minf(limit,lerpf(asin(.15/length),maxf(.25,preference),smoothstep(1.75,APPROACH,gap)))
	if is_finite(_limit) and _limit<preference:
		# Adjacent carriageways can have separate fitted elevations.
		limit = minf(limit,_limit+dt*.36)
	_limit = limit
	return minf(limit,preference)

func _look_round(world: Node, eye: Vector2):
	_look_t = LOOK_ROUND
	_spans.clear()
	_trusses.clear()
	var spans = world.get("_span_geo")
	if spans is Array:
		for g: Array in spans:
			if eye.distance_to(g[0])<g[2]+APPROACH+12.: _spans.append(g)
	var bridges = world.get("trail_bridges")
	if bridges is Array:
		for b: Array in bridges:
			if b[1] in TRUSS_SPANS and eye.distance_to(b[4])<b[1]*.5+APPROACH+12.: _trusses.append(b)
