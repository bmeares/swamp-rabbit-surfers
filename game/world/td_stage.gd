extends Node3D
# b36 STAGE: the TD Stage, the Peace Center's outdoor stage on the Reedy beside the Wyche Pavilion (OSM way 308301735,
# canopy footprint centroid (-82.1, -177.9)). Steve Eager meets you on its lawn, and his concert (q_steve_concert, his own
# mission only) is played on its deck (content/story_concert.gd).
# Built once, procedurally, when the player first comes within BUILD_M; hidden beyond HIDE_M. Low-poly and cheap:
# a white tubular oval canopy frame + translucent membrane on slanted V columns, a truss of stage lights and two
# line-array speakers under the front edge, a raised oval concrete deck on a rough fieldstone wall with the green
# "TD Stage" sign and side steps, and a mown audience lawn. Collision: deck, steps, columns (never the membrane).
# Orientation (SC RFA ortho, z19): the canopy's long axis runs NNW-SSE along the river's east bank; the stage backs onto
# the Reedy and opens ENE onto the lawn, with the Wyche Pavilion to its south-southeast.
# Also the "map_blockers" provider for Steve's mission (main.gd queries map_blocked(); FIXES's map_screen may too).

const CENTER := Vector2(-83.0, -178.3)        # canopy centre (the OSM footprint's centroid)
const FWD := Vector2(0.93, -0.37)             # toward the audience lawn (ENE)
const DECK_BACK := 1.2                        # deck centre sits this far behind the canopy centre
const DECK_A := 5.6                           # deck semi-axis along FWD
const DECK_B := 8.2                           # deck semi-axis across
const DECK_H := 1.0                           # deck top over the lawn at its front edge
const RING_A := 8.6                           # canopy ring semi-axes
const RING_B := 10.4
const RING_Y := 7.2                           # ring height over the deck base: + front tilt, + south tilt
const RING_TILT_F := 2.4
const RING_TILT_S := 1.5
const TUBE := 0.2
const BUILD_M := 450.0
const HIDE_M := 700.0
# The OSM footprint drawn as a generic building (Bennett's "yellow house"), cleared through FIXES's district hide API.
const OSM_FOOTPRINT := [[-93.1,-183.9],[-89.1,-189.1],[-84.9,-188.8],[-81.9,-187.1],[-77.2,-182.5],[-75.4,-179.1],[-74.4,-175.8],[-74.4,-172.6],[-75.2,-169.6],[-76.6,-169.3],[-82.4,-167.9],[-85.8,-171.1],[-88.3,-174.6],[-90.9,-179.1]]

var main: Node
var built := false
var showing := false
var base_y := 0.0          # lawn level at the deck's front edge
var deck_y := 0.0          # deck top
var f3 := Vector3.ZERO
var s3 := Vector3.ZERO
var mats := {}
var lights: Array[OmniLight3D] = []
var _t := 0.0
var _tick := 0.0
var _cleared := false
var _build_stage := 0
var _build_dc := Vector2.ZERO
static var _fieldstone_cache: ImageTexture
var _stone_task := -1
var _stone_out := []

func _ready() -> void:
	name = "TdStage"
	add_to_group("td_stage")
	add_to_group("map_blockers")
	main = get_parent()
	var f := FWD.normalized()
	f3 = Vector3(f.x, 0, f.y)
	s3 = Vector3(-f.y, 0, f.x)  # across the stage, toward the SSE (the Wyche Pavilion side)
	if _fieldstone_cache == null and not OS.has_feature("web"):
		_stone_task = WorkerThreadPool.add_task(_build_fieldstone_image.bind(_stone_out), false, "td_stage fieldstone")

func _exit_tree() -> void:
	if _stone_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_stone_task)
		_stone_task = -1

# ---- public -----------------------------------------------------------------------------------------------------------
# Steve's mission: no map from accepting it to the finish (Bennett), and never during a story stage.
func map_blocked() -> String:
	if main == null: return ""
	var life = main.get("lifestyle")
	if life and not life.concert_return.is_empty() and life.story_concert != "":
		return "The show's on. Stay with Steve!"
	var c = main.get("content")
	if c and c.has_method("st") and c.st().get("quests", {}).has("q_steve_concert"):
		return "The show's about to start. Stay with Steve!"
	return ""

