extends Node3D
# b36 HOME: the cottage interior (docs/CHECKPOINT-b36-home.md). One open mill-house room, 9 x 7 m, 3 m ceiling, built under
# lifestyle.room (ROOM_Y) while the city is suspended. Walls and ceiling are single-sided quads that face into the room
# (shadow casting double-sided), so a camera outside them - the placement overview, or the third-person camera when it
# rises above the ceiling - sees straight in: the Sims-style cutaway for free. Colliders are separate boxes.
# Grid: 0.5 m cells, GX x GZ on the floor; walls 0 back (z = -RD/2, u along +x), 1 left (x = -RW/2, u along +z),
# 2 right (x = +RW/2, u along +z). The front wall (door, a window) takes no wall decor.
const KIT = preload("res://home/decor_kit.gd")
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
const CATALOG := Vector3(1.55, 0.0, 3.12)     # the Village Catalog stand by the door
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
var front_dressing: Array = []    # the front wall's trim and door (hidden in the placement overview)
var decor_root := Node3D.new()
var _t := 0.0
var lit_fire := true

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
	fire_light.visible = lit_fire
	if fire_glow: fire_glow.visible = lit_fire

func _process(dt: float):
	_t += dt
	if lit_fire:
		fire_light.light_energy = 1.1 + 0.25 * sin(_t * 7.3) + 0.15 * sin(_t * 13.1 + 1.0)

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

func _walls():
	var trim := KIT.new()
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
			if w == 3: front_dressing.append(mi)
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
			var pm := _mesh(pane, pane_mat, xf * Transform3D(Basis(), Vector3(o[0], (o[2] + o[3]) * 0.5, -0.08)), false)
			pm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if w == 3: front_dressing.append(pm)
			for side in [a, b]: k.box(Vector3(side, (o[2] + o[3]) * 0.5, 0.0), Vector3(0.08, o[3] - o[2] + 0.08, 0.06), Color("f3efe6"))
			k.box(Vector3(o[0], o[3], 0.0), Vector3(o[1] + 0.16, 0.08, 0.06), Color("f3efe6"))
			k.box(Vector3(o[0], o[2] - 0.02, 0.04), Vector3(o[1] + 0.24, 0.05, 0.14), Color("f3efe6"))   # sill
			k.box(Vector3(o[0], (o[2] + o[3]) * 0.5, -0.05), Vector3(0.04, o[3] - o[2], 0.03), Color("f3efe6"))  # muntins
			k.box(Vector3(o[0], (o[2] + o[3]) * 0.5, -0.05), Vector3(o[1], 0.04, 0.03), Color("f3efe6"))
			for side in [-1, 1]:  # tied-back curtains
				k.box(Vector3(o[0] + side * (o[1] * 0.5 + 0.12), (o[2] + o[3]) * 0.5 + 0.1, 0.08), Vector3(0.2, o[3] - o[2] + 0.4, 0.04), Color("e9d9b4"))
			k.box(Vector3(o[0], o[3] + 0.22, 0.08), Vector3(o[1] + 0.6, 0.025, 0.025), Color("8a6a4a"))
		k.box(Vector3(length * 0.5, 0.07, 0.012), Vector3(length, 0.14, 0.024), Color("f3efe6"))   # skirting
		k.box(Vector3(length * 0.5, RH - 0.05, 0.02), Vector3(length, 0.1, 0.04), Color("f3efe6"))  # crown
		k.box(Vector3(length * 0.5, 0.92, 0.008), Vector3(length, 0.04, 0.016), Color("f3efe6"))   # chair rail
		var n: Node3D = k.finish()
		n.transform = xf
		add_child(n)
		if w == 3: front_dressing.append(n)
		# the cutaway cap along the top of the wall
		trim.box(xf * Vector3(length * 0.5, RH + 0.01, -0.08), (xf.basis * Vector3(length + 0.3, 0.02, 0.18)).abs(), Color("4a3426"))
	var cap: Node3D = trim.finish()
	add_child(cap)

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

