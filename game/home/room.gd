extends Node3D
# b36 HOME: the cottage interior (docs/CHECKPOINT-b36-home.md). One open mill-house room, 9 x 7 m, 3 m ceiling, built under
# lifestyle.room (ROOM_Y) while the city is suspended. Walls and ceiling are single-sided quads that face into the room
# (shadow casting double-sided), so a camera outside them - the placement overview, or the third-person camera when it
# rises above the ceiling - sees straight in: the Sims-style cutaway for free. Colliders are separate boxes.
# Grid: 0.5 m cells, GX x GZ on the floor; walls 0 back (z = -RD/2, u along +x), 1 left (x = -RW/2, u along +z),
# 2 right (x = +RW/2, u along +z). The front wall (door, a window) takes no wall decor.
const KIT = preload("res://home/decor_kit.gd")
const TRIM = preload("res://home/room_trim.gd")
const RW := 9.0
const RD := 7.0
const RH := 3.0
const CELL := 0.5
const GX := 18
const GZ := 14
const BAND_Y := {"mid": 1.62, "high": 2.5}
const SILL := 0.9
const HEAD := 2.1
# openings per wall: [centre u (m from the wall's start), width, bottom, top]
const OPENINGS := {
	0: [[2.25, 1.2, SILL, HEAD], [6.25, 1.2, SILL, HEAD]],      # back: two windows
	1: [[5.6, 1.0, SILL, HEAD]],                                  # left: a window beside the fireplace
	2: [[2.5, 1.2, SILL, HEAD]],                                  # right
	3: [[2.5, 1.2, SILL, HEAD], [7.4, 1.0, 0.0, 2.15]],           # front: a window and the door (u from the left)
}
const DOOR := Vector3(2.9, 0.0, 3.5)          # the inside of the front door (room local)
const SPAWN := Vector3(2.9, 0.05, 2.55)
const CATALOG := Vector3(1.55, 0.0, 3.12)     # the Cottage Catalog stand by the door
const FIRE := Vector3(-4.5, 0.0, 0.0)         # the fireplace on the left wall
const MANTEL_TOP := 1.32
# floor cells fixtures keep (i, j): the fireplace + hearth, the catalog stand, the door swing
static func fixed_cells() -> Dictionary:
	var out := {}
	for i in 2:
		for j in range(5, 9): out[Vector2i(i, j)] = "the fireplace"
	for i in range(2, 4):
		for j in range(13, 14): out[Vector2i(i + 9, j)] = "the catalog stand"
	for i in range(13, 17):
		for j in range(12, 14): out[Vector2i(i, j)] = "the front door"
	return out
# mantel slots: the surface the trophies go to first (cells along the left wall)
static func mantel_cells() -> Array:
	return [Vector2i(0, 5), Vector2i(0, 6), Vector2i(0, 7), Vector2i(0, 8)]
static func wall_len(w: int) -> int:
	return GX if w == 0 else GZ
# wall cells a window covers in the mid band (decor there would sit over the glass)
static func window_cells(w: int) -> Dictionary:
	var out := {}
	for o in OPENINGS.get(w, []):
		var a: float = o[0] - o[1] * 0.5 - 0.15
		var b: float = o[0] + o[1] * 0.5 + 0.15
		for u in wall_len(w):
			var c0 := u * CELL
			var c1 := c0 + CELL
			if c1 > a and c0 < b: out[u] = true
	return out

var wall_mat := StandardMaterial3D.new()
var floor_mat := StandardMaterial3D.new()
var pane_mat := StandardMaterial3D.new()
var ceiling_light := OmniLight3D.new()
var fire_light := OmniLight3D.new()
var fire_glow: MeshInstance3D
var cutaway := false
var front_open := false           # home/house_view.gd: the front wall shows and hides by itself like the other three
var wall_parts := [[],[],[]]
var hung := [[],[],[]]            # home.gd: the pictures on each wall go with it while she sees the room from outside
var front_dressing: Array = []    # the front wall's trim and door (hidden in the placement overview)
var catalog_stand: Node3D
var decor_root := Node3D.new()
var _t := 0.0
var lit_fire := true
var lamps := 1.0                  # 0 while she sleeps (home/nights.gd): the pendant, the lamps and their shades
var _sunbeam: SpotLight3D
var _shaft: MeshInstance3D
# b40 HOME: the cosy pass (LOOK_B40 flips it back to the b36 room for an A/B): window views that follow the hour and the
# season, a two-tone beadboard wainscot, ceiling beams, a welcome mat and coat pegs by the door, the memory board
# (letters' postcards and your own postcards) on the front wall, warmer lamp-lit nights.
static var LOOK_B40 := true  # a static var so the stills can render the b36 room too
var wainscot_mat := StandardMaterial3D.new()
var view_mats: Array[StandardMaterial3D] = []
var window_panes: Array[MeshInstance3D] = []
var live_windows := false
var ceiling_dressing: Array = []  # hidden in the placement overview (the camera looks down through the ceiling)
var memory_root: Node3D
var night_k := 0.0
var _view_key := ""
const BOARD := Vector3(0.05, 1.5, 3.47)    # the memory board's centre on the front wall (room local)
const BOARD_SIZE := Vector2(1.8, 1.0)

