# Three Parks Loop: Unity Park -> Falls Park -> Cleveland Park along the Swamp Rabbit Trail (A* over the
# world.json trail lines, vertices within 6 m joined). The optional route overlay
# stays hidden; checkpoint rewards and trail signs remain. Checkpoints (12 m) pay 50 Rabbit
# Bucks each, only in order; after Cleveland Park the loop starts over. Wayfinding: trail_sign props at
# route junctions (a vertex with 3+ trail links, >= 200 m apart) naming the next park and its distance.
extends Node

const PARKS := [["Unity Park", "unity_park"], ["Falls Park", "falls_park"], ["Cleveland Park", ""]]
const CLEVELAND := Vector2(1257.9, -100.8)  # places.json Cleveland Park centroid
const FALLS := Vector2(-23.1, 62.6)         # the brick overlook on the trail, above the falls
const CP_R := 12.0
const BUCKS := 50
const JOIN := 6.0
const SIGN_GAP := 200.0
const SIGN := "res://assets/v2/props/trail_sign.glb"
const MI := 1609.34

var ix: Node
var route := PackedVector3Array()   # world points, Unity -> Falls -> Cleveland
var cum := PackedFloat32Array()     # arc length at each route point
var cp_idx := PackedInt32Array()    # route index of each park checkpoint
var next := 0                       # next checkpoint to reach
var paid := []                      # [checkpoint, bucks] (check)
var signs := []                     # [Node3D, text]
var shown := false
var line: MeshInstance3D
var overlay: Control
var _junction := {}                 # route index -> true

func bind():
	route.clear(); cum.clear(); cp_idx.clear(); signs.clear(); _junction.clear(); next = 0
	var w: Dictionary = ix.main.wj
	var astar := AStar2D.new()
	var grid := {}
	var id := 0
	for l in w.trail:
		var prev := -1
		for q in l:
			var v := Vector2(q[0], q[1])
			var k := Vector2i((v / JOIN).floor())
			var same := -1
			for dx in [-1, 0, 1]:
				for dz in [-1, 0, 1]:
					for j in grid.get(k + Vector2i(dx, dz), []):
						if astar.get_point_position(j).distance_to(v) < JOIN:
							same = j
			if same < 0:
				astar.add_point(id, v)
				grid.get_or_add(k, []).append(id)
				same = id
				id += 1
			if prev >= 0 and prev != same:
				astar.connect_points(prev, same)
			prev = same
	if id == 0:
		return
	var ends: Array[Vector2] = [ix.xz(ix.main.lm.get("unity_park", Vector3.ZERO)), FALLS, CLEVELAND]
	var path := PackedInt64Array()
	for i in 2:
		var leg := astar.get_id_path(astar.get_closest_point(ends[i]), astar.get_closest_point(ends[i + 1]))
		if leg.is_empty():
			push_warning("Three Parks Loop: no trail path %s -> %s" % [PARKS[i][0], PARKS[i + 1][0]])
			return
		if i == 1:
			leg = leg.slice(1)
		else:
			cp_idx.append(0)
		path.append_array(leg)
		cp_idx.append(path.size() - 1)
	var s := 0.0
	for i in path.size():
		var v := astar.get_point_position(path[i])
		if i > 0:
			s += v.distance_to(Vector2(route[i - 1].x, route[i - 1].z))
		route.append(ix.main.ground(v) + Vector3.UP * 0.27)
		cum.append(s)
		if astar.get_point_connections(path[i]).size() >= 3:
			_junction[i] = true
	_line()
	_signs()
	_overlay()

func length_m() -> float:
	return cum[cum.size() - 1] if cum.size() else 0.0

func nearest(at: Vector3) -> int:
	var best := 0
	for i in route.size():
		if Vector2(route[i].x - at.x, route[i].z - at.z).length_squared() < Vector2(route[best].x - at.x, route[best].z - at.z).length_squared():
			best = i
	return best

func tick(_dt: float):
	if route.is_empty():
		return
	var p: CharacterBody3D = ix.p
	line.visible = shown
	if overlay:
		overlay.visible = shown
	var cp: Vector3 = route[cp_idx[next]]
	if Vector2(p.global_position.x - cp.x, p.global_position.z - cp.z).length() < CP_R and absf(p.global_position.y - cp.y) < 15.0:
		paid.append([next, BUCKS])
		var done := next == PARKS.size() - 1
		ix.award(BUCKS, ("Three Parks Loop complete at %s! +%d Rabbit Bucks" if done else "Three Parks Loop: %s checkpoint +%d Rabbit Bucks") % [PARKS[next][0], BUCKS])
		next = 0 if done else next + 1
	var i := nearest(p.global_position)
	var off := Vector2(route[i].x - p.global_position.x, route[i].z - p.global_position.z).length()
	if not shown and off > 30.0:
		ix.hud.text = ""
		return
	var d := absf(cum[cp_idx[next]] - cum[i]) + off
	ix.hud.text = ""


