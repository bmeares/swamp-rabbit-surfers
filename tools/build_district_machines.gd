extends SceneTree
# Sculpts the building site's machines (Knox's chapter, game/district/) out of content/trail_network/shapes.gd and saves
# them as meshes in game/district/machines/. district_kit.gd puts them together; every machine looks along +Z.
#   godot --headless --path game -s ../tools/build_district_machines.gd
const S = preload("res://content/trail_network/shapes.gd")
const OUT := "res://district/machines/"
const YELLOW := Color("e5a323")
const DEEP := Color("c98518")
const DARK := Color("34373b")
const RUBBER := Color("26282b")
const STEEL := Color("7d8389")
const BRIGHT := Color("c4c7c4")
const GLASS := Color("8fb9c9")
const CREAM := Color("f3ead2")
const RUST := Color("cf5f27")
const LAMP := Color("fff0c2")
var st: SurfaceTool

func _initialize():
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.roughness = .62
	for one in ["dozer", "blade", "digger", "digger_arm", "wrecker", "ball", "truck", "bed", "mast", "slew", "jib", "hook"]:
		st = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		call(one)
		st.index()
		var mesh := st.commit()
		mesh.resource_name = one
		mesh.surface_set_material(0, paint)
		var err := ResourceSaver.save(mesh, OUT + one + ".res", ResourceSaver.FLAG_COMPRESS)
		print("MACHINE ", one, " tris=", mesh.surface_get_array_index_len(0) / 3, " box=", mesh.get_aabb(), " saved=", err == OK)
	quit()

# A cab: dark glass inside a painted frame, with a roof that stands out a little.
func cab(at: Vector3, size: Vector3, paint: Color, roof: Color):
	var h := size * .5
	S.brick(st, size - Vector3(.1, .1, .1), at, GLASS, Vector3.ZERO, .1)
	S.brick(st, Vector3(size.x + .02, size.y * .34, size.z + .02), at + Vector3(0, -h.y + size.y * .17, 0), paint, Vector3.ZERO, .1)
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]: S.bar(st, at + Vector3(x * (h.x - .06), -h.y + .1, z * (h.z - .06)), at + Vector3(x * (h.x - .06), h.y - .04, z * (h.z - .06)), .075, paint)
	S.brick(st, Vector3(size.x + .26, .2, size.z + .3), at + Vector3(0, h.y + .04, .03), roof, Vector3.ZERO, .1)
	for x in [-1.0, 1.0]: S.lathe(st, [[0, .09], [.09, .08], [.12, 0], [.1, -.06]], at + Vector3(x * h.x * .72, h.y + .06, h.z + .2), LAMP, Vector3(PI * .5, 0, 0), 12)

func headlight(at: Vector3, r := .16):
	S.lathe(st, [[0, .07], [r * .75, .05], [r * .8, .03]], at, LAMP, Vector3(PI * .5, 0, 0), 14)
	S.lathe(st, [[r * .8, .05], [r, .06], [r, -.06], [0, -.06]], at, DARK, Vector3(PI * .5, 0, 0), 14)

func slats(at: Vector3, size: Vector2, count: int, rotation := Vector3.ZERO):
	S.slab(st, S.rounded(size, .06), .06, at, DARK, rotation)
	var b := Basis.from_euler(rotation)
	for i in count: S.slab(st, S.rounded(Vector2(size.x - .16, size.y / count * .42), .03, 2), .1, at + b * Vector3(0, lerpf(-.5, .5, (i + .5) / count) * (size.y - .12), .01), STEEL, rotation)

func ram(a: Vector3, b: Vector3, r := .1):
	S.bar(st, a, a.lerp(b, .58), r, DEEP, 10)
	S.bar(st, a.lerp(b, .5), b, r * .55, BRIGHT, 8)
	for p in [a, b]: S.ball(st, r * 1.3, p, DARK, 1.0, 10, 5)

