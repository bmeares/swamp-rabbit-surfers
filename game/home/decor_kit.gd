extends RefCounted
# The cottage and both catalog previews use the same meshes. Upholstered
# pieces, cabinetry, woven rugs and potted plants are authored in
# tools/bake_cottage_decor.gd. Small ornaments and glowing lamps are built
# here as a single vertex-colored mesh with separate surfaces where needed.
# Origin is the floor at the center of the footprint, +Z toward the room.
const CELL := 0.5
const FONT := "res://ui/fonts/fraunces/Fraunces.ttf"
const SANS := "res://ui/fonts/sourcesans3/SourceSans3.ttf"
const WOOD := Color("b98c58")
const PINE := Color("caa06a")
const WALNUT := Color("6a4530")
const OAK := Color("a77a4b")
const IRON := Color("2f3033")
const BRASS := Color("c9a14a")
const CREAM := Color("efe6d2")
const LEAF := Color("4f7d3c")
const LEAF2 := Color("6b9a49")
const POT := Color("b4643f")

static var _mats: Array = []
static var _tex := {}

var sts: Array = []          # SurfaceTool per surface (0 matte, 1 glow, 2 glass, 3 metal)
var used: Array = [false, false, false, false]
var root: Node3D
var tint := Color("c8a060")   # keepsakes: SOCIAL's gift colour
var title := ""
var lights: Array = []       # local positions of light sources (home.gd adds a few OmniLights)

static func materials() -> Array:
	if _mats.is_empty():
		var matte := StandardMaterial3D.new()
		matte.vertex_color_use_as_albedo = true
		matte.roughness = 0.86
		var glow := StandardMaterial3D.new()
		glow.vertex_color_use_as_albedo = true
		glow.emission_enabled = true
		glow.emission = Color("ffd08a")
		glow.emission_energy_multiplier = 1.6
		glow.roughness = 0.6
		var glass := StandardMaterial3D.new()
		glass.vertex_color_use_as_albedo = true
		glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glass.roughness = 0.08
		glass.metallic_specular = 0.9
		var metal := StandardMaterial3D.new()
		metal.vertex_color_use_as_albedo = true
		metal.metallic = 0.55
		metal.roughness = 0.38
		_mats = [matte, glow, glass, metal]
		# The palette here is in the same sRGB space as the rider and town.
		for m in _mats: m.vertex_color_is_srgb = true
	return _mats

func _init():
	root = Node3D.new()
	for i in 4:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		sts.append(st)

# --- primitives ---------------------------------------------------------------------------------------------------
func _quad(s: int, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color):
	var n := (b - a).cross(c - a).normalized()
	var st: SurfaceTool = sts[s]
	used[s] = true
	for v in [a, c, b, a, d, c]:  # Godot's front faces wind clockwise; n is the outward normal
		st.set_color(col)
		st.set_normal(n)
		st.add_vertex(v)

func _tri(s: int, a: Vector3, b: Vector3, c: Vector3, col: Color):
	var n := (b - a).cross(c - a).normalized()
	var st: SurfaceTool = sts[s]
	used[s] = true
	for v in [a, c, b]:
		st.set_color(col)
		st.set_normal(n)
		st.add_vertex(v)

func box(c: Vector3, size: Vector3, col: Color, s := 0, basis := Basis()):
	var h := size * 0.5
	var p := func(x: float, y: float, z: float) -> Vector3: return c + basis * Vector3(x * h.x, y * h.y, z * h.z)
	var shade := func(k: float) -> Color: return Color(col.r * k, col.g * k, col.b * k, col.a)
	_quad(s, p.call(-1, 1, 1), p.call(1, 1, 1), p.call(1, 1, -1), p.call(-1, 1, -1), col)               # top
	_quad(s, p.call(-1, -1, -1), p.call(1, -1, -1), p.call(1, -1, 1), p.call(-1, -1, 1), shade.call(0.7))  # bottom
	_quad(s, p.call(-1, -1, 1), p.call(1, -1, 1), p.call(1, 1, 1), p.call(-1, 1, 1), shade.call(0.96))    # +z
	_quad(s, p.call(1, -1, -1), p.call(-1, -1, -1), p.call(-1, 1, -1), p.call(1, 1, -1), shade.call(0.9)) # -z
	_quad(s, p.call(1, -1, 1), p.call(1, -1, -1), p.call(1, 1, -1), p.call(1, 1, 1), shade.call(0.92))    # +x
	_quad(s, p.call(-1, -1, -1), p.call(-1, -1, 1), p.call(-1, 1, 1), p.call(-1, 1, -1), shade.call(0.88)) # -x

# Vertical cylinder (axis Y) centred at c; basis turns it (e.g. Basis(Vector3.RIGHT, PI/2) lies it along Z).
func cyl(c: Vector3, r: float, height: float, col: Color, sides := 8, s := 0, basis := Basis(), r_top := -1.0):
	var rt := r if r_top < 0.0 else r_top
	var hh := height * 0.5
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var b0 := c + basis * Vector3(cos(a0) * r, -hh, sin(a0) * r)
		var b1 := c + basis * Vector3(cos(a1) * r, -hh, sin(a1) * r)
		var t0 := c + basis * Vector3(cos(a0) * rt, hh, sin(a0) * rt)
		var t1 := c + basis * Vector3(cos(a1) * rt, hh, sin(a1) * rt)
		var k := 0.86 + 0.12 * cos(a0 - 0.8)
		_quad(s, b1, b0, t0, t1, Color(col.r * k, col.g * k, col.b * k, col.a))
		if rt > 0.0: _tri(s, c + basis * Vector3(0, hh, 0), t1, t0, col)
		_tri(s, c + basis * Vector3(0, -hh, 0), b0, b1, Color(col.r * 0.7, col.g * 0.7, col.b * 0.7, col.a))

func cone(c: Vector3, r: float, height: float, col: Color, sides := 8, s := 0):
	cyl(c + Vector3.UP * height * 0.5, r, height, col, sides, s, Basis(), 0.0)

# A low-poly ball (foliage, knobs): 6 segments x 4 rings, flat shaded; squash with scale.
func ball(c: Vector3, r: float, col: Color, s := 0, scale := Vector3.ONE, segs := 6, rings := 4):
	for j in rings:
		var v0 := PI * j / rings - PI * 0.5
		var v1 := PI * (j + 1) / rings - PI * 0.5
		for i in segs:
			var u0 := TAU * i / segs
			var u1 := TAU * (i + 1) / segs
			var q := func(u: float, v: float) -> Vector3: return c + Vector3(cos(v) * cos(u) * r * scale.x, sin(v) * r * scale.y, cos(v) * sin(u) * r * scale.z)
			var k := 0.8 + 0.2 * (float(j) / rings)
			var cc := Color(col.r * k, col.g * k, col.b * k, col.a)
			if j == 0: _tri(s, q.call(u0, v0), q.call(u0, v1), q.call(u1, v1), cc)
			elif j == rings - 1: _tri(s, q.call(u0, v0), q.call(u0, v1), q.call(u1, v0), cc)
			else: _quad(s, q.call(u0, v0), q.call(u0, v1), q.call(u1, v1), q.call(u1, v0), cc)