static var _tex := {}

func _ready():
	name = "HomeRoom"
	decor_root.name = "Decor"
	add_child(decor_root)
	_textures()
	_floor()
	_walls()
	_ceiling()
	_fixtures()
	if LOOK_B40: _cosy()
	ceiling_light.position = Vector3(0, RH - 0.35, 0.2)
	ceiling_light.omni_range = 9.5
	ceiling_light.light_energy = 0.9
	ceiling_light.light_color = Color("ffe2b8")
	ceiling_light.omni_attenuation = 0.8
	add_child(ceiling_light)
	fire_light.position = FIRE + Vector3(0.7, 0.5, 0)
	fire_light.omni_range = 4.2
	fire_light.light_color = Color("ff9a4a")
	fire_light.light_energy = 1.2
	add_child(fire_light)

# --- textures: beadboard walls, pine floorboards (tinted by the chosen colour) -------------------------------------
static func beadboard() -> Texture2D:
	if _tex.has("bead"): return _tex.bead
	var img := Image.create(128, 128, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 36
	for y in 128:
		for x in 128:
			var b := x % 16
			var v := 0.93 + rng.randf() * 0.04
			if b == 0: v = 0.62
			elif b == 1: v = 0.78
			elif b == 8: v = 0.86
			elif b == 15: v = 1.0
			img.set_pixel(x, y, Color(v, v, v))
	img.generate_mipmaps()
	_tex.bead = ImageTexture.create_from_image(img)
	return _tex.bead

static func planks() -> Texture2D:
	if _tex.has("plank"): return _tex.plank
	var img := Image.create(128, 128, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1901
	var rows := 8
	var offs := []
	var tones := []
	for r in rows:
		offs.append(rng.randi_range(0, 127))
		tones.append([rng.randf_range(0.82, 1.0), rng.randf_range(0.82, 1.0)])
	for y in 128:
		var r := y / 16
		for x in 128:
			var seg := int((x + offs[r]) / 64) % 2
			var v: float = tones[r][seg]
			v *= 0.94 + 0.06 * sin((x + offs[r]) * 0.35 + sin(y * 0.7) * 2.0)  # grain
			if y % 16 == 0: v *= 0.55
			if (x + offs[r]) % 64 == 0: v *= 0.6
			img.set_pixel(x, y, Color(v, v * 0.98, v * 0.95))
	img.generate_mipmaps()
	_tex.plank = ImageTexture.create_from_image(img)
	return _tex.plank

func _textures():
	wall_mat.albedo_texture = beadboard()
	wall_mat.uv1_triplanar = true
	wall_mat.uv1_world_triplanar = false
	wall_mat.uv1_scale = Vector3(1.2, 1.2, 1.2)
	wall_mat.roughness = 0.9
	floor_mat.albedo_texture = planks()
	floor_mat.uv1_triplanar = true
	floor_mat.uv1_scale = Vector3(0.62, 0.62, 0.62)
	floor_mat.roughness = 0.62
	pane_mat.albedo_color = Color("dfeaf2")
	pane_mat.emission_enabled = true
	pane_mat.emission = Color("e8f1f7")
	pane_mat.emission_energy_multiplier = 0.9
	pane_mat.roughness = 0.1

func apply_colors(wall: Color, floor_c: Color):
	wall_mat.albedo_color = wall
	floor_mat.albedo_color = floor_c.lightened(0.15)
	wainscot_mat.albedo_color = wall.darkened(0.16).lerp(Color("8a6a4a"), 0.12)

# Windows: daylight, a warm dusk, then a deep blue night (the city is not drawn while inside).
func set_time(night: float, hour: float, season: String):
	var dusk := clampf(1.0 - absf(hour - 19.0) / 1.6, 0.0, 1.0) + clampf(1.0 - absf(hour - 6.8) / 1.2, 0.0, 1.0)
	var day := Color("e3eef6").lerp(Color("f2c58e"), clampf(dusk, 0.0, 1.0) * 0.8)
	var c := day.lerp(Color("1d2a45"), night)
	pane_mat.albedo_color = c
	pane_mat.emission = c
	pane_mat.emission_energy_multiplier = lerpf(0.95, 0.12, night)
	ceiling_light.light_energy = lerpf(0.55, 1.25, night)
	lit_fire = season in ["fall", "winter"] or night > 0.5
	night_k = night
	if LOOK_B40:
		# nights are lamp-lit: the pendant dims and warms, the lamps (home.gd) and the fire carry the room
		ceiling_light.light_energy = lerpf(0.6, 0.55, night)
		ceiling_light.light_color = Color("ffe2b8").lerp(Color("ffc888"), night)
		ceiling_light.omni_range = lerpf(9.5, 6.5, night)
		var key := "%s|%s" % [view_phase(hour), season]
		if key != _view_key and not live_windows:
			_view_key = key
			for vm in view_mats: vm.albedo_texture = window_view(view_phase(hour), season, int(vm.get_meta("variant", 0)))
	ceiling_light.light_energy *= lamps
	fire_light.visible = lit_fire
	if fire_glow: fire_glow.visible = lit_fire

# The morning comes in through the right-hand window (it looks southeast), over the bed that stands there and across the
# floor, longer the lower the sun stands. The wall itself cuts the light into a window with its bars, and a faint shaft
# hangs in the air. k 0..1, height: the sun in degrees.
func sunlight(k: float, height: float):
	var on: bool = k > .01 and wall_parts[2][0].visible
	if not on:
		if _sunbeam: _sunbeam.visible = false
		return
	var opening: Array = OPENINGS[2][0]
	var window := Vector3(RW * .5, (SILL + HEAD) * .5, opening[0] - RD * .5)
	if _sunbeam == null:
		_sunbeam = SpotLight3D.new()
		_sunbeam.name = "MorningSun"
		_sunbeam.spot_range = 24.0
		_sunbeam.spot_attenuation = 0.0
		_sunbeam.spot_angle = 7.5
		_sunbeam.spot_angle_attenuation = 9.0
		_sunbeam.shadow_enabled = true
		_sunbeam.shadow_bias = .02
		_sunbeam.shadow_blur = .7
		add_child(_sunbeam)
		_shaft = MeshInstance3D.new()
		_shaft.mesh = TRIM.shaft(opening[1], HEAD - SILL)
		_shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_sunbeam.add_child(_shaft)
		_shaft.top_level = true
	var tilt := deg_to_rad(clampf(height * 1.2, 16.0, 38.0))
	var way := Vector3(-cos(tilt) * cos(.30), -sin(tilt), -cos(tilt) * sin(.30))
	_sunbeam.position = window - way * 9.0
	_sunbeam.basis = Basis.looking_at(way, Vector3.UP)
	_sunbeam.light_color = Color("ffa758").lerp(Color("ffdca4"), smoothstep(6.0, 30.0, height))
	_sunbeam.light_energy = 11.0 * k
	# Along its own Z the shaft leans with the light; its opening stays in the plane of the window.
	_shaft.global_transform = global_transform * Transform3D(Basis(Vector3(0, 0, 1), Vector3.UP, way), window)
	_shaft.set_instance_shader_parameter("glow", Color(_sunbeam.light_color, k))
	_sunbeam.visible = true

func _process(dt: float):
	_t += dt
	if cutaway: _update_cutaway()
	if lit_fire:
		fire_light.light_energy = .74 + .092 * sin(_t * 5.3) + .04 * sin(_t * 10.1 + 1.0)

# --- shell --------------------------------------------------------------------------------------------------------
func _mesh(m: Mesh, mat: Material, xf := Transform3D.IDENTITY, two_sided_shadow := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.transform = xf
	if two_sided_shadow: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	add_child(mi)
	return mi

func _collider(center: Vector3, size: Vector3):
	var b := StaticBody3D.new()
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = size
	c.shape = s
	b.add_child(c)
	b.position = center
	add_child(b)

func _floor():
	var pm := PlaneMesh.new()
	pm.size = Vector2(RW, RD)
	_mesh(pm, floor_mat)
	_collider(Vector3(0, -0.15, 0), Vector3(RW + 1.0, 0.3, RD + 1.0))
	# the cut floor edge seen from the overview
	var k := KIT.new()
	k.box(Vector3(0, -0.12, 0), Vector3(RW + 0.3, 0.24, RD + 0.3), Color("3b2a20"))
	var edge: Node3D = k.finish()
	edge.position.y = -0.005
	add_child(edge)

# One wall: inward-facing quads around its openings. w: 0 back, 1 left, 2 right, 3 front.
func _wall_xf(w: int) -> Transform3D:
	match w:
		0: return Transform3D(Basis(), Vector3(-RW * 0.5, 0, -RD * 0.5))                       # u -> +x, faces +z
		1: return Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-RW * 0.5, 0, RD * 0.5))   # u -> -z?  (see below)
		2: return Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(RW * 0.5, 0, -RD * 0.5))
		_: return Transform3D(Basis(Vector3.UP, PI), Vector3(RW * 0.5, 0, RD * 0.5))
	return Transform3D.IDENTITY