func dozer():
	for x in [-1.5, 1.5]:
		S.track(st, Vector3(x, .62, .2), .95, 1.2, 4.8, RUBBER, STEEL)
		S.brick(st, Vector3(1.05, .16, 3.3), Vector3(x, 1.36, .1), DEEP, Vector3.ZERO, .07)        # the guard over it
	S.brick(st, Vector3(1.95, .8, 4.0), Vector3(0, .95, .1), DARK, Vector3.ZERO, .15)
	S.brick(st, Vector3(1.75, 1.15, 2.2), Vector3(0, 1.85, 1.15), YELLOW, Vector3.ZERO, .28, Vector2(.08, .04))
	slats(Vector3(0, 1.75, 2.27), Vector2(1.3, .8), 5)
	for side in [-1.0, 1.0]:
		slats(Vector3(side * .87, 1.72, 1.2), Vector2(1.2, .5), 4, Vector3(0, side * PI * .5, 0))
		headlight(Vector3(side * .6, 2.42, 2.14), .13)
	S.pipe(st, [Vector3(.5, 2.3, 1.3), Vector3(.5, 3.35, 1.3), Vector3(.5, 3.48, 1.24), Vector3(.5, 3.52, 1.12)], .085, DARK, 10)
	S.lathe(st, [[.13, 0], [.14, .03], [.14, .6], [.13, .63]], Vector3(.5, 2.45, 1.3), STEEL)
	S.lathe(st, [[.14, 0], [.14, .22], [.17, .24], [.17, .3], [0, .34]], Vector3(-.45, 2.38, 1.5), DARK)
	S.brick(st, Vector3(2.15, .75, 1.9), Vector3(0, 1.65, -.95), YELLOW, Vector3.ZERO, .2)
	cab(Vector3(0, 2.85, -.8), Vector3(1.75, 1.75, 1.6), YELLOW, CREAM)
	S.brick(st, Vector3(1.9, .8, .6), Vector3(0, 1.75, -2.0), DEEP, Vector3.ZERO, .16)
	for x in [-.6, 0.0, .6]:                              # the ripper
		S.pipe(st, [Vector3(x, 1.6, -2.2), Vector3(x, 1.45, -2.75), Vector3(x, .85, -2.85), Vector3(x, .45, -2.65)], .1, STEEL, 8)
	S.bar(st, Vector3(-.85, 1.5, -2.7), Vector3(.85, 1.5, -2.7), .13, DARK, 10)

func blade():
	var curve := PackedVector2Array()                    # seen from the side: hollow toward the load
	for i in 9:
		var a := lerpf(-1.05, 1.05, i / 8.0)
		curve.append(Vector2(.28 - cos(a) * 1.05 + .52, .45 + sin(a) * .92))
	for i in 9:
		var a := lerpf(1.05, -1.05, i / 8.0)
		curve.append(Vector2(.28 - cos(a) * 1.05 + .34, .45 + sin(a) * .92))
	S.slab(st, curve, 4.6, Vector3(0, 0, .55), YELLOW, Vector3(0, -PI * .5, 0), .03, true)
	S.brick(st, Vector3(4.64, .16, .14), Vector3(0, -.34, 1.02), BRIGHT, Vector3(.45, 0, 0), .05)
	for x in [-1.0, 1.0]:
		S.slab(st, S.rounded(Vector2(.55, 1.7), .12), .1, Vector3(x * 2.3, .45, .72), DEEP, Vector3(0, PI * .5, 0), .03)
		S.bar(st, Vector3(x * 1.95, .2, .45), Vector3(x * 1.95, .1, -2.3), .15, DEEP, 10)
		S.ball(st, .24, Vector3(x * 1.95, .1, -2.3), DARK, 1.0, 12, 6)
		ram(Vector3(x * .75, 1.35, -.75), Vector3(x * .9, .75, .05), .1)
	for x in [-1.2, 0.0, 1.2]: S.slab(st, S.rounded(Vector2(.3, 1.25), .1), .1, Vector3(x, .42, .02), DEEP, Vector3(0, PI * .5, 0), .03)

