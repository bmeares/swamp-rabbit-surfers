extends SceneTree
## What waits beside the trail and what she carries home from it (explore/trail_finds.gd, explore/flower_basket.gd): the
## flower patches of the four seasons, the small bunches and the wicker basket on her rear rack, and the trail coin. Drawn with
## the cottage's own kit and flowers, saved as finished meshes, so that nothing is built while she rides.
## godot --headless --path game -s ../tools/bake_outings.gd -- --write
const KIT = preload("res://home/decor_kit.gd")
const FLOWERS = preload("res://home/flowers.gd")
const OUT := "res://explore/art/"
const WICKER := Color("c39a5f")
const GLOSSY := Color("2f5a35")
const LONG := 2.7        # m along the trail
const DEEP := 1.25       # m away from it
# How many plants stand in a patch, how high they are, and how many blossoms each carries.
const WILD := {
	"daffodil": [30, .36, 1], "tulip": [28, .38, 1], "pansy": [20, .17, 2],
	"susan": [17, .48, 3], "coneflower": [13, .54, 3], "zinnia": [17, .44, 3], "cosmos": [18, .60, 3], "sunflower": [16, .95, 1]}
const CAMELLIA := ["df5f86", "e2d3cc", "c42f45", "ee9ab2"]
const BERRY := Color("c8242c")
# The community garden on McHan Street (content/community.gd): what stands in its beds from spring to fall, and in winter.
const CROPS := ["tomatoes", "carrots", "beans", "sunflowers", "collards", "turnips", "pansies"]
const TOP := .30         # m: the earth in a garden bed over the ground
const WOOD := Color("b58b5a")

var valid := true
var write := false
var marked := false      # this mesh remembers its blossoms
var rng := RandomNumberGenerator.new()

func _initialize():
	write = "--write" in OS.get_cmdline_user_args()
	if write: DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for kind: String in WILD: _save("patch_" + kind, _patch(kind), 10000)
	_save("patch_camellia", _camellias(), 10000)
	_save("patch_holly", _hollies(), 10000)
	for kind: String in FLOWERS.KINDS + ["camellia", "holly"]: _save("bunch_" + kind, _bunch(kind), 1500)
	_save("basket", _basket(), 3300)
	_save("coin", _coin(), 1300)
	_save("coffee", _coffee(), 700)
	_save("garden_bed", _garden_bed(), 1200)
	_save("garden_stand", _stand(), 1800)
	for kind: String in CROPS:
		_save("crop_" + kind, _crop(kind), 7000)
		if kind not in ["sunflowers", "pansies"]: _save("pick_" + kind, _pick(kind), 2200)
	_save("crop_sprouts", _sprouts(), 700)
	_save("crop_sown", _sown(), 2400)
	quit(0 if valid else 1)

# A kit whose first surface also remembers the middle of the blossom a corner belongs to, and when it is picked.
func _kit() -> RefCounted:
	var k := KIT.new()
	k.sts[0].set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	marked = true
	_green(k)
	return k

func _green(k):
	if marked: k.sts[0].set_custom(0, Color(0, 0, 0, -1))
func _head(k, at: Vector3):
	if marked: k.sts[0].set_custom(0, Color(at.x, at.y, at.z, clampf(at.x / LONG + .5 + rng.randf_range(-.04, .04), 0.0, 1.0)))

# The flowers are drawn with both sides of every petal. Their shader shows both sides anyway: one is enough.
func _one_side(st: SurfaceTool) -> SurfaceTool:
	var a := st.commit_to_arrays()
	var at: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var colors: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var out := SurfaceTool.new()
	out.begin(Mesh.PRIMITIVE_TRIANGLES)
	if marked: out.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	var seen := {}
	for i in range(0, at.size(), 3):
		var corners := [at[i].snappedf(.0001), at[i + 1].snappedf(.0001), at[i + 2].snappedf(.0001)]
		corners.sort()
		if seen.has(corners) or corners[0] == corners[1] or corners[1] == corners[2]: continue
		seen[corners] = true
		for j in range(i, i + 3):
			out.set_color(colors[j])
			out.set_normal(normals[j])
			if marked: out.set_custom(0, Color(a[Mesh.ARRAY_CUSTOM0][j * 4], a[Mesh.ARRAY_CUSTOM0][j * 4 + 1], a[Mesh.ARRAY_CUSTOM0][j * 4 + 2], a[Mesh.ARRAY_CUSTOM0][j * 4 + 3]))
			out.add_vertex(at[j])
	return out