# The performance frame: origin on the deck top at its centre, local +Z toward the audience (performers face it
# with rotation.y = PI, as in the old indoor set).
func show_transform() -> Transform3D:
	_ensure_built()
	var c := _deck_center()
	return Transform3D(Basis(Vector3.UP.cross(f3), Vector3.UP, f3), Vector3(c.x, deck_y, c.y))

func lawn_y(xz: Vector2) -> float:
	return _gy(xz)

# Where Steve waits for you: on the lawn at the foot of the side steps. (story_places.json festival_stage = this.)
static func meeting_xz() -> Vector2:
	var f := FWD.normalized()
	var s := Vector2(-f.y, f.x)
	var dc := CENTER - f * DECK_BACK
	return dc + f * (DECK_A + 2.6) + s * (DECK_B * 0.55)

func set_show(on: bool) -> void:
	showing = on
	_tick = 0.0

func _process(dt: float) -> void:
	_t += dt
	if _build_stage > 0 and not built:
		_build_next_step()
		return
	_tick -= dt
	if _tick > 0.0: return
	_tick = 0.05 if showing else 0.5
	var p: Node3D = main.me() if main and main.has_method("me") else null
	var at := Vector3(CENTER.x, 0, CENTER.y)
	var d := INF if p == null else Vector2(p.global_position.x - at.x, p.global_position.z - at.z).length()
	if showing: d = 0.0
	if not built and d < BUILD_M:
		if showing: _ensure_built()
		else: _build_next_step()
	if not built: return
	if not _cleared: _clear_osm_box()
	visible = d < HIDE_M
	if visible: _update_lights()

# ---- night + show lighting -------------------------------------------------------------------------------------------
func _update_lights() -> void:
	var env = main.get("env")
	var sun: float = env.sun_elevation() if env and env.has_method("sun_elevation") else 30.0
	var night := clampf((4.0 - sun) / 8.0, 0.0, 1.0)  # 0 by day, 1 once the sun is 4 degrees below the horizon
	var on := maxf(night, 0.7 if showing else 0.0)
	var warm := Color(1.0, 0.86, 0.62)
	var col := warm
	if showing:
		var hues := [Color(1.0, 0.78, 0.45), Color(0.55, 0.75, 1.0), Color(1.0, 0.5, 0.7), Color(0.6, 1.0, 0.75)]
		var k := _t * 0.35
		col = hues[int(k) % 4].lerp(hues[(int(k) + 1) % 4], smoothstep(0.0, 1.0, fmod(k, 1.0)))
	mats.lamp.emission = col
	mats.lamp.emission_energy_multiplier = 0.03 + on * (3.5 + (sin(_t * 6.0) * 0.8 if showing else 0.0))
	mats.membrane.emission = col.lerp(Color.WHITE, 0.55)
	mats.membrane.emission_energy_multiplier = on * 0.55
	mats.sign_glow.emission_energy_multiplier = 0.2 + night * 1.6
	for i in lights.size():
		var l := lights[i]
		l.visible = on > 0.02
		l.light_color = col if i < 2 else warm
		l.light_energy = on * (1.5 if i < 2 else 0.9) * (1.0 + (0.25 * sin(_t * 3.0 + i) if showing else 0.0))

# ---- the OSM footprint ----------------------------------------------------------------------------------------------
func _clear_osm_box() -> void:
	var w := main.get_node_or_null("World") if main else null
	if w == null or not w.has_method("set_district_cleared"): return
	_cleared = true
	var ring := PackedVector2Array()
	var c := Vector2.ZERO
	for q in OSM_FOOTPRINT: c += Vector2(q[0], q[1])
	c /= OSM_FOOTPRINT.size()
	for q in OSM_FOOTPRINT:
		var v := Vector2(q[0], q[1])
		ring.append(c + (v - c) * 1.12)  # a little past the walls so no wall triangle straddles the edge
	w.set_district_cleared(ring, true, ["buildings"])

# ---- build ------------------------------------------------------------------------------------------------------------
func _gy(xz: Vector2) -> float:
	var w := main.get_node_or_null("World") if main else null
	if w and w.has_method("surface_y"):
		var y: float = w.surface_y(xz)
		if is_finite(y): return y
	return 4.5