# A round, softly shaded ball: cats, cushions, petals. `open` cuts a mouth of that angle around +Z (the egg chair).
func orb(c: Vector3, r: float, col: Color, scale := Vector3.ONE, s := 0, basis := Basis(), segs := 14, rings := 8, open := 0.0, inside := false):
	var st: SurfaceTool = sts[s]
	used[s] = true
	var at := func(i: int, j: int) -> Array:
		var a := open + (PI - open) * j / rings          # from +Z backwards
		var u := TAU * i / segs
		var n := Vector3(sin(a) * cos(u), sin(a) * sin(u), cos(a))
		var out := (basis * (n / scale)).normalized()
		return [c + basis * (n * r * scale), -out if inside else out, .88 + .12 * n.y]
	for j in rings:
		for i in segs:
			var q := [at.call(i, j), at.call(i + 1, j), at.call(i + 1, j + 1), at.call(i, j + 1)]
			for k: int in ([0, 2, 1, 0, 3, 2] if inside else [0, 1, 2, 0, 2, 3]):
				st.set_color(Color(col.r * q[k][2], col.g * q[k][2], col.b * q[k][2], col.a))
				st.set_normal(q[k][1])
				st.add_vertex(q[k][0])

func label(text: String, pos: Vector3, px: int, col: Color, sans := false, rot_y := 0.0):
	var l := Label3D.new()
	l.text = text
	l.font = load(SANS if sans else FONT)
	l.font_size = px
	l.pixel_size = 0.0028
	l.modulate = col
	l.outline_size = 0
	l.position = pos
	l.rotation.y = rot_y
	l.shaded = true
	l.double_sided = false
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	root.add_child(l)

func picture(kind: String, center: Vector3, size: Vector2):
	var m := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	m.mesh = q
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = painted(kind)
	mat.roughness = 0.9
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	m.material_override = mat
	m.position = center
	m.name = "Picture"
	root.add_child(m)

func light_at(p: Vector3):
	lights.append(p)

func finish() -> Node3D:
	var mesh := ArrayMesh.new()
	var mats := materials()
	for s in 4:
		if not used[s]: continue
		sts[s].commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, mats[s])
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	mi.mesh = mesh
	root.add_child(mi)
	root.move_child(mi, 0)
	root.set_meta("lights", lights)
	return root

# --- painted textures (cached) ----------------------------------------------------------------------------------------
static func painted(kind: String) -> Texture2D:
	if _tex.has(kind): return _tex[kind]
	var w := 96
	var h := 64
	if kind in ["unity", "quilt"]: h = 96
	if kind == "quilt": w = 96
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kind)
	match kind:
		"falls":
			for y in h:
				for x in w:
					var c := Color("a9cde0").lerp(Color("f1e3c4"), float(y) / 26.0) if y < 26 else Color("4f7a43")
					if y >= 22 and y < 34: c = Color("3f6c3b").lerp(Color("5e8a4a"), rng.randf() * 0.5)
					if y >= 34: c = Color("7e7a72").lerp(Color("9a958b"), rng.randf())  # granite
					var fx: float = 40.0 + sin(y * 0.25) * 3.0
					if y >= 30 and absf(x - fx) < 8.0 + (y - 30) * 0.5: c = Color("f4f7f8").lerp(Color("cfe3ea"), rng.randf() * 0.6)  # the falls
					if y >= 54: c = Color("5f8fa3").lerp(Color("7fa9b8"), rng.randf() * 0.5)  # the Reedy
					# the Liberty Bridge: a shallow arc deck with one-side cables
					var arc: float = 27.0 - 7.0 * sin(PI * float(x) / w)
					if absf(y - arc) < 1.2: c = Color("e9e6df")
					if x % 9 == 0 and y < arc and y > arc - 9.0 + absf(x - 48) * 0.05: c = Color("d8d4cc")
					img.set_pixel(x, y, c)
		"unity":
			for y in h:
				for x in w:
					var c := Color("f2e8d0")
					if y > 52: c = Color("6f9c4f")
					var riv: float = 70.0 + sin(x * 0.09) * 6.0
					if absf(y - riv) < 4.0: c = Color("6a9ab2")
					if y > 82: c = Color("e47c4a")
					if absf(x - 66) < 2 and y > 20 and y < 56: c = Color("8a8f93")  # the Honor Tower
					if absf(x - 66) < 5 and y > 18 and y < 23: c = Color("8a8f93")
					var sun_d := Vector2(x - 28, y - 32).length()
					if sun_d < 11.0: c = Color("f2b84b")
					img.set_pixel(x, y, c)
		"landscape":
			var ridges := [Color("dfe6ea"), Color("b6c6d6"), Color("8fa5c0"), Color("6d84a6"), Color("4d6386"), Color("33476a")]
			for y in h:
				for x in w:
					var c: Color = Color("f3d3a6").lerp(Color("dfe6ea"), float(y) / 30.0)
					for i in ridges.size():
						var top: float = 18.0 + i * 8.0 + sin(x * (0.05 + i * 0.013) + i) * 5.0
						if y > top: c = ridges[i]
					img.set_pixel(x, y, c)
		"map":
			for y in h:
				for x in w:
					var c := Color("efe2c2")
					if x % 12 == 0 or y % 12 == 0: c = Color("dcc9a2")
					var riv: float = 32.0 + sin(x * 0.11) * 9.0 + cos(x * 0.05) * 4.0
					if absf(y - riv) < 1.6: c = Color("5f8fb0")
					var trail: float = 10.0 + x * 0.55
					if absf(y - trail) < 1.0 and x < 80: c = Color("3e8a4a")
					if Vector2(x - 52, y - 34).length() < 3.0: c = Color("c24a3a")
					img.set_pixel(x, y, c)
		"botanical":
			img.fill(Color("f1eadb"))
			for k in 3:
				var cx := 16 + k * 32
				for y in range(10, 56):
					var t := float(y - 10) / 46.0
					var half: float = sin(t * PI) * (7.0 + k * 2.0)
					for x in range(int(cx - half), int(cx + half) + 1):
						img.set_pixel(x, y, [Color("5b8a45"), Color("7a9a4a"), Color("3f6b3a")][k].lerp(Color("2f5530"), absf(x - cx) / 12.0))
					img.set_pixel(cx, y, Color("2c4a2a"))
		"quilt":
			var pal := [Color("c75b4a"), Color("e8c766"), Color("6f9fb8"), Color("f1e7d2"), Color("7aa36a"), Color("d48f6a"), Color("9a6aa0")]
			for by in 6:
				for bx in 6:
					var a: Color = pal[rng.randi() % pal.size()]
					var b: Color = pal[rng.randi() % pal.size()]
					for y in 16:
						for x in 16:
							var c: Color = a if (x < 8) == (y < 8) else b
							if x == y or x == 15 - y: c = Color("f6efe0")  # the pinwheel seams
							img.set_pixel(bx * 16 + x, by * 16 + y, c.lerp(Color(1, 1, 1), rng.randf() * 0.06))
		"kids":  # b40 HOME: a crayon drawing from Tina's play yard (the memory board)
			img.fill(Color("f8f4ea"))
			for y in h:
				for x in w:
					var c := img.get_pixel(x, y)
					if y > 50 and (x + y * 3) % 5 != 0: c = Color("5aa34a")
					if Vector2(x - 78, y - 13).length() < 7.0 and (x + y) % 2 == 0: c = Color("f2b830")
					if x >= 22 and x < 46 and y >= 30 and y <= 50 and (x == 22 or x == 45 or y == 50 or y == 30 or (x + y) % 4 == 0): c = Color("d0453a")
					if y >= 18 and y < 30 and absf(x - 34) <= (y - 18) * 1.1 and absf(x - 34) > (y - 18) * 1.1 - 1.6: c = Color("3a5aa8")
					for fx in [60, 70]:
						if absf(x - fx) < 1 and y > 34 and y < 46: c = Color("2a2a2a")
						if Vector2(x - fx, y - 31).length() < 3.2 and Vector2(x - fx, y - 31).length() > 2.0: c = Color("2a2a2a")
						if absf(y - 39) < 1 and absf(x - fx) < 5: c = Color("2a2a2a")
						if y > 45 and y < 51 and absf(absf(x - fx) - (y - 45) * 0.7) < 0.8: c = Color("2a2a2a")
					img.set_pixel(x, y, c)
		_:
			img.fill(Color("dddddd"))
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_tex[kind] = t
	return t