func digger():
	for x in [-1.25, 1.25]: S.track(st, Vector3(x, .55, 0), .75, 1.05, 4.4, RUBBER, STEEL)
	S.brick(st, Vector3(1.9, .5, 2.6), Vector3(0, .65, 0), DARK, Vector3.ZERO, .15)
	S.lathe(st, [[1.0, 0], [1.05, .06], [1.05, .2], [.95, .26], [0, .26]], Vector3(0, .85, 0), STEEL, Vector3.ZERO, 24)
	S.brick(st, Vector3(2.8, .95, 2.9), Vector3(0, 1.6, -.25), YELLOW, Vector3.ZERO, .22)
	S.brick(st, Vector3(2.7, .75, 1.7), Vector3(0, 2.3, -.85), YELLOW, Vector3.ZERO, .3, Vector2(.08, .1))
	S.brick(st, Vector3(2.7, 1.25, .75), Vector3(0, 1.75, -1.85), DARK, Vector3.ZERO, .34)                       # the counterweight
	slats(Vector3(1.4, 1.85, -.9), Vector2(1.3, .6), 5, Vector3(0, PI * .5, 0))
	slats(Vector3(-1.4, 1.75, -1.0), Vector2(1.0, .5), 4, Vector3(0, -PI * .5, 0))
	S.pipe(st, [Vector3(.8, 2.6, -1.1), Vector3(.8, 3.15, -1.1), Vector3(.8, 3.25, -1.2)], .08, DARK, 10)
	cab(Vector3(-.68, 2.7, .5), Vector3(1.25, 1.75, 1.6), YELLOW, CREAM)
	S.brick(st, Vector3(.75, .6, .6), Vector3(.6, 2.0, .95), DEEP, Vector3.ZERO, .16)                              # where the arm sits
	for x in [-1.0, 1.0]: headlight(Vector3(x * .95, 1.55, 1.2), .12)

func digger_arm():                                           # turns about its own foot
	var boom := PackedVector2Array([Vector2(-.22, -.2), Vector2(.2, -.26), Vector2(1.5, 1.55), Vector2(2.6, 2.15), Vector2(4.35, 2.2), Vector2(4.45, 2.34), Vector2(4.35, 2.5), Vector2(2.4, 2.75), Vector2(1.0, 2.1), Vector2(-.2, .3)])
	S.slab(st, boom, .46, Vector3.ZERO, YELLOW, Vector3(0, -PI * .5, 0), .06, true)
	var stick := PackedVector2Array([Vector2(3.95, 2.95), Vector2(4.25, 2.95), Vector2(4.75, 2.3), Vector2(5.02, -.3), Vector2(4.84, -.42), Vector2(4.68, -.3), Vector2(4.2, 2.1), Vector2(3.9, 2.75)])
	S.slab(st, stick, .34, Vector3.ZERO, DEEP, Vector3(0, -PI * .5, 0), .05, true)
	var scoop := PackedVector2Array([Vector2(5.1, -.2), Vector2(4.55, -.15), Vector2(4.2, -.55), Vector2(4.1, -1.05), Vector2(4.3, -1.42), Vector2(4.42, -1.4), Vector2(4.34, -1.05), Vector2(4.42, -.7), Vector2(4.72, -.42), Vector2(5.12, -.42)])
	S.slab(st, scoop, 1.15, Vector3.ZERO, DARK, Vector3(0, -PI * .5, 0), .03, true)
	var cheek := PackedVector2Array([Vector2(5.1, -.2), Vector2(4.55, -.15), Vector2(4.2, -.55), Vector2(4.1, -1.05), Vector2(4.3, -1.42), Vector2(4.75, -1.0), Vector2(5.12, -.42)])
	for x in [-.58, .58]: S.slab(st, cheek, .07, Vector3(x, 0, 0), DARK, Vector3(0, -PI * .5, 0), .02, true)
	for k in 5: S.brick(st, Vector3(.12, .1, .3), Vector3(lerpf(-.46, .46, k / 4.0), -1.46, 4.43), BRIGHT, Vector3(.7, 0, 0), .04)
	for x in [-.32, .32]: ram(Vector3(x, .25, .55), Vector3(x, 1.75, 1.75), .1)
	ram(Vector3(0, 2.85, 2.5), Vector3(0, 2.9, 4.0), .1)
	ram(Vector3(0, 2.1, 4.75), Vector3(0, .1, 5.12), .08)
	for p in [Vector3(0, 0, 0), Vector3(0, 2.34, 4.32), Vector3(0, -.28, 4.85)]: S.bar(st, p + Vector3(-.36, 0, 0), p + Vector3(.36, 0, 0), .13, STEEL, 12)