func _deck_center() -> Vector2:
	return CENTER - Vector2(f3.x, f3.z) * DECK_BACK

func _p(c: Vector2, a: float, b: float, th: float) -> Vector2:
	var f := Vector2(f3.x, f3.z)
	var s := Vector2(s3.x, s3.z)
	return c + f * (a * cos(th)) + s * (b * sin(th))

func _ring(th: float) -> Vector3:
	var q := _p(CENTER + Vector2(f3.x, f3.z) * 0.4, RING_A, RING_B, th)
	return Vector3(q.x, base_y + RING_Y + RING_TILT_F * cos(th) + RING_TILT_S * sin(th), q.y)

func _membrane(r: float, th: float) -> Vector3:
	var e := _ring(th)
	var c0 := CENTER + Vector2(f3.x, f3.z) * 0.4
	var c := Vector3(c0.x, base_y + RING_Y, c0.y)
	var q := c.lerp(e, r)
	q.y += 0.7 * (1.0 - r * r)  # a gentle crown
	return q

func _build_next_step() -> void:
	if built: return
	match _build_stage:
		0:
			_build_dc = _deck_center()
			var front := _p(_build_dc, DECK_A, DECK_B, 0.0)
			base_y = _gy(front)
			deck_y = base_y + DECK_H
			_make_mats()
			_build_stage = 1
		1:
			_build_deck(_build_dc)
			_build_stage = 2
		2:
			_build_steps(_build_dc)
			_build_sign(_build_dc)
			_build_stage = 3
		3:
			_build_canopy()
			_build_stage = 4
		4:
			_build_rig()
			_build_stage = 5
		5:
			_build_lawn(_build_dc)
			_build_stage = 6
			built = true

func _ensure_built() -> void:
	while not built:
		_build_next_step()

func _make_mats() -> void:
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.95, 0.96, 0.95)
	white.roughness = 0.32
	white.metallic = 0.35
	mats.tube = white
	var mem := StandardMaterial3D.new()
	mem.albedo_color = Color(0.93, 0.93, 0.91)  # opaque white fabric, as in the photo (b36 tuning: was glassy)
	mem.cull_mode = BaseMaterial3D.CULL_DISABLED
	mem.roughness = 0.85
	mem.backlight_enabled = true
	mem.backlight = Color(0.35, 0.34, 0.32)
	mem.emission_enabled = true
	mem.emission = Color(1, 0.95, 0.85)
	mem.emission_energy_multiplier = 0.0
	mats.membrane = mem
	var concrete := StandardMaterial3D.new()
	concrete.albedo_texture = load("res://assets/v3/concrete_riverplace.png")
	concrete.albedo_color = Color(0.93, 0.92, 0.89)
	concrete.uv1_scale = Vector3(0.3, 0.3, 1)
	concrete.uv1_triplanar = true
	concrete.roughness = 0.9
	mats.concrete = concrete
	var stone := StandardMaterial3D.new()
	stone.albedo_texture = _fieldstone_tex()
	stone.uv1_triplanar = true
	stone.uv1_scale = Vector3(0.42, 0.42, 0.42)
	stone.roughness = 0.95
	mats.stone = stone
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.11, 0.12, 0.13)
	dark.roughness = 0.6
	dark.metallic = 0.4
	mats.dark = dark
	var lamp := StandardMaterial3D.new()
	lamp.albedo_color = Color(0.2, 0.2, 0.22)
	lamp.emission_enabled = true
	lamp.emission = Color(1, 0.86, 0.62)
	lamp.emission_energy_multiplier = 0.03
	mats.lamp = lamp
	var green := StandardMaterial3D.new()
	green.albedo_color = Color("2c8f3a")  # TD's green
	green.roughness = 0.5
	green.emission_enabled = true
	green.emission = Color("2c8f3a")
	green.emission_energy_multiplier = 0.2
	mats.sign_glow = green
	var lawn := StandardMaterial3D.new()
	lawn.vertex_color_use_as_albedo = true
	lawn.roughness = 1.0
	mats.lawn = lawn