# --- the catalog --------------------------------------------------------------------------------------------------
const BUILT := {
	"armchair":preload("res://home/furniture/armchair.res"),
	"bed":preload("res://home/furniture/bed.res"),
	"bookshelf":preload("res://home/furniture/bookshelf.res"),
	"coffee_table":preload("res://home/furniture/coffee_table.res"),
	"desk":preload("res://home/furniture/desk.res"),
	"dining_chair":preload("res://home/furniture/dining_chair.res"),
	"dining_table":preload("res://home/furniture/dining_table.res"),
	"dresser":preload("res://home/furniture/dresser.res"),
	"fern":preload("res://home/furniture/fern.res"),
	"fiddle_fig":preload("res://home/furniture/fiddle_fig.res"),
	"hutch":preload("res://home/furniture/hutch.res"),
	"loveseat":preload("res://home/furniture/loveseat.res"),
	"monstera":preload("res://home/furniture/monstera.res"),
	"rag_rug":preload("res://home/furniture/rag_rug.res"),
	"record_console":preload("res://home/furniture/record_console.res"),
	"round_rug":preload("res://home/furniture/round_rug.res"),
	"runner":preload("res://home/furniture/runner.res"),
	"side_table":preload("res://home/furniture/side_table.res"),
	"snake_plant":preload("res://home/furniture/snake_plant.res"),
	"sofa":preload("res://home/furniture/sofa.res"),
	"wool_rug":preload("res://home/furniture/wool_rug.res"),
	"porch_rocker":preload("res://home/pinckney_rocker.res"),
}

static func build(it: Dictionary) -> Node3D:
	var id := str(it.get("kit",it.id))
	if BUILT.has(id):
		var ready := Node3D.new()
		ready.name = str(it.id)
		var art := MeshInstance3D.new()
		art.name = "Mesh"
		art.mesh = BUILT[id]
		ready.add_child(art)
		ready.set_meta("lights",[])
		return ready
	if id == "trail_vase":
		var vase: Node3D = load("res://home/flower_vase.gd").build()
		vase.name = str(it.id)
		return vase
	var k = load("res://home/decor_kit.gd").new()
	var W: float = float(it.get("w", 1)) * CELL
	var D: float = float(it.get("d", 1)) * CELL
	var H: float = float(it.get("h", 0.5))
	k.tint = Color(str(it.get("color", "c8a060")))
	k.title = str(it.get("name", ""))
	if id == "tomato_plant": load("res://home/tomato_plant.gd").draw(k)
	elif id == "souvenir": load("res://home/souvenirs.gd").draw(k, str(it.id))
	elif id == "fish": load("res://interact/fishing/wall_art.gd").draw(k, str(it.id), W, H)
	else: k._recipe(id, W, D, H)
	var n: Node3D = k.finish()
	n.name = str(it.id)
	if id == "cat_bed": n.add_child(load("res://home/cat.gd").new())
	if str(it.id) == "sunday_table": n.add_child(load("res://sunday/keepsake.gd").sheet())
	if str(it.id) == "souvenir_west_end_print":
		var hers: Dictionary = load("res://home/souvenirs.gd").hers()
		if not hers.is_empty():
			var sheet: Node3D = load("res://content/handwork/prints.gd").sheet("west_end", hers, .46)
			sheet.position.z = .020
			n.add_child(sheet)
	return n

func _legs(w: float, d: float, h: float, col: Color, t := 0.05, inset := 0.06):
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			box(Vector3(sx * (w * 0.5 - inset), h * 0.5, sz * (d * 0.5 - inset)), Vector3(t, h, t), col)

func _pot(c: Vector3, r: float, h: float, col := POT):
	cyl(c + Vector3.UP * h * 0.5, r * 0.8, h, col, 8, 0, Basis(), r)
	cyl(c + Vector3.UP * (h - 0.01), r * 0.92, 0.02, Color("4a3524"), 8)

func _frame(w: float, h: float, col: Color, depth := 0.03, border := 0.04):
	box(Vector3(0, h * 0.5 - border * 0.5, depth * 0.5), Vector3(w, border, depth), col)
	box(Vector3(0, -h * 0.5 + border * 0.5, depth * 0.5), Vector3(w, border, depth), col)
	box(Vector3(w * 0.5 - border * 0.5, 0, depth * 0.5), Vector3(border, h, depth), col)
	box(Vector3(-w * 0.5 + border * 0.5, 0, depth * 0.5), Vector3(border, h, depth), col)
	# Keep the backing behind the mat and print. The Falls print's cream
	# mat ends at Z=.008 and its image is at .012; an 8 mm backing shared
	# the mat's front plane and flickered brown through the paper.
	box(Vector3(0, 0, 0.002), Vector3(w - border, h - border, 0.004), Color("3a2c22"))

func _cup(c: Vector3, col: Color, s := 3, scale := 1.0):
	box(c + Vector3(0, 0.03, 0) * scale, Vector3(0.12, 0.06, 0.12) * scale, Color("3b2a20"))
	cyl(c + Vector3(0, 0.09, 0) * scale, 0.025 * scale, 0.06 * scale, col, 6, s)
	cyl(c + Vector3(0, 0.19, 0) * scale, 0.035 * scale, 0.14 * scale, col, 8, s, Basis(), 0.075 * scale)
	box(c + Vector3(0.085, 0.2, 0) * scale, Vector3(0.025, 0.07, 0.015) * scale, col, s)
	box(c + Vector3(-0.085, 0.2, 0) * scale, Vector3(0.025, 0.07, 0.015) * scale, col, s)

