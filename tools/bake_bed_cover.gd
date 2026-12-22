extends SceneTree
# Bakes game/home/furniture/bed_cover_left.res and bed_cover_right.res: the quilt over somebody who lies in the cottage bed.
#   godot --headless --path game -s res://../tools/bake_bed_cover.gd
# Her side of the patchwork is drawn once more, cut fine and lifted over her body, so every square of the quilt stays where it
# was; a turned-down sheet closes it at her chest. home/at_home.gd puts it on the bed while somebody lies there.
# Bed-local metres: +Z is the foot end, the quilt's top is at TOP. The mesh is centred on her, at the height of the quilt.
const TOP := .60
const CUT := .036
const HALF := .47
const HEM := -.40          # where the quilt begins, over the belly
const FOOT := .98
# along the bed: how high the quilt lies over her, and how wide she is there
const LINE := [[-.60, .215, .25], [-.40, .215, .25], [-.20, .225, .25], [.05, .235, .24], [.24, .205, .22], [.42, .200, .20], [.55, .255, .19], [.66, .255, .175], [.80, .070, .17], [.96, .0, .17]]
const LAYER := 7.0         # the patches lie a hair above the cloth; more here, or the bends would show the cloth through

func lift(x: float, z: float) -> float:
	var h := 0.0
	var w := .2
	for i in LINE.size() - 1:
		if z >= LINE[i][0] and z <= LINE[i + 1][0]:
			var u: float = smoothstep(0.0, 1.0, (z - LINE[i][0]) / (LINE[i + 1][0] - LINE[i][0]))
			h = lerpf(LINE[i][1], LINE[i + 1][1], u)
			w = lerpf(LINE[i][2], LINE[i + 1][2], u)
	var hill := 1.0 - smoothstep(w * .42, w + .15, absf(x))
	var valley := .16 * exp(-pow(x / .05, 2.0)) * smoothstep(.0, .3, z)   # a dip between the legs
	return h * hill * (1.0 - valley)

func normal(x: float, z: float) -> Vector3:
	return Vector3(lift(x - .012, z) - lift(x + .012, z), .024, lift(x, z - .012) - lift(x, z + .012)).normalized()

func _init():
	var bed: Mesh = load("res://home/furniture/bed.res")
	for side: float in [-.42, .42]:
		var path := "res://home/furniture/bed_cover_%s.res" % ("left" if side < 0.0 else "right")
		var mesh := bake(bed, side)
		print(path, "  ", mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size(), " vertices  ", error_string(ResourceSaver.save(mesh, path, ResourceSaver.FLAG_COMPRESS)))
	quit()

func bake(bed: Mesh, side: float) -> ArrayMesh:
	var a := bed.surface_get_arrays(0)
	var points: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var order: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for t in range(0, order.size(), 3):
		var A := points[order[t]]
		var B := points[order[t + 1]]
		var C := points[order[t + 2]]
		if minf(A.y, minf(B.y, C.y)) < TOP - .045 or maxf(A.y, maxf(B.y, C.y)) > TOP + .03: continue
		if absf((B - A).cross(C - A).normalized().y) < .75: continue
		if maxf(A.x, maxf(B.x, C.x)) < side - HALF or minf(A.x, minf(B.x, C.x)) > side + HALF: continue
		if maxf(A.z, maxf(B.z, C.z)) < HEM or minf(A.z, minf(B.z, C.z)) > FOOT: continue
		var n := clampi(ceili(maxf(A.distance_to(B), maxf(B.distance_to(C), C.distance_to(A))) / CUT), 1, 90)
		for i in n:
			for j in n - i:
				var at := func(p: int, q: int) -> Vector3: return A + (B - A) * (float(p) / n) + (C - A) * (float(q) / n)
				_piece(st, [at.call(i, j), at.call(i + 1, j), at.call(i, j + 1)], colors[order[t]], side)
				if i + j < n - 1: _piece(st, [at.call(i + 1, j), at.call(i + 1, j + 1), at.call(i, j + 1)], colors[order[t]], side)
	_sheet(st)
	st.index()
	var mesh := st.commit()
	mesh.surface_set_material(0, bed.surface_get_material(0))
	return mesh

func _piece(st: SurfaceTool, corners: Array, color: Color, side: float):
	var m: Vector3 = (corners[0] + corners[1] + corners[2]) / 3.0
	if absf(m.x - side) > HALF or m.z < HEM or m.z > FOOT: return
	for p: Vector3 in corners:
		var x := p.x - side
		var h := lift(x, p.z)
		st.set_color(color)
		st.set_normal(normal(x, p.z))
		st.add_vertex(Vector3(x, (p.y - TOP) * lerpf(1.0, LAYER, smoothstep(0.0, .03, h)) + h + .002, p.z))

# The sheet, folded back over the edge of the quilt.
func _sheet(st: SurfaceTool):
	var ring := 10
	var steps := 34
	var at := func(i: int, k: int) -> Array:
		var x := lerpf(-HALF, HALF, float(i) / steps)
		var turn := TAU * k / ring
		var fat := .034 * sqrt(maxf(.03, 1.0 - pow(absf(x) / HALF, 6.0)))
		var lean := (lift(x + .01, HEM) - lift(x - .01, HEM)) / .02
		return [Vector3(x, lift(x, HEM) + .012 + sin(turn) * fat, HEM + cos(turn) * fat * 2.2), Vector3(-lean * maxf(0.0, sin(turn)), sin(turn), cos(turn) * .45).normalized()]
	for i in steps:
		for k in ring:
			var q := [at.call(i, k), at.call(i + 1, k), at.call(i + 1, k + 1), at.call(i, k + 1)]
			for c: int in [0, 2, 1, 0, 3, 2]:
				st.set_color(Color("fff1cf"))
				st.set_normal(q[c][1])
				st.add_vertex(q[c][0])
