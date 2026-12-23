extends "res://../tools/sunday_cast.gd"
## Bends the rider's glasses and saves them as game/sunday/cast/<build>_glasses_<id>.res, one skinned piece on the head bone.
##   godot --headless --path game -s "$PWD/tools/sunday_glasses.gd"
## Measures are those of the face (sunday/face.gd): the eyes sit at x .136, y -.037 and are .05 high, the brows at y .072.
## The frame is painted on the accent channel, so its color is set at run time. Its own shading is a tortoise pattern, which only
## shows where the color does not replace it (content/char_kit.gd). The bare edge of a lens is on the outfit channel, which takes
## a shade of the wearer's skin there. The lower rims pass below the freckles and above the smile.
const EDGE := "edge"
const METAL := "cda75e"
const SMOKE := "39434f"
const MIDDLE := Vector2(.139, -.034)
# points: corners of the right lens around MIDDLE. soft: how far each corner is rounded. wire: half as wide as the frame.
# hinge: how high the temples start, otherwise at the upper outer corner. bridge: how high the nose piece sits. rim: below this height there is no frame, only the edge of the lens.
var shapes := {
	"oval": {"points": ellipse(.097, .073), "wire": .0072, "hinge": .012, "bridge": .012},
	"rectangle": {"points": [[-.072, -.09], [.113, -.09], [.124, .056], [-.106, .056]], "soft": .04, "wire": .0085, "bridge": 0.004},
	"square": {"points": [[-.058, -.094], [.098, -.094], [.108, .076], [-.099, .078]], "soft": .044, "wire": .0145, "bridge": 0.014},
	"halfrim": {"points": [[-.074, -.09], [.097, -.09], [.106, .065], [-.099, .065]], "soft": .038, "wire": .0125, "bridge": 0.006, "rim": -.028},
	"halfround": {"points": ellipse(.099, .092), "wire": .0105, "hinge": .03, "bridge": .024, "rim": .006},
	"browline": {"points": [[-.076, -.082], [.078, -.082], [.104, .072], [-.099, .064]], "soft": .06, "wire": .0195, "bridge": 0.014, "rim": .02, "under": .006},
	"cateye": {"points": [[-.056, -.092], [.094, -.092], [.131, .088], [-.097, .05]], "soft": .052, "wire": .0115, "bridge": 0.01, "wing": .011},
	"aviator": {"points": [[-.03, -.112], [.07, -.105], [.112, -.01], [.092, .064], [-.084, .064], [-.092, .0]], "soft": .06, "wire": .0075, "bridge": -0.004, "bar": .029},
	"hexagon": {"points": [[-.05, -.095], [.06, -.095], [.113, -.008], [.056, .08], [-.056, .08], [-.108, -.008]], "soft": .014, "wire": .0088, "hinge": .008, "bridge": .008},
	"heart": {"points": heart(), "wire": .0115, "hinge": .03, "bridge": .022},
	"sunglasses": {"points": [[-.076, -.08], [.08, -.08], [.106, .074], [-.1, .07]], "soft": .05, "wire": .0145, "bridge": 0.01, "dark": true},
}

static func ellipse(w: float, h: float) -> Array:
	var out := []
	for i in 32: out.append([w * sin(TAU * i / 32), -h * cos(TAU * i / 32)])
	return out

static func heart() -> Array:
	var out := []
	for i in 40:
		var a := PI + TAU * i / 40
		var x := -16 * signf(sin(a)) * pow(absf(sin(a)), 3.0 if cos(a) > 0 else 1.7)  # full below, for the freckles
		var y := 13 * cos(a) - 5 * cos(2 * a) - 2 * cos(3 * a) - cos(4 * a)
		if cos(a) > 0: y += 3 * exp(-x * x / 14)  # a shallow notch, clear of the eye
		out.append([.0079 * x, .0072 * y + .002])
	return out

# The frame follows the bend of the face.
static func bend(p: Vector2, ahead := 0.0) -> Vector3:
	return Vector3(p.x, p.y, .34 - .8 * p.x * p.x + ahead)