func _save(id: String, k, most: int):
	var st := _one_side(k.sts[0])
	st.index()
	var parts := ImporterMesh.new()
	parts.add_surface(Mesh.PRIMITIVE_TRIANGLES, st.commit_to_arrays(), [], {}, null, "", Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT if marked else 0)
	parts.generate_lods(25.0, 60.0, [])
	var mesh: ArrayMesh = parts.get_mesh()
	var faces := mesh.surface_get_array_index_len(0) / 3
	print("OUTINGS ", id, " faces=", faces, " lods=", parts.get_surface_lod_count(0), " ", mesh.get_aabb())
	valid = valid and faces > 0 and faces <= most
	if write: valid = ResourceSaver.save(mesh, OUT + id + ".res", ResourceSaver.FLAG_COMPRESS) == OK and valid
	marked = false

# --- patches -------------------------------------------------------------------------------------------------------------
# Scattered as if they had seeded themselves: dense in the middle, a few strays at the rim.
func _place(i: int, n: int) -> Vector3:
	var a := i * 2.39996 + rng.randf_range(-.25, .25)
	var r := sqrt((i + .6) / n) * rng.randf_range(.86, 1.08)
	return Vector3(cos(a) * r * LONG * .5, 0, sin(a) * r * DEEP * .5)

func _tuft(k, at: Vector3, high: float, col: Color):
	for j in 5:
		var turn := j * 1.26 + rng.randf()
		FLOWERS._leaf(k, at, Vector3(cos(turn) * .42, 1, sin(turn) * .42).normalized(), high * rng.randf_range(.7, 1.1), .030, col.lightened(.05 * (j % 2)))

func _patch(kind: String) -> RefCounted:
	var k := _kit()
	rng.seed = hash("trail " + kind)
	var spec: Array = WILD[kind]
	var n: int = spec[0]
	for i in 34: _tuft(k, _place(i, 34) * 1.06, float(spec[1]) * rng.randf_range(.34, .62) + .05, FLOWERS.GREEN.lerp(Color("8a9a4a"), rng.randf() * .6))
	for i in n: _plant(k, kind, _place(i, n), float(spec[1]) * rng.randf_range(.82, 1.16), int(spec[2]), i)
	return k

func _plant(k, kind: String, at: Vector3, h: float, heads: int, i: int):
	var green: Color = FLOWERS.GREEN.lerp(FLOWERS.DEEP, rng.randf() * .8)
	if kind in ["tulip", "daffodil"]:
		for j in 4:
			var turn := j * 1.57 + rng.randf() * .6
			FLOWERS._leaf(k, at, Vector3(cos(turn) * .34, 1, sin(turn) * .34).normalized(), h * rng.randf_range(.66, .92), .046 if kind == "tulip" else .024, green.lightened(.05 * (j % 2)))
	elif kind == "pansy":
		k.orb(at + Vector3(0, .035, 0), .095, green, Vector3(1.2, .62, 1.0), 0, Basis(Vector3.UP, rng.randf() * TAU), 8, 5)
	for j in heads:
		var turn := j * TAU / heads + i * 1.3
		var lean := Vector3(cos(turn) * .30, 1, sin(turn) * .30).normalized() if heads > 1 else Vector3(rng.randf_range(-.12, .12), 1, rng.randf_range(-.12, .12)).normalized()
		var top := at + lean * h * rng.randf_range(.84, 1.10)
		k.cyl(at.lerp(top, .5), .016 if kind == "sunflower" else .008, at.distance_to(top), green.darkened(.1), 4, 0, Basis(Quaternion(Vector3.UP, (top - at).normalized())))
		if not kind in ["tulip", "daffodil", "pansy"]:
			var leaves := 4 if kind == "sunflower" else 2
			for l in leaves:
				var way := turn + l * 2.6 + .8
				FLOWERS._leaf(k, at.lerp(top, .18 + .52 * l / leaves), Vector3(cos(way), .55, sin(way)).normalized(), h * (.24 if kind == "sunflower" else .34), h * (.15 if kind == "sunflower" else .085), green.lightened(rng.randf_range(.02, .14)))
		var look := (lean + Vector3(rng.randf_range(-.45, .45), 0, rng.randf_range(-.45, .45))).normalized()
		_head(k, top)
		FLOWERS.blossom(k, kind, top, look, i + j, rng.randf() * TAU, 1.10 if kind == "sunflower" else 1.55)
		_green(k)

