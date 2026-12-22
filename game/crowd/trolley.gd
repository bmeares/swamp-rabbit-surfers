# Greenlink downtown trolley (DESIGN.md "Greenville feel"): one free ambient trolley running Main St out and
# back (right-hand lane both ways) with a stop every 300 m, a bell and a stop call at each stop, and F to
# board through content.gd's Greenlink API (content.board / riding / alight read t.node and t.pause).
# Model: trolley.glb (LOD0 to 150 m) + trolley_lod1.glb (to 500 m), red over navy heritage livery (opus_catalog.json):
# wheel_fl/fr/rl/rr spin on local X, door_front swings open on local Y at stops, bell swings when it rings.
# ponytail: the bell is the bicycle bell pitched down until a trolley bell sound exists.
extends Node3D

const GEO = preload("res://crowd/geo.gd")
const MODEL = "res://assets/v2/vehicles/trolley%s.glb"
const LOD_AT := 150.0       # m: LOD0 below, LOD1 to 500 m
const DOOR_OPEN := 1.1      # rad about door_front's local Y (positive swings outward, curb side)
const V := 5.0
const PAUSE := 8.0
const EVERY := 300.0
const LANE := 1.8
const REACH := 1300.0       # m of Main St each side of the main_street landmark
const WHEEL_R := 0.5
const WHEELS := ["wheel_fl", "wheel_fr", "wheel_rl", "wheel_rr"]

signal stopped(i: int, name: String)

var crowd: Node
var line := {}
var stops := []             # [s, name]
var t := {}                 # content-compatible bus dict: node, route {id, name}, pause (+ s, next, v, xz)
var parts := {}             # wheel / door / bell name -> [Node3D per LOD]
var door := 0.0
var bell_t := 9.0           # s since the bell last rang
var _was_riding := false

func setup():
	var ms: Vector3 = crowd.main.lm.get("main_street", Vector3.ZERO)
	var c := Vector2(ms.x, ms.z)
	var mains: Array = crowd.main.wj.roads.filter(func(r): return r.get("name", "") in ["North Main Street", "South Main Street"] \
		and r.pts.any(func(q): return Vector2(q[0], q[1]).distance_to(c) < REACH))
	if mains.is_empty():
		return
	var south := Vector2(mains[0].pts[0][0], mains[0].pts[0][1])
	for r in mains:
		for q in r.pts:
			if q[1] > south.y: south = Vector2(q[0], q[1])
	var ch := GEO.chain(mains.map(func(r): return r.pts), south)
	var pts := PackedVector2Array()
	for p in ch:
		if p.distance_to(c) < REACH: pts.append(p)
	var back := pts.duplicate()
	back.reverse()
	pts.append_array(back.slice(1))  # out and back: the right-hand offset puts each leg in its own lane
	line = GEO.line(pts)
	var names := {}
	for l in JSON.parse_string(FileAccess.get_file_as_string("res://data/landmarks.json")):
		names[l.id] = l.name
	var s := EVERY / 2.0
	while s < line.len:
		var at := GEO.at(line, s)
		var best := "Main St"
		var bd := 250.0
		for id in crowd.main.lm:
			var d := at.distance_to(Vector2(crowd.main.lm[id].x, crowd.main.lm[id].z))
			if d < bd and names.has(id):
				bd = d
				best = names[id]
		stops.append([s, best])
		s += EVERY
	var node := Node3D.new()
	node.name = "Trolley"
	for suf in ["", "_lod1"]:
		if not ResourceLoader.exists(MODEL % suf): continue
		var g: Node3D = load(MODEL % suf).instantiate()
		g.name = "trolley" + suf
		crowd._ranges(g, 0.0 if suf == "" else LOD_AT, LOD_AT if suf == "" else 500.0)
		node.add_child(g)
		for pn in WHEELS + ["door_front", "bell"]:
			var pnode: Node3D = g.find_child(pn, true, false)
			if pnode: parts.get_or_add(pn, []).append(pnode)
	add_child(node)
	t = {"node": node, "route": {"id": "Trolley", "name": "Downtown Loop", "stops": []}, "pause": 0.0, "s": 0.0, "next": 0, "v": V, "xz": GEO.at(line, 0.0), "rang": false}
	# on its route from the start: tick() waits for a player, and the title vista showed it parked at the origin
	# (under the Liberty Bridge, in the Reedy)
	var f0 := GEO.tangent(line, 0.0)
	t.xz = GEO.at(line, 0.0) + GEO.right(f0) * LANE
	node.position = _pos()
	node.rotation.y = GEO.yaw(f0)