# Rough fieldstone (stacked river stone in grey-buff-rust), made once on a worker: a jittered-grid Voronoi of stones
# with dark mortar seams. 128x64, tiles on both axes.
static func _build_fieldstone_image(out: Array) -> void:
	var W := 128
	var H := 64
	var gx := 8
	var gy := 6
	var rng := RandomNumberGenerator.new()
	rng.seed = 30821
	var palette := [Color(0.62, 0.6, 0.56), Color(0.55, 0.52, 0.47), Color(0.68, 0.63, 0.55), Color(0.5, 0.48, 0.46), Color(0.63, 0.55, 0.47)]
	var sx := PackedFloat32Array()
	var sy := PackedFloat32Array()
	var tr := PackedFloat32Array()
	var tg := PackedFloat32Array()
	var tb := PackedFloat32Array()
	sx.resize(gx * gy)
	sy.resize(gx * gy)
	tr.resize(gx * gy)
	tg.resize(gx * gy)
	tb.resize(gx * gy)
	for j in gy:
		for i in gx:
			var idx := j * gx + i
			sx[idx] = (i + rng.randf_range(0.15, 0.85)) * W / gx
			sy[idx] = (j + rng.randf_range(0.2, 0.8)) * H / gy
			var c: Color = palette[rng.randi() % 5].lightened(rng.randf_range(-0.12, 0.1))
			tr[idx] = c.r
			tg[idx] = c.g
			tb[idx] = c.b
	var bytes := PackedByteArray()
	bytes.resize(W * H * 3)
	var off := 0
	for y in H:
		var cj := int(y * gy / H)
		for x in W:
			var ci := int(x * gx / W)
			var d1_sq := INF
			var d2_sq := INF
			var best := 0
			for dj in range(-1, 2):
				var jsum := cj + dj
				var jj := jsum % gy
				var wy := 0.0
				if jsum < 0:
					jj = jsum + gy
					wy = -float(H)
				elif jsum >= gy:
					wy = float(H)
				var row := jj * gx
				for di in range(-1, 2):
					var isum := ci + di
					var ii := isum % gx
					var wx := 0.0
					if isum < 0:
						ii = isum + gx
						wx = -float(W)
					elif isum >= gx:
						wx = float(W)
					var idx := row + ii
					var dx := (float(x) - (sx[idx] + wx)) * 0.8
					var dy := float(y) - (sy[idx] + wy)
					var d_sq := dx * dx + dy * dy
					if d_sq < d1_sq:
						d2_sq = d1_sq
						d1_sq = d_sq
						best = idx
					elif d_sq < d2_sq:
						d2_sq = d_sq
			var d1 := sqrt(d1_sq)
			var edge := sqrt(d2_sq) - d1
			var dark := 1.0 - (clampf(d1 / 14.0, 0.0, 0.25) + rng.randf() * 0.05)
			var r := tr[best] * dark
			var g := tg[best] * dark
			var b := tb[best] * dark
			if edge < 1.6:
				var t := edge / 1.6 * 0.4
				r = 0.27 + (r - 0.27) * t
				g = 0.26 + (g - 0.26) * t
				b = 0.24 + (b - 0.24) * t
			bytes[off] = clampi(int(r * 255.0 + 0.5), 0, 255)
			bytes[off + 1] = clampi(int(g * 255.0 + 0.5), 0, 255)
			bytes[off + 2] = clampi(int(b * 255.0 + 0.5), 0, 255)
			off += 3
	var img := Image.create_from_data(W, H, false, Image.FORMAT_RGB8, bytes)
	img.generate_mipmaps()
	out.append(img)

func _fieldstone_tex() -> ImageTexture:
	if _fieldstone_cache != null:
		return _fieldstone_cache
	if _stone_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_stone_task)
		_stone_task = -1
	if _stone_out.is_empty():
		_build_fieldstone_image(_stone_out)
	_fieldstone_cache = ImageTexture.create_from_image(_stone_out[0])
	_stone_out.clear()
	return _fieldstone_cache

func _emit(st: SurfaceTool, label: String, mat: Material, collide: bool, shadow := true) -> MeshInstance3D:
	st.generate_normals()
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.name = label
	mi.mesh = mesh
	mi.material_override = mat
	if not shadow: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	if collide:
		var body := StaticBody3D.new()
		body.name = label + "_collision"
		var cs := CollisionShape3D.new()
		cs.shape = mesh.create_trimesh_shape()
		body.add_child(cs)
		add_child(body)
	return mi