# A low evergreen: a few rounded lumps of green, and glossy leaves lying all over them like shingles, tips up and a little out.
func _bush(k, at: Vector3, r: float, high: float, leaves: int, leaf: Callable) -> Array:
	var spots := []
	var turn := rng.randf() * TAU
	k.orb(at + Vector3(0, high * .50, 0), 1.0, GLOSSY.lightened(.02), Vector3(r * .86, high * .46, r * .82), 0, Basis(), 9, 6)
	for j in 3:   # it did not grow perfectly round
		var way := Vector3(cos(turn + j * 2.1), .25 + .30 * (j % 2), sin(turn + j * 2.1))
		k.orb(at + Vector3(0, high * .46, 0) + way * Vector3(r * .50, high * .42, r * .46), 1.0, GLOSSY.lightened(.05 + .04 * j), Vector3(r * .50, high * .30, r * .48), 0, Basis(), 7, 5)
	k.cyl(at + Vector3(0, .05, 0), .030, .12, Color("6b523b"), 5)
	for i in leaves:
		var up := 1.0 - 1.72 * (i + .5) / leaves
		var a := i * 2.39996
		var flat := sqrt(maxf(0.0, 1.0 - up * up))
		var out := Vector3(cos(a) * flat, up, sin(a) * flat)
		var bulge := 1.0
		for j in 3: bulge = maxf(bulge, .90 + .33 * maxf(0.0, out.dot(Vector3(cos(turn + j * 2.1), .25 + .30 * (j % 2), sin(turn + j * 2.1)).normalized())))
		var root := at + Vector3(0, high * .49, 0) + out * Vector3(r * .88, high * .47, r * .84) * bulge * rng.randf_range(.97, 1.04)
		if root.y < .03: continue
		var rise := (Vector3.UP - out * out.y)
		rise = rise.normalized() if rise.length() > .15 else Vector3(cos(a * 3.1), 0, sin(a * 3.1))
		rise = rise.rotated(out, rng.randf_range(-1.25, 1.25))
		leaf.call(root, (rise + out * rng.randf_range(.22, .70)).normalized(), out, .5 + .5 * out.y)
		spots.append([root, out])
	return spots

func _camellias() -> RefCounted:
	var k := _kit()
	rng.seed = 1886
	var leaf := func(at: Vector3, way: Vector3, over: Vector3, high: float): FLOWERS._blade(k, at - way * .05, way, over, .150, .080, GLOSSY.lightened(.03 + .13 * high + rng.randf_range(.0, .10)), .22)
	var bushes := [[Vector3(-.92, 0, .06), .37, .62], [Vector3(-.05, 0, -.10), .45, .76], [Vector3(.88, 0, .08), .38, .58]]
	for b in bushes.size():
		var spots := _bush(k, bushes[b][0], bushes[b][1], bushes[b][2], 116, leaf)
		var tint := b
		var last := []
		for s in spots:
			if s[1].y < -.15 or last.any(func(q): return q.distance_to(s[0]) < .205): continue
			last.append(s[0])
			_rosette(k, s[0] + s[1] * .045, (s[1] + Vector3.UP * .25).normalized(), .088 * rng.randf_range(.86, 1.10), Color(CAMELLIA[(tint + (1 if last.size() % 5 == 0 else 0)) % CAMELLIA.size()]))
	for i in 9: _tuft(k, _place(i, 9), .13, Color("7f8f4c"))
	# a few petals already lie on the ground
	for i in 10:
		var at := _place(i, 10) * 1.05 + Vector3.UP * .016
		FLOWERS._blade(k, at, Vector3(cos(i * 2.1), .05, sin(i * 2.1)).normalized(), Vector3.UP, .048, .040, Color(CAMELLIA[i % 3]), -.2)
	return k

# A formal camellia: rings of round petals, tighter and steeper toward the middle.
func _rosette(k, at: Vector3, up: Vector3, r: float, col: Color):
	_head(k, at)
	var side := up.cross(Vector3.FORWARD if absf(up.z) < .9 else Vector3.RIGHT).normalized()
	var b := Basis(side, up, side.cross(up)).orthonormalized() * Basis(Vector3.UP, rng.randf() * TAU)
	for ring in 4:
		var n: int = [8, 7, 5, 3][ring]
		for j in n:
			FLOWERS._petal(k, at + up * r * (.02 + ring * .10), b, (j + ring * .5) * TAU / n, .06 + ring * .36, r * (1.0 - ring * .20), r * (.80 - ring * .13), col.lightened(ring * .05 + .03 * (j % 2)), -.16)
	k.orb(at + up * r * .42, r * .13, Color("f1c552"), Vector3(1, .8, 1), 0, b, 6, 4)
	_green(k)