# Visible and occupied trolleys wait outside closed streets; no hidden detours.
const SERVICE_CLOSURE = preload("res://crowd/service_closure.gd")
const SPAN_PAD := 7.0        # m: spans are sampled every 4 m and the trolley rides 1.8 m off the line, so pad them
var _spans := []            # [[s0, s1]] of `line` inside a closure
var _ev_hooked := false
var hidden_by_closure := false

func _events() -> Node:
	return get_node_or_null("/root/Events")

func _hook():
	if _ev_hooked or line.is_empty():
		return
	var ev := _events()
	if ev != null and ev.has_signal("closure_changed"):
		_ev_hooked = true
		ev.closure_changed.connect(func(_p): _recompute_spans())
		_recompute_spans()

func _recompute_spans():
	_spans = []
	var ev := _events()
	if ev == null or not "closed" in ev or ev.closed.is_empty():
		_apply_closure(0.0)
		return
	var s0 := -1.0
	var s := 0.0
	while s <= line.len + 4.0:
		var shut: bool = ev.is_road_closed(GEO.at(line, minf(s, line.len)), ev.CLOSE_MARGIN + SPAN_PAD)
		if shut and s0 < 0.0:
			s0 = s
		elif not shut and s0 >= 0.0:
			_spans.append([s0, s])
			s0 = -1.0
		s += 4.0
	if s0 >= 0.0:
		_spans.append([s0, line.len + 1.0])
	_apply_closure(0.0)

func _in_span(s: float) -> bool:
	for sp in _spans:
		if s >= sp[0] and s <= sp[1]:
			return true
	return false

func closed_now() -> bool:  # on a closed stretch right now (the check reads it with node.visible)
	return _in_span(t.s)

func _hold_valid(at: Vector2) -> bool:
	var content = crowd.main.get("content")
	if content and content.has_method("_bus_hold_valid"): return content._bus_hold_valid(at)
	return crowd.main.ground(at).is_finite()

func _apply_closure(distance: float) -> bool:
	if t.is_empty(): return false
	var was_held: bool=t.get("closure_held",false)
	var decision: Dictionary=SERVICE_CLOSURE.advance(t.s,distance,line.len,_spans,was_held)
	t.closure_held=decision.held
	if decision.held:
		if not is_equal_approx(t.s,float(decision.s)) and not stops.is_empty(): t.next=SERVICE_CLOSURE.next_stop(stops,decision.s)%stops.size()
		t.s=decision.s
		t.pause=PAUSE
		t.v=0.0
		var forward:=GEO.tangent(line,t.s)
		var at:=GEO.at(line,t.s)+GEO.right(forward)*LANE
		if decision.off_route:
			var existing: Vector2=t.get("closure_xz",Vector2.INF)
			var events:=_events()
			if existing.is_finite() and (events==null or not events.is_road_closed(existing,17.0)): at=existing
			else:
				var preferred: Array=stop_points().map(func(stop): return stop[0])
				at=SERVICE_CLOSURE.safe_point(events,at,17.0,_hold_valid,preferred)
			if not at.is_finite(): at=t.xz
		t.closure_xz=at
		t.xz=at
		t.node.position=_pos()
		if not was_held and riding_me(): crowd.main.msg="Trolley service paused for a closed street. You can get off here; service resumes when it reopens."
	elif was_held:
		t.erase("closure_xz")
		t.pause=0.0
		if riding_me(): crowd.main.msg="The street is open. Trolley service is resuming."
	return decision.held