# Godot's front face is clockwise seen from the front: tri() orders by an outward hint.
func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, hint: Vector3, uv := false) -> void:
	if (b - a).cross(c - a).dot(hint) > 0.0:
		var t := b
		b = c
		c = t
	for v in [a, b, c]:
		if uv: st.set_uv(Vector2(v.x, v.z) * 0.25)
		st.add_vertex(v)

func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, hint: Vector3) -> void:
	_tri(st, a, b, c, hint)
	_tri(st, a, c, d, hint)

func _build_deck(dc: Vector2) -> void:
	var n := 40
	var top := SurfaceTool.new()
	top.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wall := SurfaceTool.new()
	wall.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c3 := Vector3(dc.x, deck_y, dc.y)
	for i in n:
		var t0 := TAU * i / n
		var t1 := TAU * (i + 1) / n
		var q0 := _p(dc, DECK_A, DECK_B, t0)
		var q1 := _p(dc, DECK_A, DECK_B, t1)
		var a := Vector3(q0.x, deck_y, q0.y)
		var b := Vector3(q1.x, deck_y, q1.y)
		_tri(top, c3, a, b, Vector3.UP)
		var lip := 0.06  # a slim concrete cap over the stone
		var g0 := minf(_gy(q0), deck_y - 0.2) - 0.35
		var g1 := minf(_gy(q1), deck_y - 0.2) - 0.35
		var out := Vector3((q0.x + q1.x) * 0.5 - dc.x, 0, (q0.y + q1.y) * 0.5 - dc.y)
		_quad(top, a, b, b + out.normalized() * 0.08 - Vector3(0, lip, 0), a + out.normalized() * 0.08 - Vector3(0, lip, 0), out + Vector3.UP * 0.2)
		_quad(wall, Vector3(a.x, deck_y - lip, a.z), Vector3(b.x, deck_y - lip, b.z), Vector3(b.x, g1, b.z), Vector3(a.x, g0, a.z), out)
	_emit(top, "TD_Stage_deck", mats.concrete, true)
	_emit(wall, "TD_Stage_fieldstone_wall", mats.stone, true)

func _build_steps(dc: Vector2) -> void:
	# Side steps at the front corner away from the Wyche Pavilion (the photo: Pavilion on the left, steps on the
	# right), climbing back toward the deck along -FWD.
	var th := -1.05
	var edge := _p(dc, DECK_A, DECK_B, th)
	var s := Vector2(s3.x, s3.z)
	var f := Vector2(f3.x, f3.z)
	var width := 2.6
	var risers := 5
	var rise := DECK_H / risers
	var tread := 0.36
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cheek := SurfaceTool.new()
	cheek.begin(Mesh.PRIMITIVE_TRIANGLES)
	var start := edge - f * 0.25  # tuck the top tread under the deck's lip
	for k in risers:
		var y_top := deck_y - rise * k
		var y_bot := deck_y - rise * (k + 1)
		var n0 := start + f * (tread * k)
		var n1 := start + f * (tread * (k + 1))
		var a := n0 - s * width * 0.5
		var b := n0 + s * width * 0.5
		var c := n1 + s * width * 0.5
		var d := n1 - s * width * 0.5
		var g := minf(_gy(n1), y_bot) - 0.3
		_quad(st, Vector3(a.x, y_top, a.y), Vector3(b.x, y_top, b.y), Vector3(c.x, y_top, c.y), Vector3(d.x, y_top, d.y), Vector3.UP)
		_quad(st, Vector3(d.x, y_top, d.y), Vector3(c.x, y_top, c.y), Vector3(c.x, y_bot, c.y), Vector3(d.x, y_bot, d.y), f3)
		for side in [-1.0, 1.0]:
			var e0: Vector2 = n0 + s * width * 0.5 * side
			var e1: Vector2 = n1 + s * width * 0.5 * side
			_quad(cheek, Vector3(e0.x, y_top, e0.y), Vector3(e1.x, y_top, e1.y), Vector3(e1.x, g, e1.y), Vector3(e0.x, g, e0.y), s3 * side)
	_emit(st, "TD_Stage_side_steps", mats.concrete, true)
	_emit(cheek, "TD_Stage_step_cheeks", mats.stone, true)
	# a slim handrail down the steps' middle, as in the photo
	var r0 := start + f * 0.1
	var r1 := start + f * (tread * risers + 0.2)
	_tube_mesh([[Vector3(r0.x, deck_y + 0.9, r0.y), Vector3(r1.x, deck_y - DECK_H + 0.9, r1.y)]], 0.03, "TD_Stage_handrail", mats.tube, 6)