func _hollies() -> RefCounted:
	var k := _kit()
	rng.seed = 1225
	var leaf := func(at: Vector3, way: Vector3, over: Vector3, high: float): _holly_leaf(k, at - way * .04, way, over, .158, .096, GLOSSY.lerp(Color("4a8a44"), .15 + .35 * high + rng.randf() * .35))
	for b: Array in [[Vector3(-.95, 0, -.05), .36, .66], [Vector3(-.02, 0, .10), .42, .82], [Vector3(.93, 0, -.04), .37, .60]]:
		var last := []
		for s in _bush(k, b[0], b[1], b[2], 82, leaf):
			if s[1].y < -.30 or last.any(func(q): return q.distance_to(s[0]) < .205): continue
			last.append(s[0])
			_berries(k, s[0] + s[1] * .035, s[1])
	for i in 9: _tuft(k, _place(i, 9), .13, Color("7f8f4c"))
	return k

func _berries(k, at: Vector3, out: Vector3):
	_head(k, at)
	var side := out.cross(Vector3.UP if absf(out.y) < .9 else Vector3.RIGHT).normalized()
	for j in 3:
		k.orb(at + side.rotated(out, j * 2.09) * .021 + out * rng.randf_range(.0, .018), .0225, BERRY.lightened(.10 * (j % 2)), Vector3.ONE, 0, Basis(), 5, 3)
	_green(k)

# A holly leaf: three points on each side and one in front, the edges a little raised.
func _holly_leaf(k, at: Vector3, dir: Vector3, over: Vector3, length: float, width: float, col: Color):
	var side := dir.cross(over).normalized()
	var ridge := []
	for u: float in [0.0, .22, .36, .54, .68, .84, 1.0]: ridge.append(at + dir * length * u - over * length * .16 * u * u)
	var wide := [.10, 1.0, .52, 1.0, .50, .82, .0]
	for s: float in [-1.0, 1.0]:
		for i in 6:
			var a: Vector3 = ridge[i] + side * s * width * .5 * wide[i] + over * width * .16 * wide[i]
			var b: Vector3 = ridge[i + 1] + side * s * width * .5 * wide[i + 1] + over * width * .16 * wide[i + 1]
			FLOWERS._face(k, ridge[i], a, b, col.darkened(.12), col.lightened(.10), col.lightened(.10), over)
			FLOWERS._face(k, ridge[i], b, ridge[i + 1], col.darkened(.12), col.lightened(.10), col.darkened(.12), over)

# --- the basket on her rack ------------------------------------------------------------------------------------------------
# A few stems with their leaves, standing in the basket. Origin: where they are stuck in.
func _bunch(kind: String) -> RefCounted:
	var k := KIT.new()
	rng.seed = hash("bunch " + kind)
	if kind == "holly":
		for j in 7:
			var way := Vector3(cos(j * 2.4) * .60, 1, sin(j * 2.4) * .60).normalized()
			_holly_leaf(k, way * .05, way, Vector3(-way.x, .5, -way.z).normalized(), .115, .062, GLOSSY.lerp(Color("3f7a3c"), rng.randf()))
		_berries(k, Vector3(.012, .115, .014), Vector3.UP)
		_berries(k, Vector3(-.045, .085, .030), Vector3(-.5, 1, .3).normalized())
		return k
	for j in 3:
		var way := Vector3(cos(j * 2.1 + .5) * .34, 1, sin(j * 2.1 + .5) * .34).normalized()
		var top := way * rng.randf_range(.125, .175)
		k.cyl(top * .5, .005, top.length(), FLOWERS.DEEP, 4, 0, Basis(Quaternion(Vector3.UP, way)))
		if kind == "camellia": _rosette(k, top, (way + Vector3(0, .3, .25)).normalized(), .056, Color(CAMELLIA[j % CAMELLIA.size()]))
		else: FLOWERS.blossom(k, kind, top, (way + Vector3(0, .2, .30)).normalized(), j, j * 1.7, .52 if kind == "sunflower" else .92)
	for j in 5:
		var turn := j * 1.26 + .4
		FLOWERS._leaf(k, Vector3.UP * .01, Vector3(cos(turn) * .8, 1, sin(turn) * .8).normalized(), .125, .044, GLOSSY.lightened(.08) if kind == "camellia" else FLOWERS.GREEN.lerp(FLOWERS.DEEP, rng.randf()))
	return k