func wrecker():
	for x in [-1.7, 1.7]: S.track(st, Vector3(x, .6, 0), 1.05, 1.2, 5.4, RUBBER, STEEL)
	S.brick(st, Vector3(2.6, .55, 3.2), Vector3(0, .8, 0), DARK, Vector3.ZERO, .15)
	S.lathe(st, [[1.25, 0], [1.3, .06], [1.3, .2], [1.2, .26], [0, .26]], Vector3(0, 1.0, 0), STEEL, Vector3.ZERO, 24)
	S.brick(st, Vector3(3.3, 1.25, 4.4), Vector3(0, 1.9, -.2), YELLOW, Vector3.ZERO, .25)
	S.brick(st, Vector3(1.6, .95, 2.4), Vector3(.75, 2.9, -.9), YELLOW, Vector3.ZERO, .28, Vector2(.08, .06))
	S.brick(st, Vector3(3.1, 1.6, .95), Vector3(0, 1.95, -2.65), DARK, Vector3.ZERO, .36)
	slats(Vector3(1.66, 1.95, -.7), Vector2(1.8, .7), 5, Vector3(0, PI * .5, 0))
	slats(Vector3(-1.66, 1.95, -1.1), Vector2(1.3, .7), 5, Vector3(0, -PI * .5, 0))
	cab(Vector3(-.95, 3.2, 1.1), Vector3(1.4, 1.7, 1.7), YELLOW, CREAM)
	S.pipe(st, [Vector3(1.1, 3.3, -1.5), Vector3(1.1, 4.0, -1.5), Vector3(1.1, 4.12, -1.62)], .09, DARK, 10)
	S.lathe(st, [[0, -.75], [.62, -.75], [.62, -.65], [.36, -.62], [.36, .62], [.62, .65], [.62, .75], [0, .75]], Vector3(.1, 2.75, .4), STEEL, Vector3(0, 0, PI * .5), 18)      # the winch
	var foot := Vector3(0, 2.5, .2)
	var tip := Vector3(0, 14.5, 9.0)
	var along := (tip - foot).normalized()
	var over := along.cross(Vector3.RIGHT).normalized()
	if over.y < 0.0: over = -over
	var spot := func(k: float, x: float, y: float) -> Vector3:
		var w: float = lerpf(.62, .3, k) * minf(1.0, .25 + k * 6.0) * (1.0 if k < .94 else lerpf(1.0, .5, (k - .94) / .06))
		return foot.lerp(tip, k) + Vector3.RIGHT * x * w + over * y * w
	for x in [-1.0, 1.0]:
		for y in [-1.0, 1.0]:
			for i in 9: S.strut(st, spot.call(i / 9.0, x, y), spot.call((i + 1) / 9.0, x, y), .085, YELLOW)
	for i in 9:
		var a := i / 9.0
		var b := (i + 1) / 9.0
		var f := 1.0 if i % 2 == 0 else -1.0
		for x in [-1.0, 1.0]: S.strut(st, spot.call(a, x, f), spot.call(b, x, -f), .05, DEEP)
		for y in [-1.0, 1.0]: S.strut(st, spot.call(a, f, y), spot.call(b, -f, y), .05, DEEP)
	S.lathe(st, [[0, -.22], [.42, -.22], [.46, -.17], [.34, -.06], [.34, .06], [.46, .17], [.42, .22], [0, .22]], tip, DARK, Vector3(0, 0, PI * .5), 20)
	var peak := Vector3(0, 6.2, -2.4)                    # the gantry that holds it up
	for x in [-.7, .7]:
		S.strut(st, Vector3(x, 2.4, -.6), peak + Vector3(x * .3, 0, 0), .09, YELLOW)
		S.strut(st, Vector3(x, 2.6, -2.4), peak + Vector3(x * .3, 0, 0), .09, YELLOW)
		S.strut(st, peak + Vector3(x * .3, 0, 0), tip + Vector3(x * .3, .25, -.2), .035, DARK)
	S.bar(st, peak - Vector3(.3, 0, 0), peak + Vector3(.3, 0, 0), .14, DARK, 10)
	S.strut(st, Vector3(.1, 3.2, .5), tip + Vector3(0, .42, 0), .03, DARK)

func ball():                                                 # hangs from the boom's tip
	for i in 22:                                             # a chain, link by link
		var y := -.55 - i * .47
		var ring := []
		for k in 9:
			var a := TAU * k / 8.0
			var across := cos(a) * .13
			ring.append(Vector3(across if i % 2 == 0 else 0.0, y + sin(a) * .29, 0.0 if i % 2 == 0 else across))
		S.pipe(st, ring, .05, STEEL, 6)
	S.lathe(st, [[0, .5], [.2, .48], [.26, .38], [.3, .1], [.55, -.02], [.62, -.12], [.62, -.2]], Vector3(0, -11.3, 0), STEEL, Vector3.ZERO, 18)
	S.ball(st, 1.5, Vector3(0, -12.8, 0), Color("3f4449"), 1.0, 28, 16)
	S.lathe(st, [[1.49, -.12], [1.535, -.09], [1.535, .09], [1.49, .12]], Vector3(0, -12.8, 0), DARK, Vector3.ZERO, 28)

