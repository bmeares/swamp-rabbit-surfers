# Greenlink downtown trolley (DESIGN.md "Greenville feel"): one free ambient trolley running Main St out and
# back (right-hand lane both ways) with a stop every 300 m, a bell and a stop call at each stop, and F to
# board through content.gd's Greenlink API (content.board / riding / alight read t.node and t.pause).
# ponytail: greenlink_bus.glb at 0.85 scale tinted cream/green until Codex's trolley model arrives; the
# bell is the bicycle bell pitched down until a trolley bell sound exists.
extends Node3D

const GEO = preload("res://crowd/geo.gd")
const BUS = "res://assets/v2/vehicles/greenlink_bus.glb"
const V := 5.0
const PAUSE := 8.0
const EVERY := 300.0
const LANE := 1.8
const REACH := 1300.0       # m of Main St each side of the main_street landmark
const WHEEL_R := 0.48 * 0.85

signal stopped(i: int, name: String)

var crowd: Node
var line := {}
var stops := []             # [s, name]
var t := {}                 # content-compatible bus dict: node, route {id, name}, pause (+ s, next, v, xz)
var skel: Skeleton3D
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
	if ResourceLoader.exists(BUS):
		var g: Node3D = load(BUS).instantiate()
		g.scale = Vector3.ONE * 0.85
		node.add_child(g)
		for mi: MeshInstance3D in g.find_children("*", "MeshInstance3D", true, false):
			var src := mi.get_active_material(0) as BaseMaterial3D
			if src:
				var m: BaseMaterial3D = src.duplicate()
				m.albedo_color = Color("#F3E7C6")  # cream over the green/white livery
				mi.material_override = m
			mi.visibility_range_end = 500.0
		var sk := g.find_children("*", "Skeleton3D", true, false)
		skel = sk.front() if sk else null
	var lbl := Label3D.new()
	lbl.text = "Greenlink Trolley (free)"
	lbl.position.y = 3.6
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.visibility_range_end = 120.0
	node.add_child(lbl)
	add_child(node)
	t = {"node": node, "route": {"id": "Trolley", "name": "Downtown Loop", "stops": []}, "pause": 0.0, "s": 0.0, "next": 0, "v": V, "xz": GEO.at(line, 0.0), "rang": false}

func tick(dt: float, ppos: Vector2):
	if line.is_empty():
		return
	var f := GEO.tangent(line, t.s)
	if t.pause > 0.0:
		t.pause -= dt
	else:
		var target := V
		var d: Vector2 = ppos - t.xz  # yield to the player in the lane, ring once
		if d.dot(f) > 0.0 and d.dot(f) < 9.0 and absf(d.dot(GEO.right(f))) < 1.8 and not riding_me():
			target = 0.0
			if not t.rang:
				t.rang = true
				crowd._audio("bicycle_bell", _pos() + Vector3.UP * 3.0, 0.55)
		else:
			t.rang = false
		t.v = move_toward(t.v, target, dt * 2.0)
		var ns: float = stops[t.next][0]
		var ds: float = t.v * dt
		if t.s < ns and t.s + ds >= ns:
			t.s = ns
			t.pause = PAUSE
			crowd._audio("bicycle_bell", _pos() + Vector3.UP * 3.0, 0.55)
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
	t.xz = GEO.at(line, t.s) + GEO.right(f) * LANE
	var n: Node3D = t.node
	n.position = _pos()
	n.rotation.y = GEO.yaw(f)
	if skel and t.xz.distance_to(ppos) < 200.0:
		for b in ["wheel_front_L", "wheel_front_R", "wheel_rear_L", "wheel_rear_R"]:
			var i := skel.find_bone(b)
			if i >= 0: skel.set_bone_pose_rotation(i, skel.get_bone_rest(i).basis.get_rotation_quaternion() * Quaternion(Vector3.UP, -t.s / WHEEL_R))
		for dname in ["door_front", "door_rear"]:
			var i := skel.find_bone(dname)
			if i >= 0: skel.set_bone_pose_rotation(i, skel.get_bone_rest(i).basis.get_rotation_quaternion() * Quaternion(Vector3.UP, 1.1 if t.pause > 0.5 else 0.0))
	var riding := riding_me()
	if _was_riding and not riding:
		_line("alighting")
	_was_riding = riding

func riding_me() -> bool:
	return crowd.main.get("content") != null and crowd.main.content.riding is Dictionary and crowd.main.content.riding.get("node") == t.node

func _pos() -> Vector3:
	return Vector3(t.xz.x, crowd.main.ground(t.xz).y + 0.15, t.xz.y)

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
	crowd.main.content.board(p, t)
	_line("boarding")
	return true