# Round wicker, woven in rings, with a thick braided rim and a leather strap. Origin: its bottom.
func _basket() -> RefCounted:
	var k := KIT.new()
	rng.seed = 7
	var rings := 8
	for i in rings:
		var u := float(i) / (rings - 1)
		var r := lerpf(.118, .158, u)
		for j in 20:   # over one stake, under the next
			var a0 := TAU * j / 20.0
			var a1 := TAU * (j + 1) / 20.0
			var bulge := .006 * (1.0 if (i + j) % 2 else -1.0)
			var p := Vector3(cos(a0) * (r + bulge), .014 + u * .128, sin(a0) * (r + bulge))
			var q := Vector3(cos(a1) * (r - bulge), .014 + u * .128, sin(a1) * (r - bulge))
			k.cyl((p + q) * .5, .0098, p.distance_to(q) * 1.06, WICKER.lightened(.10 * ((i + j) % 2) - .04), 4, 0, Basis(Quaternion(Vector3.UP, (q - p).normalized())))
	for j in 22:   # the rim
		var a := TAU * j / 22.0
		var way := Vector3(-sin(a), .35 if j % 2 else -.35, cos(a)).normalized()
		k.cyl(Vector3(cos(a) * .163, .152, sin(a) * .163), .0125, .058, WICKER.lightened(.16 if j % 2 else .05), 5, 0, Basis(Quaternion(Vector3.UP, way)))
	k.cyl(Vector3(0, .010, 0), .118, .016, WICKER.darkened(.22), 16)
	k.orb(Vector3(0, .118, 0), .148, Color("6f8a45").darkened(.18), Vector3(1, .10, 1), 0, Basis(), 14, 5)   # moss for the stems
	for x: float in [-.062, .062]: k.box(Vector3(x, .088, .152), Vector3(.020, .118, .012), Color("7a4a2c"), 0, Basis(Vector3.RIGHT, .27))
	return k

# --- the trail coin -------------------------------------------------------------------------------------------------------------
# A small gold piece with the rabbit on both sides, standing upright. Origin: its middle.
func _coin() -> RefCounted:
	var k := KIT.new()
	var gold := Color("f6bf3a")
	var turn := Basis(Vector3.RIGHT, PI * .5)
	k.cyl(Vector3.ZERO, .270, .046, gold, 28, 0, turn)
	for j in 28:   # a raised rim
		var a := TAU * (j + .5) / 28.0
		k.box(Vector3(cos(a) * .272, sin(a) * .272, 0), Vector3(.030, .063, .074), Color("ffd968"), 0, Basis(Vector3.BACK, a))
	for s: float in [-1.0, 1.0]:
		var light := Color("fff0b4")
		k.orb(Vector3(0, -.075, s * .026), .100, light, Vector3(1.0, .86, .18), 0, Basis(), 12, 6)
		k.orb(Vector3(0, .040, s * .028), .064, light, Vector3(1.0, .95, .24), 0, Basis(), 11, 6)
		for x: float in [-1.0, 1.0]: k.orb(Vector3(x * .034, .135, s * .026), .060, light, Vector3(.36, 1.12, .20), 0, Basis(Vector3.BACK, -x * .20), 9, 6)
	return k

# --- a coffee to go ---------------------------------------------------------------------------------------------------------------
# A paper cup with a green sleeve and a daisy on it. Origin: the middle of its foot; the opening in the lid is on her side (+z).
func _coffee() -> RefCounted:
	var k := KIT.new()
	k.cyl(Vector3(0, .052, 0), .0300, .104, Color("fbf4e6"), 20, 0, Basis(), .0400)
	k.cyl(Vector3(0, .050, 0), .0350, .050, Color("3f7d5c"), 20, 0, Basis(), .0398)
	for i in 7:
		var a := TAU * i / 7.0
		k.orb(Vector3(cos(a) * .0088, .051 + sin(a) * .0088, -.0378), .0058, Color("fffaf0"), Vector3(1.25, .8, .4), 0, Basis(Vector3.BACK, a), 7, 4)
	k.orb(Vector3(0, .051, -.0388), .0050, Color("eeb53c"), Vector3(1, 1, .6), 0, Basis(), 8, 4)
	k.cyl(Vector3(0, .1075, 0), .0428, .009, Color("6b452d"), 20)
	k.cyl(Vector3(0, .1165, 0), .0385, .011, Color("7a5236"), 20, 0, Basis(), .0345)
	k.box(Vector3(0, .1222, .0215), Vector3(.0130, .0020, .0052), Color("2c1b12"))
	return k

# --- the community garden -------------------------------------------------------------------------------------------------------
# A raised bed of old planks, 2.8 by 1.8 m, deep enough to stand on a slope. Origin: its middle, on the ground.
func _garden_bed() -> RefCounted:
	var k := KIT.new()
	rng.seed = 31
	for z: float in [-.93, .93]:
		for row in 3: k.box(Vector3(rng.randf_range(-.015, .015), .27 - row * .205, z), Vector3(2.92, .195, .06), WOOD.lightened(rng.randf_range(-.05, .12)), 0, Basis(Vector3.BACK, rng.randf_range(-.004, .004)))
	for x: float in [-1.43, 1.43]:
		for row in 3: k.box(Vector3(x, .27 - row * .205, 0), Vector3(.06, .195, 1.80), WOOD.lightened(rng.randf_range(-.05, .12)))
		for z: float in [-.86, .86]: k.box(Vector3(x * .955, .10, z), Vector3(.10, .62, .10), WOOD.darkened(.22))
	k.box(Vector3(0, .13, 0), Vector3(2.80, .28, 1.80), FLOWERS.SOIL.darkened(.10))
	for z: float in [-.52, 0.0, .52]: k.orb(Vector3(0, TOP - .055, z), .5, FLOWERS.SOIL, Vector3(2.66, .16, .44), 0, Basis(), 18, 8)
	return k