func _build_sign(dc: Vector2) -> void:
	# "TD Stage" on the stone face, front and a little toward the steps: TD's green box with white letters.
	var th := 0.32
	var q := _p(dc, DECK_A, DECK_B, th)
	var n := (f3 * cos(th) * DECK_B + s3 * sin(th) * DECK_A).normalized()  # the ellipse's outward normal there
	var at := Vector3(q.x, deck_y - 0.48, q.y) + n * 0.09
	var holder := Node3D.new()
	holder.name = "TD_Stage_sign"
	add_child(holder)
	holder.global_transform = Transform3D(Basis(Vector3.UP.cross(n), Vector3.UP, n), at)
	var box := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.62, 0.52, 0.05)
	box.mesh = bm
	box.material_override = mats.sign_glow
	box.position = Vector3(-0.42, 0, 0)
	holder.add_child(box)
	var td := Label3D.new()
	td.text = "TD"
	td.font_size = 64
	td.pixel_size = 0.0055
	td.outline_size = 0
	td.modulate = Color.WHITE
	td.position = Vector3(-0.42, 0, 0.03)
	td.shaded = false
	holder.add_child(td)
	var stage := Label3D.new()
	stage.text = "Stage"
	stage.font_size = 64
	stage.pixel_size = 0.0058
	stage.outline_size = 0
	stage.modulate = Color(0.96, 0.96, 0.94)
	stage.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	stage.position = Vector3(-0.04, -0.02, 0.03)
	holder.add_child(stage)

# Tubes as 6-sided prisms along polylines (one mesh per call).
func _tube_mesh(lines: Array, r: float, label: String, mat: Material, sides := 6) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for line in lines:
		for i in line.size() - 1:
			var a: Vector3 = line[i]
			var b: Vector3 = line[i + 1]
			var d := (b - a).normalized()
			var u := d.cross(Vector3.UP)
			if u.length() < 0.1: u = d.cross(Vector3.RIGHT)
			u = u.normalized()
			var v := d.cross(u).normalized()
			for k in sides:
				var t0 := TAU * k / sides
				var t1 := TAU * (k + 1) / sides
				var o0 := (u * cos(t0) + v * sin(t0)) * r
				var o1 := (u * cos(t1) + v * sin(t1)) * r
				_quad(st, a + o0, b + o0, b + o1, a + o1, (o0 + o1))
	return _emit(st, label, mat, false)