func truck():
	for x in [-.55, .55]: S.brick(st, Vector3(.26, .4, 8.0), Vector3(x, 1.05, -.2), DARK, Vector3.ZERO, .08)
	for z in [3.0, -1.25, -2.85]:
		S.bar(st, Vector3(-1.1, .75, z), Vector3(1.1, .75, z), .13, STEEL, 10)
		for side in [-1.0, 1.0]:
			S.wheel(st, Vector3(side * 1.15, .75, z), .75, .5, side, RUBBER, CREAM)
			if z < 0.0: S.wheel(st, Vector3(side * .62, .75, z), .75, .42, side, RUBBER, DARK)
	S.brick(st, Vector3(2.45, 1.0, 2.3), Vector3(0, 1.75, 3.15), YELLOW, Vector3.ZERO, .3)
	cab(Vector3(0, 2.75, 2.85), Vector3(2.3, 1.5, 1.5), YELLOW, CREAM)
	slats(Vector3(0, 1.72, 4.31), Vector2(1.25, .62), 4)
	S.brick(st, Vector3(2.6, .36, .34), Vector3(0, 1.1, 4.3), BRIGHT, Vector3.ZERO, .14)
	for side in [-1.0, 1.0]:
		headlight(Vector3(side * .92, 1.72, 4.3), .19)
		var arch := PackedVector2Array()
		for i in 9: arch.append(Vector2.from_angle(PI * i / 8.0) * .98)
		for i in 9: arch.append(Vector2.from_angle(PI * (8 - i) / 8.0) * .84)
		S.slab(st, arch, .62, Vector3(side * 1.12, .78, 3.0), DEEP, Vector3(0, PI * .5, 0), .04, true)
		S.pipe(st, [Vector3(side * 1.15, 2.6, 3.75), Vector3(side * 1.45, 2.65, 3.85)], .03, DARK, 6)
		S.brick(st, Vector3(.1, .5, .28), Vector3(side * 1.5, 2.65, 3.85), DARK, Vector3.ZERO, .05)
		S.brick(st, Vector3(.45, .1, .8), Vector3(side * 1.2, .95, 1.75), DARK, Vector3.ZERO, .04)
	S.lathe(st, [[0, -.75], [.3, -.74], [.36, -.66], [.36, .66], [.3, .74], [0, .75]], Vector3(1.05, 1.0, .6), BRIGHT, Vector3(PI * .5, 0, 0), 16)
	S.pipe(st, [Vector3(-1.05, 1.3, 1.85), Vector3(-1.05, 3.7, 1.85), Vector3(-1.05, 3.85, 1.75)], .085, STEEL, 10)

func bed():                                                  # turns about the hinge at its back
	S.slab(st, S.rounded(Vector2(2.75, 6.3), .15), .16, Vector3(0, .15, 3.1), RUST.darkened(.2), Vector3(PI * .5, 0, 0), .04)
	for side in [-1.0, 1.0]:
		var wall := PackedVector2Array([Vector2(.0, .1), Vector2(6.2, .1), Vector2(6.3, .5), Vector2(6.3, 1.85), Vector2(-.25, 1.65), Vector2(-.1, .5)])
		S.slab(st, wall, .12, Vector3(side * 1.36, 0, 0), RUST, Vector3(0, -PI * .5, 0), .03)
		for z in [.7, 2.1, 3.5, 4.9]: S.brick(st, Vector3(.14, 1.5, .2), Vector3(side * 1.46, .95, z), RUST.darkened(.12), Vector3.ZERO, .06)
		S.bar(st, Vector3(side * 1.42, 1.66, -.25), Vector3(side * 1.42, 1.86, 6.3), .1, RUST.lightened(.08), 10)
	S.slab(st, S.rounded(Vector2(2.75, 1.75), .1), .12, Vector3(0, .98, 6.2), RUST, Vector3.ZERO, .03)
	S.slab(st, S.rounded(Vector2(2.75, 1.45), .1), .12, Vector3(0, .9, -.1), RUST.darkened(.1), Vector3.ZERO, .03)
	S.brick(st, Vector3(2.7, .12, 1.3), Vector3(0, 1.98, 6.75), RUST, Vector3(-.12, 0, 0), .05)          # over the cab's back