# Where plant i of a bed stands: in rows, as somebody with a string and two sticks would do it.
func _row(i: int, rows: int, per: int) -> Vector3:
	var z := (float(i / per) / maxf(1.0, rows - 1) - .5) * 1.04 if rows > 1 else 0.0
	return Vector3(((i % per + .5) / per - .5) * 2.48 + rng.randf_range(-.03, .03), TOP + .015, z + rng.randf_range(-.025, .025))

func _sown() -> RefCounted:
	var k := KIT.new()
	rng.seed = 5
	for i in 24: k.orb(_row(i, 3, 8), .052, FLOWERS.SOIL.lightened(.07), Vector3(1.2, .5, 1.0), 0, Basis(), 8, 5)
	return k

func _sprouts() -> RefCounted:
	var k := KIT.new()
	rng.seed = 5
	for i in 24:
		var at := _row(i, 3, 8)
		var turn := rng.randf() * PI
		for l in 4: FLOWERS._leaf(k, at, Vector3(cos(turn + l * 1.57), .75 + .5 * (l % 2), sin(turn + l * 1.57)).normalized(), .17 - .04 * (l % 2), .085, FLOWERS.GREEN.lightened(rng.randf_range(.06, .24)))
	return k

func _crop(kind: String) -> RefCounted:
	var k := KIT.new()
	rng.seed = hash("crop " + kind)
	match kind:
		"tomatoes":
			for i in 6:
				var at := _row(i, 2, 3)
				k.cyl(at + Vector3(0, .56, 0), .015, 1.20, Color("c9a773"), 5, 0, Basis(Vector3.BACK, rng.randf_range(-.03, .03)))
				for j in 7:
					var turn := j * 2.4 + i
					k.orb(at + Vector3(cos(turn) * .065, .17 + j * .125, sin(turn) * .065), .150 - j * .011, FLOWERS.GREEN.lerp(FLOWERS.DEEP, rng.randf()), Vector3(1.05, .92, 1.0), 0, Basis(Vector3.UP, turn), 8, 5)
				for j in 26:
					var turn := j * 2.4
					var u := j / 26.0
					FLOWERS._leaf(k, at + Vector3(cos(turn), 0, sin(turn)) * lerpf(.13, .05, u) + Vector3.UP * (.12 + .98 * u), Vector3(cos(turn), rng.randf_range(-.55, .10), sin(turn)).normalized(), lerpf(.20, .13, u), .125, FLOWERS.GREEN.lightened(rng.randf_range(-.06, .16)))
				for j in 7:
					var turn := j * 2.1 + i
					var ripe := rng.randf()
					_fruit(k, at + Vector3(cos(turn), 0, sin(turn)) * (.215 - .014 * j) + Vector3.UP * (.18 + .105 * j), rng.randf_range(.046, .058), Color("d8382a") if ripe > .30 else Color("ee8a35") if ripe > .12 else Color("a5b84c"))
		"carrots":
			for i in 24:
				var at := _row(i, 3, 8)
				k.orb(at + Vector3.UP * .006, .034, Color("ee7f2d"), Vector3(1, .8, 1), 0, Basis(), 8, 4)
				_feather(k, at + Vector3.UP * .02, .30)
		"beans":
			for x: float in [-.72, .72]:
				var tip := Vector3(x, TOP + 1.42, 0)
				for j in 5:
					var a := TAU * j / 5.0 + .3
					var foot := Vector3(x + cos(a) * .50, TOP - .02, sin(a) * .58)
					var way := (tip - foot).normalized()
					var end := tip + way * .16
					k.cyl((foot + end) * .5, .013, foot.distance_to(end), Color("d2b27d"), 5, 0, Basis(Quaternion(Vector3.UP, way)))
					for l in 13:
						var turn := l * 2.2 + j
						var on := foot.lerp(tip, .06 + .072 * l)
						for m in 2: FLOWERS._leaf(k, on, Vector3(cos(turn + m * 2.6), rng.randf_range(-.95, -.25), sin(turn + m * 2.6)).normalized(), .185, .155, FLOWERS.GREEN.lerp(FLOWERS.DEEP, rng.randf()).lightened(rng.randf_range(0, .12)))
						if l % 3 == 1: _bean(k, on + Vector3(cos(turn), 0, sin(turn)) * .05, Vector3(cos(turn) * .16, -1, sin(turn) * .16).normalized())
				k.cyl(tip, .026, .05, Color("a58452"), 7)
		"sunflowers":
			for i in 8:
				var at := _row(i, 2, 4)
				var h := rng.randf_range(1.12, 1.42)
				var top := at + Vector3(rng.randf_range(-.05, .05), h, rng.randf_range(-.03, .05))
				k.cyl(at.lerp(top, .5), .018, at.distance_to(top), FLOWERS.DEEP.lightened(.06), 5, 0, Basis(Quaternion(Vector3.UP, (top - at).normalized())))
				for l in 8: FLOWERS._leaf(k, at.lerp(top, .10 + .098 * l), Vector3(cos(l * 2.5 + i), rng.randf_range(-.35, .15), sin(l * 2.5 + i)).normalized(), .34 - .020 * l, .25 - .015 * l, FLOWERS.GREEN.lightened(rng.randf_range(-.04, .14)))
				# They all look the same way, as sunflowers do: to the southeast, over the shoulder of whoever comes up the garden.
				FLOWERS.blossom(k, "sunflower", top, Vector3(.35 + rng.randf_range(-.2, .2), .55, .75 + rng.randf_range(-.15, .15)).normalized(), i, rng.randf() * TAU, 1.42)
		"collards":
			for i in 8:
				_collard(k, _row(i, 2, 4), .37, 13)
		"turnips":
			for i in 18:
				var at := _row(i, 3, 6)
				_turnip(k, at + Vector3.UP * .018, .062)
				for l in 7: FLOWERS._leaf(k, at + Vector3.UP * .06, Vector3(cos(l * .9 + i) * .55, 1, sin(l * .9 + i) * .55).normalized(), rng.randf_range(.22, .30), .092, FLOWERS.GREEN.lightened(rng.randf_range(.0, .16)))
		"pansies":
			for i in 21:
				var at := _row(i, 3, 7)
				_plant(k, "pansy", at, .20, 2, i)
				for l in 7: FLOWERS._leaf(k, at + Vector3.UP * .03, Vector3(cos(l * .9 + i), .32, sin(l * .9 + i)).normalized(), .15, .075, FLOWERS.GREEN.lightened(rng.randf_range(.0, .18)))
	return k