func _build_canopy() -> void:
	var n := 48
	# membrane: polar grid spanning the ring
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 4
	for i in n:
		var t0 := TAU * i / n
		var t1 := TAU * (i + 1) / n
		for k in rings:
			var r0 := float(k) / rings
			var r1 := float(k + 1) / rings * 0.985
			var a := _membrane(r0, t0)
			var b := _membrane(r0, t1)
			var c := _membrane(r1, t1)
			var d := _membrane(r1, t0)
			if k == 0: _tri(st, a, c, d, Vector3.UP)
			else: _quad(st, a, b, c, d, Vector3.UP)
	_emit(st, "TD_Stage_membrane", mats.membrane, false, false)
	# frame: the perimeter ring, a spine along the long axis and ribs across it, under the membrane
	var ring_line := []
	for i in n + 1: ring_line.append(_ring(TAU * i / n))
	var frame := [ring_line]
	var spine := []
	for k in 13:
		var tt := lerpf(-1.0, 1.0, float(k) / 12.0)
		spine.append(_membrane(absf(tt), PI * 0.5 if tt >= 0.0 else PI * 1.5) - Vector3(0, 0.18, 0))
	frame.append(spine)
	for j in 7:
		var across := lerpf(-0.78, 0.78, float(j) / 6.0)
		var rib := []
		for k in 9:
			var along := lerpf(-1.0, 1.0, float(k) / 8.0)
			# a point inside the unit disc: across the long axis = sin component, along FWD = cos component
			var x := along * sqrt(maxf(0.0, 1.0 - across * across))
			var r := sqrt(x * x + across * across)
			var th := atan2(across, x)
			rib.append(_membrane(minf(r, 0.995), th) - Vector3(0, 0.15, 0))
		frame.append(rib)
	_tube_mesh(frame, TUBE, "TD_Stage_canopy_frame", mats.tube, 6)
	# slanted V columns: from a footing near the deck to two points on the ring
	var col_lines := []
	var body := StaticBody3D.new()
	body.name = "TD_Stage_columns_collision"
	add_child(body)
	for spec in [[2.25, 0.2], [2.95, 0.2], [3.6, 0.2], [4.35, 0.18]]:
		var th: float = spec[0]
		var fq := _p(_deck_center(), DECK_A + 0.9, DECK_B + 0.9, th)
		var foot := Vector3(fq.x, _gy(fq) - 0.1, fq.y)
		for dth in [-spec[1], spec[1]]:
			var top := _ring(th + dth + 0.12)
			col_lines.append([foot, top])
			var cs := CollisionShape3D.new()
			var cyl := CylinderShape3D.new()
			cyl.radius = 0.24
			cyl.height = foot.distance_to(top)
			cs.shape = cyl
			var dir := (top - foot).normalized()
			var x := dir.cross(Vector3.FORWARD if absf(dir.z) < 0.9 else Vector3.RIGHT).normalized()
			cs.transform = Transform3D(Basis(x, dir, x.cross(dir)), (foot + top) * 0.5)
			body.add_child(cs)
	_tube_mesh(col_lines, 0.24, "TD_Stage_columns", mats.tube, 8)

func _build_rig() -> void:
	# A lighting truss hung under the front arc, a row of lamps on it, and a line-array speaker hang at each end.
	var truss := []
	var lamp_xf: Array[Transform3D] = []
	var arc0 := -1.0
	var arc1 := 1.0
	var steps := 14
	for k in steps + 1:
		var th := lerpf(arc0, arc1, float(k) / steps)
		var q := _ring(th) * Vector3(1, 0, 1) + Vector3(0, _ring(th).y, 0)
		var inward := (Vector3(CENTER.x, q.y, CENTER.y) - q).normalized()
		truss.append(q + inward * 1.1 - Vector3(0, 0.9, 0))
	for k in truss.size() - 1:
		for m in 3:
			var a: Vector3 = truss[k].lerp(truss[k + 1], m / 3.0)
			lamp_xf.append(Transform3D(Basis(), a - Vector3(0, 0.22, 0)))
	_tube_mesh([truss, truss.map(func(v): return v + Vector3(0, 0.3, 0))], 0.05, "TD_Stage_light_truss", mats.dark, 6)
	# hangers from the ring to the truss
	var hang := []
	for k in [0, 4, 7, 10, 14]:
		var th := lerpf(arc0, arc1, float(k) / steps)
		hang.append([_ring(th) - Vector3(0, 0.2, 0), truss[k] + Vector3(0, 0.3, 0)])
	_tube_mesh(hang, 0.025, "TD_Stage_hangers", mats.dark, 4)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var lm := CylinderMesh.new()
	lm.top_radius = 0.11
	lm.bottom_radius = 0.13
	lm.height = 0.28
	lm.radial_segments = 6
	lm.rings = 1
	mm.mesh = lm
	mm.instance_count = lamp_xf.size()
	for i in lamp_xf.size(): mm.set_instance_transform(i, lamp_xf[i])
	var lamps := MultiMeshInstance3D.new()
	lamps.name = "TD_Stage_lamps"
	lamps.multimesh = mm
	lamps.material_override = mats.lamp
	lamps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lamps)
	# line arrays
	var smm := MultiMesh.new()
	smm.transform_format = MultiMesh.TRANSFORM_3D
	var sb := BoxMesh.new()
	sb.size = Vector3(0.9, 0.32, 0.55)
	smm.mesh = sb
	var sx: Array[Transform3D] = []
	for th in [-1.25, 1.25]:
		var top := _ring(th)
		var inward := (Vector3(CENTER.x, top.y, CENTER.y) - top).normalized()
		var at := top + inward * 1.3 - Vector3(0, 0.6, 0)
		var face := (f3 + inward * 0.4).normalized()
		var b := Basis(Vector3.UP.cross(face).normalized(), Vector3.UP, face)
		for k in 6:
			var tilt := Basis(b.x, 0.05 * k)  # the J-curve of a line array
			sx.append(Transform3D(tilt * b, at - Vector3(0, 0.34 * k, 0) + face * 0.02 * k * k))
		hang.clear()
	smm.instance_count = sx.size()
	for i in sx.size(): smm.set_instance_transform(i, sx[i])
	var spk := MultiMeshInstance3D.new()
	spk.name = "TD_Stage_line_arrays"
	spk.multimesh = smm
	spk.material_override = mats.dark
	add_child(spk)
	# lights: two show washes from the truss, one soft fill under the membrane (no shadows; off by day)
	for spec in [[-0.5, 2.0], [0.5, 2.0], [PI, 0.0]]:
		var l := OmniLight3D.new()
		var th: float = spec[0]
		var q := _ring(th)
		var inward := (Vector3(CENTER.x, q.y, CENTER.y) - q).normalized()
		l.position = q + inward * 2.4 - Vector3(0, 1.4, 0)
		if spec[1] == 0.0: l.position = Vector3(CENTER.x, deck_y + 3.2, CENTER.y) - f3 * 2.0
		l.omni_range = 13.0
		l.omni_attenuation = 1.2
		l.shadow_enabled = false
		l.light_energy = 0.0
		l.visible = false
		add_child(l)
		lights.append(l)