# An even run of points round the lens, from its lowest point outwards and up.
func outline(shape: Dictionary, count: int) -> PackedVector2Array:
	var corners: Array = shape.points
	var line := PackedVector2Array()
	for i in corners.size():
		var at := Vector2(corners[i][0], corners[i][1])
		if not shape.has("soft"):
			line.append(at)
			continue
		var before := Vector2(corners[i - 1][0], corners[i - 1][1])
		var after := Vector2(corners[(i + 1) % corners.size()][0], corners[(i + 1) % corners.size()][1])
		var a := at.move_toward(before, minf(shape.soft, at.distance_to(before) * .5))
		var b := at.move_toward(after, minf(shape.soft, at.distance_to(after) * .5))
		for k in 7:
			var t := k / 6.0
			line.append(a.lerp(at, t).lerp(at.lerp(b, t), t))
	line.append(line[0])
	var length := 0.0
	for i in line.size() - 1: length += line[i].distance_to(line[i + 1])
	var out := PackedVector2Array()
	var gone := 0.0
	var next := 0.0
	for i in line.size() - 1:
		var part := line[i].distance_to(line[i + 1])
		while next < gone + part and out.size() < count:
			out.append(MIDDLE + line[i].lerp(line[i + 1], (next - gone) / part))
			next += length / count
		gone += part
	var low := 0
	for i in count:
		if out[i].y + absf(out[i].x - MIDDLE.x) * .2 < out[low].y + absf(out[low].x - MIDDLE.x) * .2: low = i
	return out.slice(low) + out.slice(0, low)

# A rounded bar along a line. up: which way its broad side faces. wide: half its width at each point, deep: half its depth.
func bar(line: PackedVector3Array, up: PackedVector3Array, wide: PackedFloat32Array, deep: float, closed: bool, sides := 8) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := line.size()
	var at := []
	var out := []
	for i in n:
		var ahead := (line[(i + 1) % n] if closed or i < n - 1 else line[i]) - (line[i - 1] if closed or i > 0 else line[i])
		var along := ahead.normalized()
		var across := along.cross(up[i]).normalized()
		var face := across.cross(along)
		for k in sides:
			var a := TAU * (k + .5) / sides
			var c := Vector2(signf(cos(a)) * pow(absf(cos(a)), .7), signf(sin(a)) * pow(absf(sin(a)), .7))
			at.append(line[i] + across * c.x * wide[i] + face * c.y * deep)
			out.append((across * c.x / wide[i] + face * c.y / deep).normalized())
	for i in (n if closed else n - 1):
		for k in sides:
			var a := i * sides + k
			var b := i * sides + (k + 1) % sides
			var c := (i + 1) % n * sides + k
			var d := (i + 1) % n * sides + (k + 1) % sides
			for tri in [[a, b, c], [b, d, c]]: facet(tool, tri.map(func(j): return at[j]), tri.map(func(j): return out[j]))
	if not closed:
		for i in [0, n - 1]:
			var end := (line[0] - line[1] if i == 0 else line[i] - line[i - 1]).normalized()
			for k in range(1, sides - 1):
				facet(tool, [at[i * sides], at[i * sides + k], at[i * sides + k + 1]], [end, end, end])
	tool.index()
	return tool.commit()

func facet(tool: SurfaceTool, at: Array, out: Array):
	var turned: bool = (at[1] - at[0]).cross(at[2] - at[0]).dot(out[0] + out[1] + out[2]) > 0
	for j in ([0, 2, 1] if turned else [0, 1, 2]):
		tool.set_normal(out[j])
		tool.set_color(Color.WHITE)
		tool.set_uv(Vector2.ZERO)
		tool.add_vertex(at[j])

func add(mesh: Mesh, xf: Transform3D, paint := ""):
	paint_channel = {"": 4, EDGE: 1}.get(paint, 0)
	add_part(mesh, xf, Color.WHITE if paint_channel else Color(paint))
	if paint == "": mottle(parts[-1][0], xf)