func _fruit(k, at: Vector3, r: float, col: Color):
	k.orb(at, r, col, Vector3(1.04, .88, 1.04), 0, Basis(Vector3.RIGHT, PI * .5), 9, 6)
	for j in 4: FLOWERS._leaf(k, at + Vector3.UP * r * .80, Vector3(cos(j * 1.57), .15, sin(j * 1.57)).normalized(), r * .75, r * .32, FLOWERS.DEEP)

# The green of a carrot.
func _feather(k, at: Vector3, high: float, over := Vector3.UP):
	for j in 7:
		var turn := j * .9 + rng.randf()
		var way := (over + Vector3(cos(turn), 0, sin(turn)) * .38).normalized()
		var long := high * rng.randf_range(.75, 1.1)
		var green := Color("6fa544").lightened(rng.randf_range(-.06, .14))
		FLOWERS._leaf(k, at, way, long, .022, green)
		for l in 3: FLOWERS._leaf(k, at + way * long * (.42 + .18 * l), (way + Vector3(cos(turn + 1.6 + l * 3.0), .1, sin(turn + 1.6 + l * 3.0)) * .9).normalized(), long * .30, .030, green.lightened(.04))

func _bean(k, at: Vector3, way: Vector3):
	k.cyl(at + way * .075, .0095, .15, Color("7db14a"), 5, 0, Basis(Quaternion(Vector3.UP, -way)), .0065)

func _collard(k, at: Vector3, long: float, leaves: int):
	for l in leaves:
		var turn := l * 2.4
		var u := float(l) / leaves                      # the outer leaves first, the young ones upright in the middle
		var way := Vector3(cos(turn) * lerpf(.95, .28, u), lerpf(.42, 1.0, u), sin(turn) * lerpf(.95, .28, u)).normalized()
		var col := Color("4d7d5c").lerp(Color("78a45f"), u).lightened(rng.randf_range(-.03, .06))
		var size := long * lerpf(1.0, .72, u)
		FLOWERS._leaf(k, at, way, size, size * .60, col)
		k.cyl(at + way * size * .27, .0085, size * .54, Color("cfe0b0"), 4, 0, Basis(Quaternion(Vector3.UP, way)), .004)