func _build_lawn(dc: Vector2) -> void:
	# The mown audience lawn in front: mow stripes as vertex colour over the terrain (visual only).
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lc := dc + Vector2(f3.x, f3.z) * (DECK_A + 9.0)
	var A := 9.5
	var B := 13.0
	var n := 32
	var rings := 6
	var pts := {}
	for k in rings + 1:
		for i in n:
			var r := float(k) / rings
			var q := _p(lc, A * r, B * r, TAU * i / n)
			pts[Vector2i(k, i)] = Vector3(q.x, _gy(q) + 0.06, q.y)
	var c0 := Vector3(lc.x, _gy(lc) + 0.06, lc.y)
	var s2 := Vector2(s3.x, s3.z)
	var col := func(v: Vector3, r: float) -> Color:
		var stripe := int(floor((Vector2(v.x, v.z) - lc).dot(s2) / 2.2)) % 2
		var c := Color(0.34, 0.5, 0.22) if stripe == 0 else Color(0.4, 0.57, 0.26)
		return Color(c.r, c.g, c.b, 1.0).lerp(Color(0.36, 0.47, 0.25), clampf((r - 0.8) * 5.0, 0.0, 1.0))
	for k in rings:
		for i in n:
			var j := (i + 1) % n
			var a: Vector3 = c0 if k == 0 else pts[Vector2i(k, i)]
			var b: Vector3 = c0 if k == 0 else pts[Vector2i(k, j)]
			var c: Vector3 = pts[Vector2i(k + 1, j)]
			var d: Vector3 = pts[Vector2i(k + 1, i)]
			var r0 := float(k) / rings
			var r1 := float(k + 1) / rings
			for tri in ([[a, c, d, r0, r1, r1]] if k == 0 else [[a, b, c, r0, r0, r1], [a, c, d, r0, r1, r1]]):
				var verts := [tri[0], tri[1], tri[2]]
				var rr := [tri[3], tri[4], tri[5]]
				if (verts[1] - verts[0]).cross(verts[2] - verts[0]).dot(Vector3.UP) > 0.0:
					verts = [verts[0], verts[2], verts[1]]
					rr = [rr[0], rr[2], rr[1]]
				for m in 3:
					st.set_color(col.call(verts[m], rr[m]))
					st.add_vertex(verts[m])
	var mi := _emit(st, "TD_Stage_lawn", mats.lawn, false, false)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