func _wall_part(w: int, node: Node3D):
	if w==3: front_dressing.append(node)
	else: wall_parts[w].append(node)

func _walls():
	for w in 4:
		var length := RW if w in [0, 3] else RD
		var xf := _wall_xf(w)
		# wall-local: x along the wall from 0..length, y up, +z into the room. Left wall: local x runs from the front
		# corner to the back, so its openings use mirrored u (OPENINGS are listed in the grid's u, 0 at the back).
		var ops: Array = []
		for o in OPENINGS.get(w, []):
			var u: float = o[0]
			if w == 1: u = length - u
			if w == 3: u = length - u
			ops.append([u, o[1], o[2], o[3]])
		ops.sort_custom(func(a, b): return a[0] < b[0])
		var x := 0.0
		var rects: Array = []
		for o in ops:
			var a: float = o[0] - o[1] * 0.5
			var b: float = o[0] + o[1] * 0.5
			if a > x: rects.append(Rect2(x, 0, a - x, RH))
			if o[2] > 0.0: rects.append(Rect2(a, 0, b - a, o[2]))
			rects.append(Rect2(a, o[3], b - a, RH - o[3]))
			x = b
		if x < length: rects.append(Rect2(x, 0, length - x, RH))
		for r: Rect2 in rects:
			var q := QuadMesh.new()
			q.size = r.size
			var mi := _mesh(q, wall_mat, xf * Transform3D(Basis(), Vector3(r.position.x + r.size.x * 0.5, r.position.y + r.size.y * 0.5, 0)))
			_wall_part(w,mi)
		# one solid collider per wall (glass and the shut door included), thick and outside the room
		var along := xf.basis * Vector3(length + 0.6, 0, 0)
		_collider(xf * Vector3(length * 0.5, RH * 0.5 + 0.5, -0.2), Vector3(maxf(absf(along.x), 0.4), RH + 1.0, maxf(absf(along.z), 0.4)))
		# glass in each opening but the door, frames, sills, curtains; skirting and crown along the run
		var k := KIT.new()
		for o in ops:
			var a: float = o[0] - o[1] * 0.5
			var b: float = o[0] + o[1] * 0.5
			if o[2] <= 0.0:  # the door: an inside face, panels and a brass knob
				k.box(Vector3(o[0], o[3] * 0.5, -0.04), Vector3(o[1], o[3], 0.05), Color("5d7f6a"))
				for py in [0.55, 1.5]:
					for px in [-0.22, 0.22]: k.box(Vector3(o[0] + px, py, -0.012), Vector3(0.32, 0.62, 0.02), Color("6c8f79"))
				k.ball(Vector3(o[0] + o[1] * 0.38 * (-1.0 if w == 3 else 1.0), 1.0, 0.0), 0.035, Color("c9a14a"), 3)
				for side in [a, b]: k.box(Vector3(side, o[3] * 0.5, 0.02), Vector3(0.09, o[3] + 0.05, 0.05), Color("f3efe6"))
				k.box(Vector3(o[0], o[3] + 0.04, 0.02), Vector3(o[1] + 0.2, 0.09, 0.05), Color("f3efe6"))
				continue
			var pane := QuadMesh.new()
			pane.size = Vector2(o[1], o[3] - o[2])
			var pmat: Material = pane_mat
			if LOOK_B40:
				var vm := StandardMaterial3D.new()
				vm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				vm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
				vm.set_meta("variant", (w * 3 + int(o[0] * 10.0)) % 4)
				view_mats.append(vm)
				pmat = vm
			var pm := _mesh(pane, pmat, xf * Transform3D(Basis(), Vector3(o[0], (o[2] + o[3]) * 0.5, -0.08)), false)
			window_panes.append(pm)
			pm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_wall_part(w,pm)
			for side in [a, b]: k.box(Vector3(side, (o[2] + o[3]) * 0.5, 0.0), Vector3(0.08, o[3] - o[2] + 0.08, 0.06), Color("f3efe6"))
			k.box(Vector3(o[0], o[3], 0.0), Vector3(o[1] + 0.16, 0.08, 0.06), Color("f3efe6"))
			k.box(Vector3(o[0], o[2] - 0.02, 0.04), Vector3(o[1] + 0.24, 0.05, 0.14), Color("f3efe6"))   # sill
			k.box(Vector3(o[0], (o[2] + o[3]) * 0.5, -0.05), Vector3(0.04, o[3] - o[2], 0.03), Color("f3efe6"))  # muntins
			k.box(Vector3(o[0], (o[2] + o[3]) * 0.5, -0.05), Vector3(o[1], 0.04, 0.03), Color("f3efe6"))
			TRIM.curtains(k,o[0],o[1],o[2],o[3])
		k.box(Vector3(length * 0.5, 0.07, 0.012), Vector3(length, 0.14, 0.024), Color("f3efe6"))   # skirting
		k.box(Vector3(length * 0.5, RH - 0.05, 0.02), Vector3(length, 0.1, 0.04), Color("f3efe6"))  # crown
		k.box(Vector3(length * 0.5, 0.92, 0.008), Vector3(length, 0.04, 0.016), Color("f3efe6"))   # chair rail
		var n: Node3D = k.finish()
		n.transform = xf
		add_child(n)
		_wall_part(w,n)
		# the cutaway cap along the top of the wall
		var trim := KIT.new()
		trim.box(xf * Vector3(length * 0.5, RH + 0.01, -0.08), (xf.basis * Vector3(length + 0.3, 0.02, 0.18)).abs(), Color("4a3426"))
		var cap: Node3D = trim.finish()
		add_child(cap)
		_wall_part(w,cap)