func _turnip(k, at: Vector3, r: float):
	k.orb(at, r, Color("f4ecdf"), Vector3(1.05, .92, 1.05), 0, Basis(), 9, 6)
	k.orb(at + Vector3.UP * r * .16, r * 1.01, Color("a5568f"), Vector3(1.05, .84, 1.05), 0, Basis(), 9, 6)

# What lies in the wicker basket after she has picked a bed. Origin: the bottom of the basket.
func _pick(kind: String) -> RefCounted:
	var k := KIT.new()
	rng.seed = hash("pick " + kind)
	match kind:
		"tomatoes":
			for i in 11:
				var ring := 0 if i > 7 else 1
				var a := i * TAU / (8.0 if ring else 3.0)
				_fruit(k, Vector3(cos(a) * (.098 if ring else .042), .142 if ring else .196, sin(a) * (.098 if ring else .042)), .044, Color("d8382a").lightened(rng.randf_range(-.02, .08)))
		"carrots":
			for i in 9:
				var at := Vector3(-.095 + .048 * (i % 5) + (.022 if i > 4 else 0.0), .140 if i < 5 else .176, rng.randf_range(-.015, .015))
				k.cyl(at + Vector3(0, 0, .035), .021, .17, Color("ee7f2d").lightened(rng.randf_range(-.04, .08)), 8, 0, Basis(Vector3.RIGHT, PI * .5 - .12), .007)
				_feather(k, at + Vector3(0, .012, -.045), .17, Vector3(0, .8, -1).normalized())
		"beans":
			for i in 26:
				var a := rng.randf_range(-.5, .5)
				k.cyl(Vector3(rng.randf_range(-.085, .085), .135 + .0024 * i, rng.randf_range(-.03, .03)), .0092, .19, Color("7db14a").lightened(rng.randf_range(-.06, .14)), 5, 0, Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, PI * .5 + rng.randf_range(-.10, .10)), .006)
		"turnips":
			for i in 7:
				var at := Vector3(cos(i * TAU / 6.0) * .088, .148, sin(i * TAU / 6.0) * .088) if i < 6 else Vector3(0, .188, 0)
				_turnip(k, at, .048)
				for l in 3: FLOWERS._leaf(k, at + Vector3.UP * .038, Vector3(cos(l * 2.1 + i), .9, sin(l * 2.1 + i)).normalized(), .13, .055, FLOWERS.GREEN.lightened(rng.randf_range(0, .14)))
		"collards":
			for i in 3: _collard(k, Vector3(cos(i * 2.1) * .055, .115, sin(i * 2.1) * .055), .24, 9)
	return k

# The table by the street where the neighbors leave what they have picked: planks on trestles, two posts, a board with the
# garden's name and a small striped roof. Origin: its middle on the ground, the street is on its -Z side.
func _stand() -> RefCounted:
	var k := KIT.new()
	rng.seed = 12
	for i in 4: k.box(Vector3(0, .78, -.27 + i * .18), Vector3(1.86, .045, .168), WOOD.lightened(rng.randf_range(.02, .16)))
	for x: float in [-.80, .80]:
		for z: float in [-.26, .26]: k.box(Vector3(x, .28, z), Vector3(.07, 1.00, .07), WOOD.darkened(.16))
		k.box(Vector3(x, .34, 0), Vector3(.05, .07, .50), WOOD.darkened(.10))
		k.box(Vector3(x * 1.13, .88, 0), Vector3(.085, 2.36, .085), WOOD.darkened(.08))
	k.box(Vector3(0, .69, -.345), Vector3(1.80, .11, .035), WOOD.darkened(.05))
	k.box(Vector3(0, 1.63, 0), Vector3(1.90, .40, .05), Color("3d6b4f"))
	for y: float in [1.435, 1.825]: k.box(Vector3(0, y, 0), Vector3(1.94, .035, .075), Color("e9d9b4"))
	for x: float in [-.955, .955]: k.box(Vector3(x, 1.63, 0), Vector3(.035, .42, .075), Color("e9d9b4"))
	for side: float in [-1.0, 1.0]:
		for i in 11:
			var col := Color("fbf1da") if i % 2 else Color("cf5a45")
			var lean := Basis(Vector3.RIGHT, side * .50)
			k.box(Vector3(-1.05 + .21 * i, 2.075, side * .235), Vector3(.21, .028, .54), col, 0, lean)
			k.orb(Vector3(-1.05 + .21 * i, 1.948, side * .468), .105, col, Vector3(1, .62, .16), 0, Basis(), 9, 4)      # the scallops of its edge
	k.cyl(Vector3(0, 2.205, 0), .030, 2.34, Color("e9d9b4"), 8, 0, Basis(Vector3.BACK, PI * .5))
	return k