func _recipe(id: String, W: float, D: float, H: float):
	match id:
		"bean_bag":
			orb(Vector3(0, 0.23, 0.02), 0.46, Color("c3863e"), Vector3(1.0, 0.5, 1.0), 0, Basis(), 18, 10)
			orb(Vector3(0, 0.40, -0.24), 0.3, Color("c98e45"), Vector3(1.25, 0.85, 0.6), 0, Basis(Vector3.RIGHT, -0.3), 16, 9)
			cyl(Vector3(0, 0.66, -0.32), 0.035, 0.05, Color("a56c2c"), 8)   # the tied top
		"egg_chair":
			# A woven shell, open to the front, with a cushion to sink into. It hangs from the arm of a round foot.
			cyl(Vector3(0, 0.03, -0.06), 0.4, 0.05, IRON, 20, 3)
			cyl(Vector3(0, 0.96, -0.46), 0.028, 1.86, IRON, 8, 3)
			box(Vector3(0, 1.9, -0.22), Vector3(0.05, 0.045, 0.53), IRON, 3)
			cyl(Vector3(0, 1.83, 0.02), 0.012, 0.14, IRON, 6, 3)
			var hub := Vector3(0, 1.07, 0.0)
			var egg := Vector3(1.02, 1.44, 0.94)
			orb(hub, 0.515, Color("c9a26a"), egg, 0, Basis(), 22, 12, 0.98)
			orb(hub, 0.49, Color("a97f4c"), egg, 0, Basis(), 22, 12, 0.98, true)
			for i in 22:   # the rolled rim
				var a := TAU * i / 22.0
				var b := TAU * (i + 1) / 22.0
				var rim := func(t: float) -> Vector3: return hub + Vector3(sin(.98) * cos(t) * .503, sin(.98) * sin(t) * .503 * 1.44, cos(.98) * .503 * .94)
				var way: Vector3 = rim.call(b) - rim.call(a)
				cyl((rim.call(a) + rim.call(b)) * .5, .026, way.length() + .012, Color("b98d55"), 6, 0, Basis(Quaternion(Vector3.UP, way.normalized())))
			orb(Vector3(0, 0.52, 0.06), 0.36, Color("efe6d2"), Vector3(1.0, 0.3, 0.86), 0, Basis(), 16, 8)
			orb(Vector3(0, 0.98, -0.25), 0.33, Color("e4d8bf"), Vector3(0.95, 1.1, 0.36), 0, Basis(Vector3.RIGHT, 0.12), 16, 8)
		"piano":
			var col := Color("3a2418")
			box(Vector3(0, 0.66, -0.2), Vector3(W - 0.04, 1.28, 0.42), col)
			box(Vector3(0, 0.72, 0.1), Vector3(W - 0.04, 0.06, 0.32), col)
			box(Vector3(0, 0.78, 0.14), Vector3(W - 0.2, 0.025, 0.2), Color("f6f2e6"))
			for i in 20: box(Vector3(-W * 0.5 + 0.18 + i * (W - 0.36) / 20.0, 0.8, 0.09), Vector3(0.025, 0.03, 0.1), Color("141414"))
			for sx in [-1, 1]: box(Vector3(sx * (W * 0.5 - 0.06), 0.36, 0.12), Vector3(0.08, 0.72, 0.08), col)
			box(Vector3(0, 0.425, 0.6), Vector3(0.74, 0.05, 0.3), col.lightened(.06))   # the bench, at sitting height, with a cushion
			box(Vector3(0, 0.462, 0.6), Vector3(0.68, 0.035, 0.26), Color("8f3f36"))
			for sx in [-1, 1]:
				for sz in [-1, 1]: box(Vector3(sx * 0.32, 0.2, 0.6 + sz * 0.11), Vector3(0.05, 0.4, 0.05), col)
			box(Vector3(0, 1.02, 0.03), Vector3(0.62, 0.02, 0.07), col.lightened(.1))   # the music stands on its shelf
			for page: float in [-.105, .105]:
				box(Vector3(page, 1.155, 0.035), Vector3(0.2, 0.26, 0.006), Color("f4ecd8"), 0, Basis(Vector3.RIGHT, -0.14))
				for line in 4: box(Vector3(page, 1.07 + line * .052, 0.048 - line * .0075), Vector3(0.15, 0.008, 0.003), Color("6b6257"), 0, Basis(Vector3.RIGHT, -0.14))
			for i in 2: box(Vector3(-0.3 + i * 0.6, 1.36, -0.2), Vector3(0.08, 0.14, 0.08), BRASS, 3)
		"grandfather_clock":
			var col := WALNUT
			box(Vector3(0, 0.08, 0), Vector3(0.48, 0.16, 0.38), col)
			box(Vector3(0, 0.95, 0), Vector3(0.38, 1.6, 0.3), col)
			box(Vector3(0, 1.85, 0), Vector3(0.46, 0.5, 0.36), col)
			box(Vector3(0, 2.08, 0), Vector3(0.5, 0.06, 0.4), col.lightened(0.1))
			cyl(Vector3(0, 1.85, 0.18), 0.16, 0.02, Color("f2ead2"), 12, 0, Basis(Vector3.RIGHT, PI * 0.5))
			box(Vector3(0, 1.9, 0.195), Vector3(0.012, 0.12, 0.006), Color("1d1d1d"))
			box(Vector3(0.04, 1.85, 0.195), Vector3(0.09, 0.012, 0.006), Color("1d1d1d"))
			box(Vector3(0, 0.95, 0.152), Vector3(0.24, 1.0, 0.01), Color(0.85, 0.9, 0.95, 0.3), 2)
			cyl(Vector3(0, 1.0, 0.1), 0.006, 0.8, BRASS, 4, 3)
			cyl(Vector3(0, 0.58, 0.1), 0.07, 0.015, BRASS, 10, 3, Basis(Vector3.RIGHT, PI * 0.5))
		"cat_bed":
			for i in 12:   # a soft rim, lower at the front; the cat itself is alive (home/cat.gd)
				var a := TAU * i / 12.0
				orb(Vector3(cos(a) * .215, .075 - .018 * sin(a), sin(a) * .2), .085, Color("9b6b8f").lightened(.05 * (i % 2)), Vector3(1, .8, 1), 0, Basis(), 10, 6)
			orb(Vector3(0, .05, 0), .2, Color("e8dccd"), Vector3(1.05, .38, 1), 0, Basis(), 16, 6)
		"floor_lamp":
			cyl(Vector3(0, 0.02, 0), 0.16, 0.04, BRASS, 10, 3)
			cyl(Vector3(0, 0.76, 0), 0.015, 1.5, BRASS, 6, 3)
			cyl(Vector3(0, 1.45, 0), 0.22, 0.28, Color("f4e3bf"), 10, 1, Basis(), 0.13)
			light_at(Vector3(0, 1.35, 0))
		"table_lamp":
			ball(Vector3(0, 0.12, 0), 0.1, Color("4f7f8f"), 0, Vector3(1, 1.2, 1))
			cyl(Vector3(0, 0.26, 0), 0.012, 0.1, BRASS, 6, 3)
			cyl(Vector3(0, 0.38, 0), 0.16, 0.18, Color("f3e1bb"), 10, 1, Basis(), 0.09)
			light_at(Vector3(0, 0.36, 0))
		"lantern":
			cyl(Vector3(0, 0.02, 0), 0.08, 0.04, Color("2f5d3a"), 8, 3)
			cyl(Vector3(0, 0.13, 0), 0.06, 0.16, Color(1.0, 0.85, 0.55), 8, 1)
			cyl(Vector3(0, 0.23, 0), 0.08, 0.04, Color("2f5d3a"), 8, 3, Basis(), 0.04)
			box(Vector3(0, 0.29, 0), Vector3(0.1, 0.012, 0.012), IRON, 3)
			light_at(Vector3(0, 0.14, 0))
		"candles":
			for c in [[Vector3(-0.08, 0, 0.03), 0.16], [Vector3(0.06, 0, -0.04), 0.12], [Vector3(0.05, 0, 0.08), 0.08]]:
				cyl(c[0] + Vector3.UP * c[1] * 0.5, 0.035, c[1], Color("f2e6c8"), 8)
				cone(c[0] + Vector3.UP * c[1], 0.012, 0.035, Color(1.0, 0.8, 0.4), 4, 1)
			box(Vector3(0, 0.005, 0.02), Vector3(0.3, 0.01, 0.24), BRASS, 3)
			light_at(Vector3(0, 0.2, 0))
		"string_lights":
			var n := int(W / 0.2)
			for i in n + 1:
				var x := -W * 0.5 + i * W / n
				var sag := -0.12 * sin(PI * float(i % 5) / 4.0)
				ball(Vector3(x, sag, 0.04), 0.03, [Color(1.0, 0.85, 0.5), Color(1.0, 0.7, 0.45), Color(1.0, 0.92, 0.7)][i % 3], 1, Vector3(1, 1.3, 1), 5, 3)
				if i < n: box(Vector3(x + W / n * 0.5, sag * 0.5 - 0.02, 0.04), Vector3(W / n, 0.006, 0.006), Color("2a2a2a"))
			light_at(Vector3(-W * 0.25, -0.05, 0.15))
			light_at(Vector3(W * 0.25, -0.05, 0.15))
		"mushroom_garden":
			_pot(Vector3.ZERO, 0.22, 0.12)
			ball(Vector3(0, 0.13, 0), 0.2, LEAF, 0, Vector3(1, 0.2, 1))
			for i in 5:
				var a := i * 2.4
				var at := Vector3(cos(a) * 0.11, 0.15, sin(a) * 0.11)
				var h := 0.1 + 0.035 * (i % 3)
				box(at + Vector3.UP * h * 0.5, Vector3(0.025, h, 0.025), CREAM)
				ball(at + Vector3.UP * h, 0.075, Color("b85b3f"), 0, Vector3(1, 0.5, 1))
		"succulents":
			box(Vector3(0, 0.03, 0), Vector3(0.36, 0.06, 0.2), Color("9aa3a8"), 3)
			for i in 5: ball(Vector3(-0.14 + i * 0.07, 0.08, 0.02 * (i % 2)), 0.035, [Color("8bb08a"), Color("a6b977"), Color("7d9f9a")][i % 3], 0, Vector3(1, 0.7, 1))
		"magnolia_vase":
			cyl(Vector3(0, 0.1, 0), 0.06, 0.2, Color("dfe8ee"), 8, 2, Basis(), 0.04)
			cyl(Vector3(0, 0.3, 0), 0.008, 0.25, Color("5a4330"), 4)
			for i in 6: box(Vector3(cos(i * 1.1) * 0.06, 0.32 + i * 0.03, sin(i * 1.1) * 0.06), Vector3(0.06, 0.012, 0.13), Color("2f5a31"), 0, Basis(Vector3.UP, -i * 1.1) * Basis(Vector3.RIGHT, 0.6))
			ball(Vector3(0, 0.48, 0), 0.06, Color("f7f2e4"), 0, Vector3(1, 0.7, 1))
		"herb_shelf":
			box(Vector3(0, -0.12, 0.09), Vector3(W - 0.04, 0.03, 0.18), PINE)
			for sx in [-1, 1]: box(Vector3(sx * (W * 0.5 - 0.08), -0.18, 0.04), Vector3(0.03, 0.12, 0.08), IRON, 3)
			for i in 3:
				var x := -W * 0.3 + i * W * 0.3
				_pot(Vector3(x, -0.105, 0.09), 0.06, 0.1)
				ball(Vector3(x, 0.04, 0.09), 0.07, [LEAF2, Color("7fa86a"), Color("5b7f62")][i], 0, Vector3(1, 0.9, 1))
		"mirror":
			cyl(Vector3(0, 0, 0.015), 0.38, 0.03, BRASS, 16, 3, Basis(Vector3.RIGHT, PI * 0.5))
			cyl(Vector3(0, 0, 0.032), 0.33, 0.006, Color(0.82, 0.88, 0.92, 0.85), 16, 2, Basis(Vector3.RIGHT, PI * 0.5))
		"wall_clock":
			cyl(Vector3(0, 0, 0.025), 0.17, 0.05, Color("c64d3d"), 12, 0, Basis(Vector3.RIGHT, PI * 0.5))
			cyl(Vector3(0, 0, 0.051), 0.14, 0.004, Color("f6efdc"), 12, 0, Basis(Vector3.RIGHT, PI * 0.5))
			box(Vector3(0, 0.04, 0.055), Vector3(0.012, 0.09, 0.004), Color("1d1d1d"))
			box(Vector3(0.05, 0, 0.055), Vector3(0.1, 0.01, 0.004), Color("1d1d1d"))
		"botanical":
			for i in 3:  # three frames side by side over one painted strip
				var x := -W * 0.33 + i * W * 0.33
				box(Vector3(x, 0.24 - 0.02, 0.015), Vector3(0.38, 0.04, 0.03), OAK)
				box(Vector3(x, -0.24 + 0.02, 0.015), Vector3(0.38, 0.04, 0.03), OAK)
				box(Vector3(x - 0.17, 0, 0.015), Vector3(0.04, 0.48, 0.03), OAK)
				box(Vector3(x + 0.17, 0, 0.015), Vector3(0.04, 0.48, 0.03), OAK)
			picture("botanical", Vector3(0, 0, 0.012), Vector2(W - 0.08, 0.42))
		"landscape":
			_frame(W - 0.06, H, Color("c9a24a"), 0.05, 0.07)
			picture("landscape", Vector3(0, 0, 0.012), Vector2(W - 0.2, H - 0.14))
		"falls_print":
			_frame(W - 0.06, H, Color("2c2c2c"), 0.03, 0.04)
			box(Vector3(0, 0, 0.006), Vector3(W - 0.14, H - 0.08, 0.004), Color("f4efe3"))
			picture("falls", Vector3(0, 0.03, 0.012), Vector2(W - 0.3, H - 0.24))
			label("FALLS PARK ON THE REEDY", Vector3(0, -H * 0.5 + 0.075, 0.013), 30, Color("3b3b3b"), true)
		"unity_poster":
			box(Vector3(0, 0, 0.006), Vector3(W - 0.08, H, 0.008), Color("f2e8d0"))
			picture("unity", Vector3(0, 0.05, 0.012), Vector2(W - 0.16, H - 0.28))
			label("UNITY PARK", Vector3(0, -H * 0.5 + 0.12, 0.013), 52, Color("2f5b3a"), true)
			label("GREENVILLE · SC", Vector3(0, -H * 0.5 + 0.06, 0.013), 26, Color("b85a3a"), true)
		"srt_sign":
			box(Vector3(0, 0, 0.012), Vector3(W - 0.06, H, 0.024), Color("2f6b45"))
			box(Vector3(0, 0, 0.025), Vector3(W - 0.12, H - 0.06, 0.003), Color("2f6b45").lightened(0.06))
			label("SWAMP RABBIT", Vector3(0, 0.1, 0.028), 70, Color("f3f1e8"), true)
			label("TRAIL", Vector3(-0.2, -0.1, 0.028), 54, Color("f3f1e8"), true)
			label("→ Travelers Rest", Vector3(0.28, -0.12, 0.028), 30, Color("e8e2c8"), true)
			for sx in [-1, 1]: ball(Vector3(sx * (W * 0.5 - 0.08), H * 0.5 - 0.06, 0.03), 0.012, Color("d0d0d0"), 3)
		"fluor_pennant":
			var col := Color("1f4d3a")
			_tri(0, Vector3(-W * 0.5 + 0.05, 0.16, 0.01), Vector3(-W * 0.5 + 0.05, -0.16, 0.01), Vector3(W * 0.5 - 0.05, 0.0, 0.01), col)
			_tri(0, Vector3(-W * 0.5 + 0.05, -0.16, 0.009), Vector3(-W * 0.5 + 0.05, 0.16, 0.009), Vector3(W * 0.5 - 0.05, 0.0, 0.009), col)
			box(Vector3(-W * 0.5 + 0.06, 0, 0.012), Vector3(0.08, 0.34, 0.02), Color("efe6d2"))
			label("FLUOR FIELD", Vector3(-0.08, 0.0, 0.016), 40, Color("f2e7c9"), true)
		"mill_quilt":
			box(Vector3(0, H * 0.5 + 0.02, 0.03), Vector3(W, 0.04, 0.04), OAK)
			for sx in [-1, 1]: ball(Vector3(sx * (W * 0.5 + 0.01), H * 0.5 + 0.02, 0.03), 0.03, OAK)
			picture("quilt", Vector3(0, 0, 0.02), Vector2(W - 0.12, H - 0.04))
			box(Vector3(0, 0, 0.012), Vector3(W - 0.08, H, 0.01), Color("efe4cf"))
		"map_print":
			_frame(W - 0.06, H, WALNUT, 0.03, 0.04)
			picture("map", Vector3(0, 0, 0.012), Vector2(W - 0.16, H - 0.12))
			label("GREENVILLE", Vector3(0, H * 0.5 - 0.1, 0.014), 30, Color("4a3b2a"))
		"liberty_model":
			box(Vector3(0, 0.015, 0), Vector3(W - 0.1, 0.03, D - 0.14), WALNUT)
			# the curved deck on posts, with one-side cables to two masts
			var n := 10
			for i in n:
				var t0 := float(i) / n
				var t1 := float(i + 1) / n
				var a := Vector3(lerpf(-0.42, 0.42, t0), 0.12, 0.08 - 0.12 * sin(PI * t0))
				var b := Vector3(lerpf(-0.42, 0.42, t1), 0.12, 0.08 - 0.12 * sin(PI * t1))
				var m := (a + b) * 0.5
				box(m, Vector3(a.distance_to(b) + 0.005, 0.012, 0.035), Color("eeeae2"), 0, Basis(Vector3.UP, -atan2(b.z - a.z, b.x - a.x)))
				if i % 2 == 0: cyl(Vector3(m.x, m.y + 0.04, m.z - 0.02), 0.002, 0.08, Color("bdbdbd"), 4, 3, Basis(Vector3.FORWARD, (m.x) * 0.9))
			for sx in [-1, 1]:
				cyl(Vector3(sx * 0.12, 0.16, -0.1), 0.007, 0.26, Color("d9d6cf"), 5, 3, Basis(Vector3.FORWARD, sx * 0.25))
				box(Vector3(sx * 0.42, 0.075, 0.08), Vector3(0.05, 0.09, 0.05), Color("a7a39a"))
		"mice_figurine":
			box(Vector3(0, 0.01, 0), Vector3(0.16, 0.02, 0.12), WALNUT)
			var bronze := Color("8a6a3a")
			ball(Vector3(0, 0.05, 0), 0.04, bronze, 3, Vector3(1.5, 0.9, 1.0))
			ball(Vector3(0.06, 0.06, 0), 0.025, bronze, 3)
			ball(Vector3(0.065, 0.085, 0.018), 0.012, bronze, 3)
			ball(Vector3(0.065, 0.085, -0.018), 0.012, bronze, 3)
			cyl(Vector3(-0.08, 0.035, 0), 0.004, 0.08, bronze, 4, 3, Basis(Vector3.FORWARD, 1.2))
		"fishing_rod":
			for sx in [-1, 1]: box(Vector3(sx * W * 0.3, -0.04, 0.03), Vector3(0.04, 0.06, 0.06), WALNUT)
			cyl(Vector3(0, 0.0, 0.06), 0.008, W - 0.1, Color("6b4a2a"), 5, 0, Basis(Vector3.FORWARD, PI * 0.5), 0.003)
			cyl(Vector3(-W * 0.38, -0.0, 0.06), 0.016, 0.22, Color("9a6b3a"), 6, 0, Basis(Vector3.FORWARD, PI * 0.5))
			cyl(Vector3(-W * 0.3, -0.05, 0.06), 0.035, 0.03, Color("c9c9c9"), 10, 3, Basis(Vector3.RIGHT, PI * 0.5))
			ball(Vector3(W * 0.2, -0.12, 0.06), 0.02, Color("d84a3a"))
			box(Vector3(W * 0.2, -0.06, 0.06), Vector3(0.002, 0.12, 0.002), Color("e0e0e0"))
		"trolley_model":
			box(Vector3(0, 0.015, 0), Vector3(W - 0.1, 0.03, D - 0.18), WALNUT)
			box(Vector3(0, 0.1, 0), Vector3(0.7, 0.12, 0.2), Color("2f6e4f"))
			box(Vector3(0, 0.18, 0), Vector3(0.72, 0.04, 0.22), Color("8e2f2a"))
			box(Vector3(0, 0.205, 0), Vector3(0.62, 0.02, 0.18), Color("3a3a3a"))
			for i in 5: box(Vector3(-0.26 + i * 0.13, 0.13, 0.101), Vector3(0.09, 0.05, 0.004), Color(0.8, 0.9, 0.95, 0.6), 2)
			for sx in [-1, 1]:
				for sz in [-1, 1]: cyl(Vector3(sx * 0.24, 0.045, sz * 0.1), 0.025, 0.02, IRON, 8, 3, Basis(Vector3.RIGHT, PI * 0.5))
			box(Vector3(0, 0.08, 0.102), Vector3(0.2, 0.025, 0.002), Color("e7c769"))
		"rabbit_statue":
			var rust := Color("8a4a2a")
			box(Vector3(0, 0.03, 0), Vector3(0.36, 0.06, 0.36), Color("9a958b"))
			ball(Vector3(0, 0.24, 0), 0.16, rust, 3, Vector3(1.0, 1.2, 0.9))
			ball(Vector3(0, 0.44, 0.06), 0.1, rust, 3)
			for sx in [-1, 1]: box(Vector3(sx * 0.04, 0.6, 0.02), Vector3(0.04, 0.22, 0.02), rust, 3, Basis(Vector3.FORWARD, sx * 0.18))
			ball(Vector3(0, 0.12, -0.14), 0.05, Color("cfc8bc"))
		"aquarium":
			box(Vector3(0, 0.25, 0), Vector3(W - 0.04, 0.5, D - 0.04), WALNUT)
			box(Vector3(0, 0.84, 0), Vector3(W - 0.1, 0.62, D - 0.1), Color(0.55, 0.78, 0.82, 0.32), 2)
			box(Vector3(0, 0.58, 0), Vector3(W - 0.12, 0.1, D - 0.12), Color("8c8273"))
			for i in 6: ball(Vector3(-W * 0.38 + i * W * 0.15, 0.64, 0.04 * (i % 2)), 0.05, Color("6f6a62").lightened(0.1 * (i % 3)), 0, Vector3(1.2, 0.6, 1))
			for i in 3: box(Vector3(-W * 0.3 + i * W * 0.3, 0.8, 0.0), Vector3(0.03, 0.4, 0.01), Color("4f8a45"), 0, Basis(Vector3.FORWARD, 0.15 * (i - 1)))
			for f in [[Vector3(-0.3, 0.9, 0.03), Color("d9783a")], [Vector3(0.25, 1.0, -0.03), Color("c9a03a")], [Vector3(0.05, 0.78, 0.05), Color("d9783a")]]:
				ball(f[0], 0.04, f[1], 0, Vector3(1.4, 0.9, 0.5))
				_tri(0, f[0] + Vector3(-0.05, 0, 0), f[0] + Vector3(-0.09, 0.03, 0), f[0] + Vector3(-0.09, -0.03, 0), f[1])
			box(Vector3(0, 1.17, 0), Vector3(W - 0.06, 0.05, D - 0.06), WALNUT)
			box(Vector3(0, 1.14, 0), Vector3(W - 0.2, 0.01, D - 0.2), Color(0.8, 0.95, 1.0), 1)
			light_at(Vector3(0, 1.0, 0))
		"telescope":
			for i in 3:
				var a := TAU * i / 3.0
				box(Vector3(cos(a) * 0.22, 0.45, sin(a) * 0.22), Vector3(0.03, 0.95, 0.03), WALNUT, 0, Basis(Vector3(-sin(a), 0, cos(a)), -0.25))
			cyl(Vector3(0.0, 1.05, 0.05), 0.06, 0.9, BRASS, 10, 3, Basis(Vector3.RIGHT, PI * 0.5 - 0.5), 0.045)
			cyl(Vector3(0.0, 0.95, 0.0), 0.04, 0.08, IRON, 8, 3)
		"bike_mount":
			for sx in [-1, 1]: box(Vector3(sx * 0.3, 0.1, 0.06), Vector3(0.05, 0.05, 0.12), OAK)
			var frame := Color("2f7a8a")
			for sx in [-1, 1]:
				cyl(Vector3(sx * 0.55, -0.12, 0.12), 0.32, 0.03, Color("232323"), 14, 0, Basis(Vector3.RIGHT, PI * 0.5), 0.32)
				cyl(Vector3(sx * 0.55, -0.12, 0.12), 0.27, 0.035, Color("4a4a4a"), 14, 3, Basis(Vector3.RIGHT, PI * 0.5), 0.27)
			box(Vector3(0, 0.08, 0.12), Vector3(0.75, 0.035, 0.035), frame)
			box(Vector3(-0.22, -0.05, 0.12), Vector3(0.62, 0.035, 0.035), frame, 0, Basis(Vector3.FORWARD, 0.6))
			box(Vector3(0.25, -0.05, 0.12), Vector3(0.6, 0.035, 0.035), frame, 0, Basis(Vector3.FORWARD, -0.55))
			box(Vector3(-0.2, 0.17, 0.12), Vector3(0.2, 0.04, 0.08), Color("2a2a2a"))
			box(Vector3(0.36, 0.22, 0.12), Vector3(0.04, 0.04, 0.4), Color("2a2a2a"))
		"kayak":
			for sx in [-1, 1]: box(Vector3(sx * 1.0, -0.12, 0.06), Vector3(0.06, 0.05, 0.14), WALNUT)
			var cedar := Color("c98a4a")
			for i in 12:
				var t0 := -1.0 + 2.0 * float(i) / 12.0
				var t1 := -1.0 + 2.0 * float(i + 1) / 12.0
				var w0 := 0.17 * sqrt(maxf(0.0, 1.0 - t0 * t0)) + 0.01
				var w1 := 0.17 * sqrt(maxf(0.0, 1.0 - t1 * t1)) + 0.01
				var x0 := t0 * W * 0.48
				var x1 := t1 * W * 0.48
				var col := cedar.darkened(0.08 * (i % 2))
				_quad(0, Vector3(x0, -w0 * 0.5, 0.06 + w0), Vector3(x1, -w1 * 0.5, 0.06 + w1), Vector3(x1, w1 * 0.6, 0.06 + w1 * 0.6), Vector3(x0, w0 * 0.6, 0.06 + w0 * 0.6), col)
				_quad(0, Vector3(x0, w0 * 0.6, 0.06 + w0 * 0.6), Vector3(x1, w1 * 0.6, 0.06 + w1 * 0.6), Vector3(x1, w1 * 0.6, 0.04), Vector3(x0, w0 * 0.6, 0.04), col.lightened(0.08))
				_quad(0, Vector3(x0, -w0 * 0.5, 0.04), Vector3(x1, -w1 * 0.5, 0.04), Vector3(x1, -w1 * 0.5, 0.06 + w1), Vector3(x0, -w0 * 0.5, 0.06 + w0), col.darkened(0.12))
			box(Vector3(0.1, 0.1, 0.18), Vector3(0.5, 0.02, 0.12), Color("3a2a1f"))
			cyl(Vector3(0, 0.2, 0.08), 0.012, 1.6, Color("8a6a4a"), 5, 0, Basis(Vector3.FORWARD, PI * 0.5 - 0.15))
			for sx in [-1, 1]: box(Vector3(sx * 0.8, 0.2 + sx * 0.12, 0.08), Vector3(0.22, 0.09, 0.01), Color("d9b04a"), 0, Basis(Vector3.FORWARD, -0.15))
		"trophy_first_shift":
			box(Vector3(0, 0, 0.012), Vector3(0.75, 0.6, 0.024), WALNUT)
			cyl(Vector3(0, 0.07, 0.04), 0.2, 0.02, Color("d8b07a"), 12, 0, Basis(Vector3.RIGHT, PI * 0.5))
			box(Vector3(0, -0.2, 0.04), Vector3(0.06, 0.2, 0.02), Color("d8b07a"))
			cyl(Vector3(0, 0.07, 0.052), 0.15, 0.006, Color("e2a64a"), 10, 0, Basis(Vector3.RIGHT, PI * 0.5))
			for i in 5: cyl(Vector3(cos(i * 1.3) * 0.08, 0.07 + sin(i * 1.3) * 0.08, 0.057), 0.022, 0.006, Color("b8402f"), 8, 0, Basis(Vector3.RIGHT, PI * 0.5))
			label("FIRST SHIFT", Vector3(0, -0.24, 0.026), 28, Color("e7c769"), true)
		"trophy_story":
			box(Vector3(0, 0.04, 0), Vector3(0.18, 0.08, 0.18), WALNUT)
			_cup(Vector3(0, 0.08, 0), Color("e8c45a"), 3, 1.25)
		"trophy_ears_5", "trophy_ears_all":
			var col := Color("b07a44") if id == "trophy_ears_5" else Color("eac35a")
			box(Vector3(0, 0.03, 0), Vector3(0.16, 0.06, 0.12), WALNUT)
			for sx in [-1, 1]: box(Vector3(sx * 0.03, 0.06 + H * 0.4, 0), Vector3(0.035, H * 0.75, 0.015), col, 3, Basis(Vector3.FORWARD, sx * 0.16))
		"trophy_caches_5", "trophy_caches_all":
			var col := Color("8a6a3a") if id == "trophy_caches_5" else Color("e8c45a")
			box(Vector3(0, 0.08, 0), Vector3(W - 0.18, 0.16, 0.22), col, 3)
			cyl(Vector3(0, 0.16, 0), 0.11, W - 0.18, col.lightened(0.1), 8, 3, Basis(Vector3.FORWARD, PI * 0.5))
			box(Vector3(0, 0.13, 0.112), Vector3(0.05, 0.06, 0.01), Color("3a2a1a"))
		"trophy_race":
			box(Vector3(0, 0.04, 0), Vector3(0.18, 0.08, 0.18), Color("e9e4d8"))
			_cup(Vector3(0, 0.08, 0), Color("c9ccd2"), 3)
			box(Vector3(0, 0.36, 0), Vector3(0.02, 0.06, 0.012), Color("c9ccd2"), 3)
		"trophy_overlooks":
			cyl(Vector3(0, 0.03, 0), 0.12, 0.06, BRASS, 12, 3)
			cyl(Vector3(0, 0.061, 0), 0.1, 0.004, Color("f2ead2"), 12)
			box(Vector3(0, 0.066, 0), Vector3(0.015, 0.004, 0.16), Color("c24a3a"), 0, Basis(Vector3.UP, 0.5))
		"trophy_mice":
			box(Vector3(0, 0.08, 0.005), Vector3(0.04, 0.14, 0.004), Color("2f5d8a"))
			cyl(Vector3(0, -0.06, 0.02), 0.09, 0.02, Color("8a6a3a"), 12, 3, Basis(Vector3.RIGHT, PI * 0.5))
			ball(Vector3(0, -0.06, 0.035), 0.035, Color("6a4a2a"), 3, Vector3(1.4, 0.9, 0.5))
		"trophy_daily":
			box(Vector3(0, 0.025, 0), Vector3(0.14, 0.05, 0.14), WALNUT)
			ball(Vector3(0, 0.12, 0), 0.06, Color("eac35a"), 3, Vector3(1.0, 1.15, 0.9))
			ball(Vector3(0, 0.2, 0.025), 0.035, Color("eac35a"), 3)
			for sx in [-1, 1]: box(Vector3(sx * 0.015, 0.27, 0.01), Vector3(0.015, 0.08, 0.008), Color("eac35a"), 3)
		"trophy_home":
			for i in 8:
				var a := TAU * i / 8.0
				box(Vector3(cos(a) * 0.1, sin(a) * 0.1 + 0.05, 0.01), Vector3(0.09, 0.05, 0.01), Color("2f6b45"), 0, Basis(Vector3.BACK, a))
			cyl(Vector3(0, 0.05, 0.02), 0.08, 0.02, Color("e8c45a"), 12, 0, Basis(Vector3.RIGHT, PI * 0.5))
			for sx in [-1, 1]: box(Vector3(sx * 0.04, -0.12, 0.012), Vector3(0.05, 0.2, 0.006), Color("2f6b45"), 0, Basis(Vector3.BACK, sx * 0.2))
		"keepsake_wall":   # a friend's keepsake: a framed panel in their colour with a little brass name plate
			_frame(W - 0.06, H, WALNUT, 0.03, 0.05)
			box(Vector3(0, 0.03, 0.01), Vector3(W - 0.2, H - 0.22, 0.01), tint)
			ball(Vector3(0, 0.05, 0.03), minf(W, H) * 0.16, tint.lightened(0.35), 0, Vector3(1, 1, 0.4))
			box(Vector3(0, -H * 0.5 + 0.08, 0.02), Vector3(minf(W - 0.3, 0.5), 0.07, 0.01), BRASS, 3)
		"keepsake_shelf":  # a keepsake on a small walnut plinth
			box(Vector3(0, 0.03, 0), Vector3(0.24, 0.06, 0.2), WALNUT)
			cyl(Vector3(0, 0.14, 0), 0.06, 0.16, tint, 8, 0, Basis(), 0.045)
			ball(Vector3(0, 0.26, 0), 0.065, tint.lightened(0.25), 3)
			box(Vector3(0, 0.03, 0.101), Vector3(0.12, 0.03, 0.004), BRASS, 3)
		"keepsake_rug":
			box(Vector3(0, 0.006, 0), Vector3(W - 0.04, 0.012, D - 0.04), tint)
			box(Vector3(0, 0.009, 0), Vector3(W - 0.3, 0.012, D - 0.3), tint.lightened(0.3))
			box(Vector3(0, 0.012, 0), Vector3(W - 0.6, 0.012, D - 0.6), tint.darkened(0.15))
		_:
			box(Vector3(0, H * 0.5, 0), Vector3(W * 0.8, H, D * 0.8), WOOD)