func _ceiling():
	var q := PlaneMesh.new()
	q.size = Vector2(RW, RD)
	q.flip_faces = true   # face down into the room
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("f1ece2")
	m.albedo_texture = beadboard()
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(1.2, 1.2, 1.2)
	m.roughness = 0.95
	_mesh(q, m, Transform3D(Basis(), Vector3(0, RH, 0)))
	var k := KIT.new()  # a schoolhouse pendant
	k.cyl(Vector3(0, RH - 0.15, 0.2), 0.008, 0.3, Color("2a2a2a"), 4)
	k.cyl(Vector3(0, RH - 0.38, 0.2), 0.16, 0.2, Color("f6f1e4"), 10, 1, Basis(), 0.06)
	var n: Node3D = k.finish()
	add_child(n)
	ceiling_dressing.append(n)   # without the ceiling it would float in front of the back wall

func _fixtures():
	# the fireplace: brick chest, firebox, hearth, a pine mantel (trophies land here first)
	var k := KIT.new()
	var g := KIT.new()
	TRIM.hearth(k,g,FIRE,MANTEL_TOP)
	add_child(k.finish())
	fire_glow = g.finish().get_child(0)
	# Lamp shades use a uniform, bright warm emission. Here the individual
	# flame colors should be visible, from dark amber to a pale gold core.
	var coals := StandardMaterial3D.new()
	coals.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	coals.vertex_color_use_as_albedo = true
	coals.vertex_color_is_srgb = true
	coals.emission_enabled = true
	coals.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	coals.emission = Color("ffe2ad")
	coals.emission_energy_multiplier = .77
	fire_glow.material_override = coals
	fire_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fg: Node3D = fire_glow.get_parent()
	add_child(fg)
	_collider(FIRE + Vector3(0.3, 0.65, 0), Vector3(0.6, 1.3, 1.9))
	# the Cottage Catalog stand by the door: a slim table, an open catalog, a mail tray and a little sign
	var c := KIT.new()
	TRIM.writing_desk(c,CATALOG)
	catalog_stand = c.finish()
	catalog_stand.get_node("Mesh").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # with the front open the sun would draw it on the back of a sofa
	add_child(catalog_stand)
	_collider(CATALOG + Vector3(0, 0.42, 0), Vector3(0.8, 0.84, 0.42))