# Warm blotches from amber to dark brown, multiplied by the color of the frame.
func mottle(a: Array, xf: Transform3D):
	var back := xf.affine_inverse()
	for i in a[2].size():
		var p: Vector3 = back * a[2][i]
		p.x = absf(p.x) + .013 * signf(p.x)
		var blot := sin(p.x * 61 + 2.1 * sin(p.y * 47)) * sin(p.y * 73 + p.z * 38 + 1.7 * sin(p.x * 39))
		a[4][i] = Color(.16, .1, .075).lerp(Color.WHITE, smoothstep(-.3, .35, blot))

func rim(line: PackedVector2Array, half: Callable, deep: float, closed: bool, xf: Transform3D, paint := ""):
	var at := PackedVector3Array()
	var up := PackedVector3Array()
	var wide := PackedFloat32Array()
	for p in line:
		at.append(bend(p))
		up.append(Vector3(1.6 * p.x, 0, 1).normalized())
		wide.append(half.call(p))
	add(bar(at, up, wide, deep, closed), xf, paint)

func glasses(shape: Dictionary, xf: Transform3D):
	var wire: float = shape.wire
	var deep := clampf(wire, .0075, .011)
	var loop := outline(shape, 36)
	for s in [1, -1]:
		var line := PackedVector2Array()
		for p in loop: line.append(Vector2(p.x * s, p.y))
		var half := func(p: Vector2) -> float:
			return wire + float(shape.get("wing", 0)) * smoothstep(.15, .25, absf(p.x)) * smoothstep(-.06, .04, p.y)
		if shape.has("rim"):
			var first := 0
			while loop[first].y < shape.rim: first += 1
			var last := loop.size() - 1
			while loop[last].y < shape.rim: last -= 1
			var under: float = shape.get("under", .0042)
			var paint: String = METAL if shape.has("under") else EDGE
			# The frame thins out towards its open ends.
			rim(line.slice(first, last + 1), func(p): return wire * lerpf(.62, 1., smoothstep(shape.rim, shape.rim + .035, p.y)), deep, false, xf)
			rim(line.slice(last) + line.slice(0, first + 1), func(_p): return under, under, false, xf, paint)
		else:
			rim(line, half, deep, true, xf)
		if shape.get("dark", false): lens(line, xf)
	var inner := 1.0
	var hinge := Vector2.ZERO
	for p in loop:
		if absf(p.y - shape.bridge) < .012: inner = minf(inner, p.x)
		if shape.has("hinge"):
			if absf(p.y - shape.hinge) < .012 and p.x > hinge.x: hinge = p
		elif p.x + p.y * .6 > hinge.x + hinge.y * .6: hinge = p
	nose(inner, shape.bridge, .011, minf(wire, .0125), deep, xf)
	if shape.has("bar"): nose(.07, shape.bar, .0, wire, deep, xf)
	temples(bend(hinge), clampf(wire, .009, .0145), xf)

func nose(x: float, y: float, rise: float, wide: float, deep: float, xf: Transform3D):
	var line := PackedVector2Array()
	for i in 7: line.append(Vector2(lerpf(-x, x, i / 6.0), y + rise * (1. - pow(i / 3.0 - 1., 2))))
	rim(line, func(_p): return wide, deep, false, xf)

# From the hinge back along the temple, ending inside the ear.
func temples(front: Vector3, wide: float, xf: Transform3D):
	for s in [1, -1]:
		var way := Curve3D.new()
		for p in [[front, Vector3(.03, 0, -.012)], [Vector3(.327, lerpf(front.y, .014, .4), .185), Vector3(.018, 0, -.06)],
			[Vector3(.364, .016, .075), Vector3(.004, 0, -.04)], [Vector3(.357, .012, .004), Vector3(0, 0, -.02)]]:
			way.add_point(p[0] * Vector3(s, 1, 1), -p[1] * Vector3(s, 1, 1), p[1] * Vector3(s, 1, 1))
		var line := PackedVector3Array()
		var up := PackedVector3Array()
		var width := PackedFloat32Array()
		for i in 11:
			var d := way.get_baked_length() * i / 10
			var here := way.sample_baked(d, true)
			var along := way.sample_baked(minf(d + .01, way.get_baked_length()), true) - way.sample_baked(maxf(d - .01, 0), true)
			line.append(here)
			up.append(along.cross(Vector3.UP).normalized() * -s)
			width.append(wide)
		add(bar(line, up, width, .0075, false, 6), xf)