func mast():                                                 # three meters of tower
	for x in [-.8, .8]:
		for z in [-.8, .8]: S.strut(st, Vector3(x, 0, z), Vector3(x, 3, z), .13, YELLOW, 8)
	for k in 4:
		var b := Basis(Vector3.UP, k * PI * .5)
		S.strut(st, b * Vector3(-.8, .05, .8), b * Vector3(.8, .05, .8), .07, YELLOW)
		S.strut(st, b * Vector3(-.8, .05, .8), b * Vector3(.8, 1.55, .8), .06, DEEP)
		S.strut(st, b * Vector3(.8, 1.55, .8), b * Vector3(-.8, 3.0, .8), .06, DEEP)

func slew():                                                 # what turns on top of it, without the jib
	S.lathe(st, [[1.15, -.35], [1.3, -.25], [1.3, .1], [1.1, .2], [0, .2]], Vector3.ZERO, DARK, Vector3.ZERO, 24)
	for x in [-.55, .55]:
		for z in [-.5, .5]: S.strut(st, Vector3(x, .1, z), Vector3(0, 7.0, 0), .12, YELLOW, 8)
	for y in [2.2, 4.2]:
		var w: float = 1.0 - y / 7.0
		for k in 4:
			var b := Basis(Vector3.UP, k * PI * .5)
			S.strut(st, b * Vector3(-.55, 0, .5) * Vector3(w, 0, w) + Vector3.UP * y, b * Vector3(.55, 0, .5) * Vector3(w, 0, w) + Vector3.UP * y, .06, DEEP)
	S.ball(st, .28, Vector3(0, 7.0, 0), DARK, 1.0, 12, 6)
	for z in [-.6, .6]: S.strut(st, Vector3(0, .8, z), Vector3(-12, .8, z), .13, YELLOW, 8)
	for i in 6:
		var f := 1.0 if i % 2 == 0 else -1.0
		S.strut(st, Vector3(-i * 2.0, .8, f * .6), Vector3(-(i + 1) * 2.0, .8, -f * .6), .06, DEEP)
	for i in 3: S.brick(st, Vector3(.85, 2.3, 1.9), Vector3(-9.3 - i * .95, .1, 0), Color("9a9c9a") if i % 2 == 0 else Color("8a8d8c"), Vector3.ZERO, .14)
	S.lathe(st, [[0, -.6], [.5, -.6], [.5, -.5], [.32, -.46], [.32, .46], [.5, .5], [.5, .6], [0, .6]], Vector3(-6.5, 1.3, 0), STEEL, Vector3(PI * .5, 0, 0), 16)
	for z in [-.5, .5]: S.strut(st, Vector3(0, 6.9, 0), Vector3(-10.5, 1.0, z), .05, DARK)
	cab(Vector3(1.6, -.55, 1.45), Vector3(1.9, 1.9, 1.6), CREAM, YELLOW)

func jib():                                                  # four meters of it, along +X
	for z in [-.55, .55]: S.strut(st, Vector3(0, .35, z), Vector3(4, .35, z), .1, YELLOW)
	S.strut(st, Vector3(0, 1.45, 0), Vector3(4, 1.45, 0), .11, YELLOW)
	for i in 2:
		var x := i * 2.0
		for z in [-.55, .55]:
			S.strut(st, Vector3(x, .35, z), Vector3(x + 1, 1.45, 0), .05, DEEP)
			S.strut(st, Vector3(x + 1, 1.45, 0), Vector3(x + 2, .35, z), .05, DEEP)
		S.strut(st, Vector3(x, .35, -.55), Vector3(x, .35, .55), .05, DEEP)

func hook():                                                 # the block with its hook, hanging from y 0
	S.brick(st, Vector3(.55, .95, .4), Vector3(0, -.45, 0), RUST, Vector3.ZERO, .16)
	S.lathe(st, [[0, -.26], [.34, -.26], [.36, -.2], [.36, .2], [.34, .26], [0, .26]], Vector3(0, -.3, 0), DARK, Vector3(PI * .5, 0, 0), 18)
	var bend := []
	for i in 9:
		var a := lerpf(PI * .5, -PI * .95, i / 8.0)
		bend.append(Vector3(cos(a) * .26, -1.4 + sin(a) * .3, 0))
	S.pipe(st, [Vector3(0, -.9, 0)] + bend, .085, STEEL, 10)