func _update_cutaway():
	var cam := get_viewport().get_camera_3d()
	if not cam: return
	var eye := to_local(cam.global_position)
	for w in wall_parts.size():
		var facing := _wall_xf(w).affine_inverse()*eye
		var show := not cutaway or facing.z>.0
		if not wall_parts[w].is_empty() and wall_parts[w][0].visible!=show:
			for segment in wall_parts[w]: segment.visible = show
			for piece in hung[w]:
				if is_instance_valid(piece): piece.visible = show or not front_open
	if front_open:
		_show(front_dressing, eye.z < RD * .5)
		_show(ceiling_dressing, eye.y < RH)

func _show(nodes: Array, on: bool):
	if nodes.is_empty() or not is_instance_valid(nodes[0]) or nodes[0].visible == on: return
	for n in nodes:
		if is_instance_valid(n): n.visible = on

# The decorating overview: no front wall and no ceiling, wherever the camera goes.
func show_front(on: bool):
	front_open = false
	cutaway = not on
	for w in hung:
		for piece in w:
			if is_instance_valid(piece): piece.visible = true
	_update_cutaway()
	for n in front_dressing + ceiling_dressing:
		if is_instance_valid(n): n.visible = on
	catalog_stand.visible = on

# Seen from outside its walls: whatever stands between the camera and the room steps aside.
func open_front(on: bool):
	show_front(true)
	front_open = on
	cutaway = on
	_update_cutaway()