var _ppos := Vector2.ZERO
func tick(dt: float, ppos: Vector2):
	if line.is_empty():
		return
	_ppos = ppos
	_hook()
	var f := GEO.tangent(line, t.s)
	hidden_by_closure = false
	var distance: float=maxf(t.v,V)*dt if t.pause<=0.0 else 0.0
	if not stops.is_empty() and float(stops[t.next][0])>t.s: distance=minf(distance,float(stops[t.next][0])-t.s)
	var held := _apply_closure(distance)
	if held:
		pass
	elif t.pause > 0.0:
		t.pause = maxf(0.0,t.pause-dt)
	else:
		var target := V
		var d: Vector2 = ppos - t.xz  # yield to the player in the lane, ring once
		if d.dot(f) > 0.0 and d.dot(f) < 9.0 and absf(d.dot(GEO.right(f))) < 1.8 and not riding_me():
			target = 0.0
			if not t.rang:
				t.rang = true
				_ring()
		else:
			t.rang = false
		t.v = move_toward(t.v, target, dt * 2.0)
		var ns: float = stops[t.next][0]
		var ds: float = t.v * dt
		if t.s < ns and t.s + ds >= ns:
			t.s = ns
			t.pause = PAUSE
			_ring()
			var nxt: String = stops[(t.next + 1) % stops.size()][1]
			var call := "Next stop, %s." % nxt  # rides.json stop call when it names the next stop
			for c in crowd.rides.get("trolley", {}).get("stop_calls", []):
				if nxt.get_slice(" ", 0).to_lower() in c.to_lower(): call = c
			crowd.say(null, "%s. %s" % [stops[t.next][1], call], _pos() + Vector3.UP * 4.2, 4.0)
			stopped.emit(t.next, stops[t.next][1])
			t.next = (t.next + 1) % stops.size()
		else:
			t.s += ds
		if t.s >= line.len:
			t.s -= line.len
	f = GEO.tangent(line, t.s)
	t.xz = t.get("closure_xz",GEO.at(line,t.s)+GEO.right(f)*LANE)
	var n: Node3D = t.node
	n.position = _pos()
	n.rotation.y = GEO.yaw(f)
	n.visible = true
	door = move_toward(door, DOOR_OPEN if t.pause > 0.5 else 0.0, dt * 2.5)  # opens on arrival, closes before departure
	bell_t += dt
	if t.xz.distance_to(ppos) < 200.0:
		for w in WHEELS:
			for wn: Node3D in parts.get(w, []): wn.rotation.x = -t.s / WHEEL_R
		for dn: Node3D in parts.get("door_front", []): dn.rotation.y = door
		for bn: Node3D in parts.get("bell", []): bn.rotation.z = 0.45 * sin(bell_t * 18.0) * exp(-bell_t * 3.0) if bell_t < 1.5 else 0.0
	var riding := riding_me()
	if _was_riding and not riding:
		_line("alighting")
	_was_riding = riding

const KERB := 5.0           # m right of the Main St centreline: lane 1.8 + half body 1.25 + ~2 m of sidewalk

# One entry per stop for trolley_stop.glb placement (TROLLEY_INTEGRATION.md): [kerb xz, road forward, stop name].
# The out and back legs pass the same stops, so both kerbs get a sign.
# On downtown Main St's streetscape (17 m kerb to kerb) the stop stands on the real kerb, half width + 0.6 m
# (world_builder.main_hw_at; docs/CHECKPOINT-roads.md hand-off), elsewhere KERB.
func stop_points() -> Array:
	var out := []
	var w: Node = crowd.main.get_node_or_null("World") if crowd and crowd.main else null
	for st in stops:
		var f := GEO.tangent(line, st[0])
		var c := GEO.at(line, st[0])
		var hw: float = w.main_hw_at(c) if w and w.has_method("main_hw_at") else 0.0
		out.append([c + GEO.right(f) * (hw + 0.6 if hw > 0.0 else KERB), f, st[1]])
	return out

func _ring():
	crowd._audio("trolley_bell", _pos() + Vector3.UP * 3.0, 1.0)
	bell_t = 0.0

func riding_me() -> bool:
	# b93: Events can still tick while main is freed (shutdown, a check freeing the host): never read through a freed main
	if crowd == null or not is_instance_valid(crowd): return false
	var m = crowd.get("main")
	if m == null or not is_instance_valid(m): return false
	var c = m.get("content")
	if c == null or not is_instance_valid(c): return false
	return c.riding is Dictionary and c.riding.get("node") == t.node

# Where it stands. Near her the street under it is asked for in every step (once), farther off every half meter or more.
var _foot := Vector2.INF
var _foot_y := 0.0
func _pos() -> Vector3:
	if t.xz != _foot:
		var away: float = t.xz.distance_squared_to(_ppos)
		if away < 3600.0 or t.xz.distance_squared_to(_foot) > (0.25 if away < 22500.0 else 6.25):
			_foot = t.xz
			_foot_y = crowd.main.ground(t.xz).y
	return Vector3(t.xz.x, _foot_y, t.xz.y)

func _line(kind: String):
	var ls: Array = crowd.rides.get("trolley", {}).get(kind, [])
	if not ls.is_empty():
		var who: String = crowd.npc_by_id.get(crowd.rides.trolley.get("npc", ""), {}).get("name", "Driver")
		crowd.say(null, ls[crowd.rng.randi() % ls.size()], _pos() + Vector3.UP * 4.2)
		crowd.main.msg = "%s: %s" % [who, crowd.bubbles[-1][0].text]

# F within 10 m of the stopped trolley: board through content's Greenlink API.
func use(p: Node3D) -> bool:
	if line.is_empty() or t.pause <= 0.0 or Vector2(p.global_position.x, p.global_position.z).distance_to(t.xz) > 10.0:
		return false
	if crowd.main.get("content") == null or not crowd.main.content.has_method("board"):
		return false
	if t.get("closure_held",false):
		crowd.main.msg="Trolley service paused for a closed street. Please wait until it reopens."
		return true
	crowd.main.content.board(p, t)
	_line("boarding")
	return true