# Dark glass, a little lighter towards the cheek, with a pale stroke of sky on it. Seen from behind as well.
func lens(line: PackedVector2Array, xf: Transform3D):
	var centre := Vector2.ZERO
	for p in line: centre += p / line.size()
	for back in [false, true]:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in line.size():
			var n := Vector3(1.6 * centre.x, 0, 1).normalized() * (-1 if back else 1)
			facet(tool, [bend(centre), bend(line[i]), bend(line[(i + 1) % line.size()])], [n, n, n])
		tool.index()
		add(tool.commit(), xf, SMOKE)
		var a: Array = parts[-1][0]
		for i in a[2].size():
			var y: float = (xf.affine_inverse() * a[2][i]).y - MIDDLE.y
			a[4][i] = Color("222a36").lerp(Color("5b6776"), smoothstep(-.02, -.085, y)).srgb_to_linear()
	var glint := SurfaceTool.new()
	glint.begin(Mesh.PRIMITIVE_TRIANGLES)
	for stroke in [[-.05, .02], [-.018, .009]]:
		var q := []
		for c in [[-.026, -.034], [.02, .034]]:
			for e in [-1, 1]: q.append(bend(centre + Vector2(stroke[0] + c[0] + e * stroke[1] * .5 + .012, c[1]), .0025))
		for tri in [[0, 1, 2], [1, 3, 2]]: facet(glint, tri.map(func(j): return q[j]), [Vector3.BACK, Vector3.BACK, Vector3.BACK])
	glint.index()
	add(glint.commit(), xf, "aebccb")

# The round pair: two plain rings.
func rings(xf: Transform3D):
	var actor := Actor.new()
	var face := Vector3.UP * 1.575
	for s in [-1, 1]:
		var frame := face + Vector3(.139 * s, -.03, .341)
		actor.part("ring", frame, Vector3.ONE * .103, Color.WHITE, Basis(Vector3.RIGHT, PI / 2))
	actor.rod(face + Vector3(-.04, -.023, .341), face + Vector3(.04, -.023, .341), .012, Color.WHITE)
	paint_channel = 4
	assemble(actor, xf.translated_local(-face))
	for part in parts: mottle(part[0], xf)
	temples(Vector3(.236, -.022, .335), .011, xf)

func run():
	wardrobe = true
	for build in ["male", "female"]:
		var base: String = "res://assets/characters/rider/rider_wardrobe_" + build + ".glb"
		var side := Kit.sidecar(base)
		var c: Array = side.head_centre_godot
		var f: float = side.head_radius * Kit.RIDER_HEAD_SCALE / .345
		joint(Kit.template(base).mi.body.skin, "head")
		var xf := Transform3D(Basis(Vector3.UP, PI).scaled(Vector3(f * .94, f, f * 1.07)), Vector3(c[0], c[1], c[2]) + Kit.RIDER_HEAD_OFFSET)
		for id in ["round"] + shapes.keys():
			parts.clear()
			if id == "round": rings(xf)
			else: glasses(shapes[id], xf)
			var mesh := Kit.mesh_of(Kit.merge_arrays(parts))
			mesh.set_meta("preserved_head_detail", true)
			if ResourceSaver.save(mesh, OUTPUT + build + "_glasses_" + id + ".res", ResourceSaver.FLAG_COMPRESS) != OK:
				push_error("Unable to save " + id)
				quit(1)
				return
			print(build, " ", id, " ", mesh.surface_get_array_index_len(0) / 3, " triangles")
	quit()
