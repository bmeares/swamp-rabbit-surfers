# b40 HERO: the Honor Tower plaza at Unity Park. In life (DJI Honor Tower 2023, build/b39/world/refs/unity/honor_DJI_0013)
# the tower stands in a ~40 m round bed of dark mulch with low plantings, crossed by a broad concrete path that spirals
# in to the tower's base and a narrower granite-gravel spiral inside it; the glb only brings a plain 16 m concrete disc.
# One draped mesh (vertex colours, polar grid, 6 cm over the terrain) around the glb's disc, plus planting points that
# world_builder plants with the scatter (hero_plants). Called from world_builder._landmarks for the tower.
extends RefCounted

const R_IN := 0.0      # b40 review: from the centre (the glb's 8 m disc sat under the terrain: a grass "hole" at the base)
const R_OUT := 20.5    # the mulch bed's edge (wavy by +/- 0.8 m)
const RINGS := 26
const SEGS := 96
const MULCH := Color(0.25, 0.16, 0.1)
const CONCRETE := Color(0.8, 0.78, 0.74)
const GRAVEL := Color(0.6, 0.59, 0.56)

static func _spiral_d(r: float, th: float, r0: float, r1: float, turns: float) -> float:
	# distance (in r) from the nearest turn of the spiral running r0 (th = 0) -> r1 (th = turns * TAU)
	var best := INF
	for k in range(-1, int(ceil(turns)) + 1):
		var t := th + TAU * k
		if t < 0.0 or t > turns * TAU:
			continue
		best = minf(best, absf(r - lerpf(r0, r1, t / (turns * TAU))))
	return best

static func classify(r: float, th: float) -> int:  # 0 lawn (none), 1 mulch, 2 concrete, 3 gravel
	if r > R_OUT + 0.8 * sin(3.0 * th + 0.7):
		return 0
	if r < 8.3:
		return 2  # the tower's own concrete apron
	if _spiral_d(r, th, 18.0, 8.2, 1.15) < 1.35 or (r > 16.5 and absf(wrapf(th - 0.0, -PI, PI)) < 0.09 * 20.0 / r):
		return 2  # the concrete spiral, joined to the outer walk at th = 0
	if _spiral_d(r, wrapf(th + PI, 0.0, TAU), 14.5, 8.0, 0.9) < 0.75:
		return 3
	return 1

static func add(w: Node3D, lm: Dictionary, node: Node3D):
	if w.server or not w.HONOR_PLAZA:
		return
	var xf: Transform3D = node.transform
	var c := Vector2(xf.origin.x, xf.origin.z)
	var a0: float = xf.basis.get_euler().y
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var vert := func(r: float, th: float) -> Vector3:
		var p := c + Vector2.from_angle(th + a0) * r
		return Vector3(p.x, w.terrain.height(p.x, p.y) + 0.06, p.y)
	var col := func(k: int, r: float, th: float) -> Color:
		var n := fposmod(sin(r * 12.9898 + th * 78.233) * 43758.5453, 1.0)
		var base: Color = [MULCH, MULCH, CONCRETE, GRAVEL][k]
		return base * (0.9 + 0.2 * n) if k != 2 else base * (0.97 + 0.06 * n)
	var dr := (R_OUT + 1.0 - R_IN) / RINGS
	for i in RINGS:
		for j in SEGS:
			var r0 := R_IN + i * dr
			var r1 := r0 + dr
			var t0 := TAU * j / SEGS
			var t1 := TAU * (j + 1) / SEGS
			var k := classify((r0 + r1) * 0.5, (t0 + t1) * 0.5)
			if k == 0:
				continue
			var cc: Color = col.call(k, (r0 + r1) * 0.5, (t0 + t1) * 0.5)
			var q := [vert.call(r0, t0), vert.call(r1, t0), vert.call(r1, t1), vert.call(r0, t1)]
			for idx in [0, 1, 2, 0, 2, 3]:
				st.set_color(cc)
				st.set_normal(Vector3.UP)
				st.add_vertex(q[idx])
	# (explicit up normals: the bed is near-flat and a generated normal would follow the winding)
	var mi := MeshInstance3D.new()
	mi.name = "honor_plaza"
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.95
	m.cull_mode = BaseMaterial3D.CULL_DISABLED  # (winding-proof: it is only ever seen from above)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 600.0
	w.add_child(mi)
	# low plantings in the mulch (grasses, ferns, a few round shrubs), planted with the scatter
	var r := RandomNumberGenerator.new()
	r.seed = 2023
	for n in 160:
		var rr := sqrt(r.randf_range(64.0, R_OUT * R_OUT))
		var th := r.randf() * TAU
		if classify(rr, th) != 1 or classify(rr + 0.9, th) != 1 or classify(rr - 0.9, th) != 1:
			continue
		var p := c + Vector2.from_angle(th + a0) * rr
		w.hero_plants.append([p.x, p.y, "shrub" if r.randf() < 0.18 else ("fern_cluster" if r.randf() < 0.3 else "grass_cluster_%d" % r.randi_range(1, 3))])