func set_window_view(texture: Texture2D):
	var material := ShaderMaterial.new()
	material.shader = preload("res://home/window_view.gdshader")
	material.set_shader_parameter("neighborhood", texture)
	for pane in window_panes: pane.material_override = material
	live_windows = true

# --- grid helpers -----------------------------------------------------------------------------------------------------
static func cell_center(c: Vector2i) -> Vector3:
	return Vector3(-RW * 0.5 + (c.x + 0.5) * CELL, 0, -RD * 0.5 + (c.y + 0.5) * CELL)

static func cell_of(local: Vector3) -> Vector2i:
	return Vector2i(clampi(floori((local.x + RW * 0.5) / CELL), 0, GX - 1), clampi(floori((local.z + RD * 0.5) / CELL), 0, GZ - 1))

# --- b40 HOME: the cosy pass ----------------------------------------------------------------------------------------------
static func view_phase(hour: float) -> String:
	if hour < 5.4 or hour >= 20.6: return "night"
	if hour < 7.4: return "dawn"
	if hour < 16.8: return "day"
	if hour < 18.9: return "golden"
	return "dusk"

# The view out of a window: a painted 64 x 80 sky over the yard, the neighbours' roofs and the trees, in the hour's light
# and the season's leaves (Pinckney St porch lights at night). Cached per phase / season / variant.
static func window_view(phase: String, season: String, variant := 0) -> Texture2D:
	var key := "view|%s|%s|%d" % [phase, season, variant]
	if _tex.has(key): return _tex[key]
	var W := 64
	var H := 80
	var img := Image.create(W, H, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var sky: Array = {"dawn": [Color("f6c8a8"), Color("a9c3dd")], "day": [Color("cfe5f2"), Color("8fbfe0")], "golden": [Color("f7d79c"), Color("e9a46a")],
		"dusk": [Color("f0a27a"), Color("4b4a7a")], "night": [Color("1d2a4a"), Color("0d1630")]}[phase]
	var leaf: Color = {"spring": Color("8cbf5a"), "summer": Color("4f8a3c"), "fall": Color("d48a32"), "winter": Color("6d6458")}.get(season, Color("4f8a3c"))
	var leaf2: Color = {"spring": Color("e8b4c8"), "summer": Color("3f7334"), "fall": Color("b5502a"), "winter": Color("857a6c")}.get(season, Color("3f7334"))
	var lightk: float = {"dawn": 0.85, "day": 1.0, "golden": 0.92, "dusk": 0.55, "night": 0.22}[phase]
	var tint: Color = {"dawn": Color("ffd9c0"), "day": Color.WHITE, "golden": Color("ffd59a"), "dusk": Color("c89ab0"), "night": Color("6a7aa8")}[phase]
	var shade := func(c: Color) -> Color: return Color(c.r * tint.r * lightk, c.g * tint.g * lightk, c.b * tint.b * lightk)
	var ground := 62
	var roof_x := 8 + (variant * 17) % 30
	var roof_w := 26 + (variant * 7) % 10
	for y in H:
		for x in W:
			var c: Color = sky[1].lerp(sky[0], clampf(float(y) / 46.0, 0.0, 1.0))
			# far ridge (Paris Mountain on the horizon)
			var ridge: float = 40.0 + sin(x * 0.09 + variant) * 3.0 + sin(x * 0.21) * 1.2
			if y > ridge: c = shade.call(Color("7f93a8").lerp(Color("5f7690"), 0.4))
			# the neighbour's house across the yard: a gable roof and a wall
			var rx := x - roof_x
			var peak: float = 44.0 + absf(rx - roof_w * 0.5) * 0.55
			if rx >= 0 and rx < roof_w and y > peak: c = shade.call(Color("6d777c") if y < 52 else Color("e9dcc0") if variant % 2 == 0 else Color("b9d0d8"))
			if rx >= 0 and rx < roof_w and y > 52 and y < 59 and (rx % 9 > 3 and rx % 9 < 8) and y > 54:
				c = Color("ffcf7a") if phase in ["dusk", "night"] else shade.call(Color("40525e"))
			# trees: round crowns either side
			for tc in [[4 + variant * 3, 44, 11], [W - 6 - variant * 2, 40, 13]]:
				var d := Vector2(x - tc[0], (y - tc[1]) * 1.15).length()
				if d < tc[2] + rng.randf() * 1.5:
					c = shade.call(leaf.lerp(leaf2, clampf((y - tc[1] + tc[2]) / (2.0 * tc[2]), 0.0, 1.0) * 0.6))
					if season == "winter" and d > tc[2] * 0.55 and (x + y) % 3 != 0: c = sky[1].lerp(sky[0], clampf(float(y) / 46.0, 0.0, 1.0))
			if y >= ground: c = shade.call(Color("6f9a4a") if season != "winter" else Color("8d8f7a"))
			if y >= ground + 9: c = shade.call(Color("9a8f7d"))  # the sidewalk
			img.set_pixel(x, y, c)
	if phase == "night":
		for i in 18:
			var sx := rng.randi_range(0, W - 1)
			var sy := rng.randi_range(0, 30)
			if img.get_pixel(sx, sy).r < 0.2: img.set_pixel(sx, sy, Color("fff6d8"))
		for y in range(6, 13):  # the moon
			for x in range(44, 51):
				if Vector2(x - 47, y - 9).length() < 3.2: img.set_pixel(x, y, Color("f4ecd0"))
	elif phase in ["golden", "dawn"]:
		var sxp := 48 if phase == "golden" else 14
		for y in range(26, 40):
			for x in range(sxp - 7, sxp + 8):
				var d := Vector2(x - sxp, y - 33).length()
				if d < 4.5 and img.get_pixel(x, y).b > 0.3: img.set_pixel(x, y, Color("fff0c0"))
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_tex[key] = t
	return t

func _cosy():
	wainscot_mat.albedo_texture = beadboard()
	wainscot_mat.uv1_triplanar = true
	wainscot_mat.uv1_scale = Vector3(1.6, 1.6, 1.6)
	wainscot_mat.roughness = 0.85
	wainscot_mat.albedo_color = Color("c9b48f")
	# the wainscot: a darker beadboard band under the chair rail (the door opening excepted)
	for w in 4:
		var length := RW if w in [0, 3] else RD
		var xf := _wall_xf(w)
		var cuts: Array = []
		for o in OPENINGS.get(w, []):
			if o[2] <= 0.0:
				var u: float = length - float(o[0]) if w in [1, 3] else float(o[0])
				cuts.append([u - o[1] * 0.5, u + o[1] * 0.5])
		var x := 0.0
		cuts.sort_custom(func(a, b): return a[0] < b[0])
		cuts.append([length, length])
		for cut in cuts:
			if cut[0] - x > 0.05:
				var q := QuadMesh.new()
				q.size = Vector2(cut[0] - x, 0.78)
				var mi := _mesh(q, wainscot_mat, xf * Transform3D(Basis(), Vector3((x + cut[0]) * 0.5, 0.14 + 0.39, 0.006)))
				_wall_part(w,mi)
			x = cut[1]
	var k := KIT.new()
	# ceiling beams and a plank collar along the ridge line
	for z in [-2.3, 0.0, 2.3]:
		k.box(Vector3(0, RH - 0.12, z), Vector3(RW - 0.05, 0.18, 0.16), Color("7a5236"))
	var beams: Node3D = k.finish()
	add_child(beams)
	ceiling_dressing.append(beams)
	var mat := KIT.new()   # the welcome mat: with the front wall open it shows where the door is
	mat.box(DOOR + Vector3(0, 0.012, -0.75), Vector3(0.95, 0.024, 0.6), Color("8a5a3a"))
	mat.box(DOOR + Vector3(0, 0.026, -0.75), Vector3(0.8, 0.006, 0.45), Color("c9a061"))
	add_child(mat.finish())
	var d := KIT.new()
	# coat pegs with a cap and a tote, a little shelf over the catalog stand
	var pegs := Vector3(DOOR.x + 0.95, 1.62, RD * 0.5 - 0.03)
	d.box(pegs, Vector3(0.62, 0.09, 0.03), Color("a77a4b"))
	for i in 3:
		d.cyl(pegs + Vector3(-0.2 + i * 0.2, 0.0, -0.06), 0.018, 0.12, Color("6a4530"), 5, 0, Basis(Vector3.RIGHT, PI * 0.5))
	d.ball(pegs + Vector3(-0.2, -0.08, -0.1), 0.11, Color("3d6f8a"), 0, Vector3(1.0, 0.6, 1.0))   # a cap
	d.box(pegs + Vector3(0.0, -0.3, -0.08), Vector3(0.28, 0.36, 0.06), Color("d8c9a4"))          # a canvas tote
	d.box(pegs + Vector3(0.2, -0.22, -0.09), Vector3(0.05, 0.42, 0.05), Color("b8443a"))         # a scarf
	var mem := Vector3(BOARD.x, BOARD.y, RD * 0.5 - 0.02)
	TRIM.board(d,mem,BOARD_SIZE)
	var dn: Node3D = d.finish()
	add_child(dn)
	front_dressing.append(dn)
	memory_root = Node3D.new()
	memory_root.name = "MemoryBoard"
	add_child(memory_root)
	front_dressing.append(memory_root)

# The memory board: up to 8 cards, newest first; each {texture: Texture2D or null, kind: painted kind, color: pin / stripe}.
func set_memories(cards: Array):
	if not is_instance_valid(memory_root): return
	for c in memory_root.get_children(): c.free()
	var cols := 4
	var cw := 0.36
	var ch := 0.27
	var n := mini(cards.size(), 8)
	var k := KIT.new()
	for i in n:
		var cd: Dictionary = cards[i]
		var col := i % cols
		var row := i / cols
		var tilt := (float((i * 37) % 7) - 3.0) * 0.025
		var at := Vector3(BOARD.x - BOARD_SIZE.x * 0.5 + 0.24 + col * 0.44, BOARD.y + 0.22 - row * 0.42, RD * 0.5 - 0.054)
		var b := Basis(Vector3(0, 0, 1), tilt) * Basis(Vector3.UP, PI)
		k.box(at+Vector3(-.009,-.018,.009),Vector3(cw+.04,ch+.037,.002),Color("875733"),0,b)
		k.box(at, Vector3(cw + 0.04, ch + 0.04, 0.006), Color("f6f0e2"), 0, b)
		k.ball(at + b * Vector3(0, ch * 0.5 - 0.02, 0.0) + Vector3(0, 0, -0.01), 0.018, Color(str(cd.get("color", "c43a2a"))), 0)
		var m := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(cw - 0.02, ch - 0.04)
		m.mesh = q
		var mat := StandardMaterial3D.new()
		var tex = cd.get("texture")
		mat.albedo_texture = tex if tex is Texture2D else KIT.painted(str(cd.get("kind", "falls")))
		mat.roughness = 0.9
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		m.material_override = mat
		m.transform = Transform3D(b, at + Vector3(0, 0.01, -0.006))
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		memory_root.add_child(m)
	if n == 0:   # an empty board says what it is for
		var note := Vector3(BOARD.x, BOARD.y + 0.04, RD * 0.5 - 0.054)
		var hung := Basis(Vector3(0, 0, 1), 0.04) * Basis(Vector3.UP, PI)
		k.box(note, Vector3(0.62, 0.4, 0.006), Color("f6f0e2"), 0, hung)
		k.ball(note + Vector3(0, 0.17, -0.012), 0.018, Color("c43a2a"), 0)
		k.label("Pin a postcard\nhere", note + Vector3(0, -0.02, -0.006), 25, Color("5a3a26"), false, PI)
	var mesh: Node3D = k.finish()
	memory_root.add_child(mesh)