# Dashes 3 m long every 7 m, 0.3 m wide, just above the trail ribbon.
func _line():
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var s := 0.0
	while s < length_m():
		var a := _at(s)
		var b := _at(minf(s + 3.0, length_m()))
		var side := (b - a).cross(Vector3.UP).normalized() * 0.15
		for v in [a - side, b - side, b + side, a - side, b + side, a + side]:
			st.add_vertex(v)
		s += 7.0
	if line and is_instance_valid(line):
		line.queue_free()
	line = MeshInstance3D.new()
	line.name = "interact_three_parks_route"
	line.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.95, 0.8, 0.55)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	line.material_override = m
	line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	line.visible = shown
	ix.world.add_child(line)

func _at(s: float) -> Vector3:
	var i := cum.bsearch(s)
	if i <= 0:
		return route[0]
	if i >= cum.size():
		return route[route.size() - 1]
	return route[i - 1].lerp(route[i], (s - cum[i - 1]) / maxf(cum[i] - cum[i - 1], 0.01))

func _signs():
	var last := -INF
	var at_cp := {}
	for c in cp_idx:
		at_cp[c] = true
	for i in route.size():
		if not (_junction.has(i) or at_cp.has(i)) or cum[i] - last < SIGN_GAP and not at_cp.has(i):
			continue
		var k := 0
		while k < cp_idx.size() - 1 and cp_idx[k] <= i:
			k += 1
		if cp_idx[k] <= i:  # at Cleveland Park: point back to the start
			k = 0
		last = cum[i]
		var a := route[maxi(i - 1, 0)]
		var b := route[mini(i + 1, route.size() - 1)]
		var dir := Vector2(b.x - a.x, b.z - a.z).normalized()
		var back := Vector2(route[i].x, route[i].z) - dir * 4.0
		var pos := back + dir.orthogonal() * 3.0
		if absf(ix.main.ground(pos).y - ix.main.ground(back).y) > 0.5:  # not down in the rocks below the Falls Park overlook: across the trail, on its bricks
			pos = back - dir.orthogonal() * 2.3
		# At Cancer Survivors Park the usual offset lands in the middle
		# of the lawn path. Use the grass outside the pavilion instead.
		if pos.distance_squared_to(Vector2(311.7,466.)) < 4.:
			pos = Vector2(313.2,463.4)
		var text := "Three Parks Loop\n%s\n%.1f mi ahead" % [PARKS[k][0], absf(cum[cp_idx[k]] - cum[i]) / MI]
		signs.append([_sign(pos, -dir, text), text])

func _sign(at: Vector2, front: Vector2, text: String) -> Node3D:
	var n := Node3D.new()
	n.name = "interact_loop_sign"
	ix.world.add_child(n)
	n.global_position = ix.main.ground(at)
	n.rotation.y = atan2(-front.x, -front.y)  # local -Z (the sign face) toward `front`
	if ResourceLoader.exists(SIGN):
		n.add_child(load(SIGN).instantiate())
	var l := Label3D.new()
	l.text = text
	l.position = Vector3(0, 1.79, -0.2)  # Codex trail_sign `front` empty
	l.rotation.y = PI                     # Label3D reads along +Z; face -Z
	l.pixel_size = 0.0021                 # the board is 1.08 m wide
	l.font = preload("res://content/content.gd").tag_font()  # printed on the sign face: small caps, no backing card
	l.font_size = 48
	l.outline_size = 6
	l.modulate = Color(0.97, 0.92, 0.83)
	l.outline_modulate = Color(0.07, 0.045, 0.03, 0.8)
	l.visibility_range_end = 60.0
	l.double_sided = false  # readable from the front only (from behind it showed mirrored)
	n.add_child(l)
	return n

func _overlay():
	if ix.main.map == null:
		return
	if overlay and is_instance_valid(overlay):
		overlay.queue_free()
	overlay = RouteOverlay.new()
	overlay.loop = self
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if overlay:
		overlay.visible = shown
	ix.main.map.add_child(overlay)

class RouteOverlay extends Control:
	var loop: Node
	func _notification(what):
		if what == NOTIFICATION_RESIZED or what == NOTIFICATION_VISIBILITY_CHANGED:
			queue_redraw()
	func _draw():
		var map: Control = get_parent()
		if not map.visible or loop.route.is_empty():
			return
		var pts := PackedVector2Array()
		for v in loop.route:
			pts.append(map.to_map(Vector2(v.x, v.z)))
		for i in range(0, pts.size() - 1, 2):  # dashed
			draw_line(pts[i], pts[i + 1], Color(1.0, 0.95, 0.8), 3.0)
		for c in loop.cp_idx:
			draw_circle(pts[c], 5.0, Color("#E07A2A"))