func _fixtures():
	# the fireplace: brick chest, firebox, hearth, a pine mantel (trophies land here first)
	var k := KIT.new()
	var brick := Color("9c4e36")
	k.box(FIRE + Vector3(0.22, 0.62, 0), Vector3(0.44, 1.24, 1.6), brick)
	for r in 12:
		k.box(FIRE + Vector3(0.445, 0.06 + r * 0.1, 0), Vector3(0.01, 0.012, 1.6), Color("c9b9a6"))
	k.box(FIRE + Vector3(0.43, 0.42, 0), Vector3(0.04, 0.62, 0.8), Color("1c1612"))
	k.box(FIRE + Vector3(0.7, 0.03, 0), Vector3(0.6, 0.06, 1.9), Color("8a8178"))
	k.box(FIRE + Vector3(0.28, MANTEL_TOP - 0.04, 0), Vector3(0.56, 0.08, 1.9), Color("b98c58"))
	k.box(FIRE + Vector3(0.3, MANTEL_TOP - 0.13, 0), Vector3(0.5, 0.1, 1.75), Color("a87a4b"))
	for z in [-0.18, 0.0, 0.18]: k.cyl(FIRE + Vector3(0.3, 0.16, z), 0.05, 0.5, Color("6a4530"), 6, 0, Basis(Vector3.RIGHT, PI * 0.5))
	k.box(FIRE + Vector3(0.48, 0.38, 0), Vector3(0.02, 0.5, 0.74), Color("2a2a2a"), 3)   # a little screen
	var fp: Node3D = k.finish()
	add_child(fp)
	var g := KIT.new()
	g.cone(FIRE + Vector3(0.3, 0.2, 0), 0.2, 0.32, Color(1.0, 0.6, 0.25), 6, 1)
	g.cone(FIRE + Vector3(0.3, 0.2, 0.12), 0.1, 0.22, Color(1.0, 0.8, 0.4), 5, 1)
	fire_glow = g.finish().get_child(0)
	var fg: Node3D = fire_glow.get_parent()
	add_child(fg)
	_collider(FIRE + Vector3(0.3, 0.65, 0), Vector3(0.6, 1.3, 1.9))
	# the Village Catalog stand by the door: a slim table, an open catalog, a mail tray and a little sign
	var c := KIT.new()
	c.box(CATALOG + Vector3(0, 0.8, 0), Vector3(0.8, 0.04, 0.42), Color("a77a4b"))
	for sx in [-1, 1]:
		for sz in [-1, 1]: c.box(CATALOG + Vector3(sx * 0.36, 0.4, sz * 0.17), Vector3(0.04, 0.8, 0.04), Color("8a603a"))
	c.box(CATALOG + Vector3(-0.08, 0.84, 0.02), Vector3(0.42, 0.03, 0.3), Color("f2ead6"), 0, Basis(Vector3.UP, 0.12))
	c.box(CATALOG + Vector3(-0.08, 0.856, 0.02), Vector3(0.01, 0.005, 0.3), Color("b8443a"), 0, Basis(Vector3.UP, 0.12))
	c.box(CATALOG + Vector3(0.26, 0.86, -0.05), Vector3(0.2, 0.08, 0.25), Color("6a4530"))
	c.label("VILLAGE CATALOG", CATALOG + Vector3(0, 1.32, 0.33), 34, Color("3a2c22"), true, PI)
	c.box(CATALOG + Vector3(0, 1.32, 0.345), Vector3(0.62, 0.16, 0.02), Color("f2e2b8"))
	var cs: Node3D = c.finish()
	add_child(cs)
	front_dressing.append(cs)
	_collider(CATALOG + Vector3(0, 0.42, 0), Vector3(0.8, 0.84, 0.42))

func show_front(on: bool):
	for n in front_dressing:
		if is_instance_valid(n): n.visible = on

# --- grid helpers -----------------------------------------------------------------------------------------------------
static func cell_center(c: Vector2i) -> Vector3:
	return Vector3(-RW * 0.5 + (c.x + 0.5) * CELL, 0, -RD * 0.5 + (c.y + 0.5) * CELL)

static func cell_of(local: Vector3) -> Vector2i:
	return Vector2i(clampi(floori((local.x + RW * 0.5) / CELL), 0, GX - 1), clampi(floori((local.z + RD * 0.5) / CELL), 0, GZ - 1))
