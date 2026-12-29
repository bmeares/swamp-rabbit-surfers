extends RefCounted
## Historic green steel plate-girder railroad bridge carrying the Swamp Rabbit
## Trail Green Line (trail 65) over SC 146 Woodruff Road (road 932).
## Sources:
##   City of Greenville 2024/2026 Pictometry orthophotos:
##     https://citygis.greenvillesc.gov/arcgis/rest/services/CityImagery/2026_Pictometry_SP/MapServer
##   OpenStreetMap way 186582830 (bridge=yes, layer=1, width=4.572) & way 12432916
##   Greenville County 4 ft contours (data/elevation/heightmap_4m.png)
const Beams = preload("res://world/trail_decks.gd")

const CENTER := Vector2(5181.48, 1500.06)
const AXIS := Vector2(0.58722762, 0.80942185)  # trail[65] seg (5173.6,1489.2)->(5195.8,1519.8)
const ROAD_AXIS := Vector2(0.82291117, -0.56817005)  # road[932] seg (5145.8,1524.7)->(5197.5,1489.0)
const LENGTH := 43.0       # full deck + concrete abutment approach slabs (HALF = 21.5 m)
const HALF := LENGTH * 0.5
const GIRDER_HALF := 17.6  # 35.2 m steel plate girders (OSM way 186582830 = 34.94 m)
const TOP := 10.55         # riding surface; slab/floorbeams underside 10.00 m (>= 5.05 m over SC 146)
const WEAR := 0.012
const HW := 2.28           # 4.56 m deck width (OSM width=4.572 m / 15 ft)
const AREA := Rect2(5152.0, 1460.0, 60.0, 80.0)

const SITE := {
	"name": "WoodruffDeck", "area": AREA,
	"center": CENTER, "axis": AXIS,
	"truss": LENGTH, "before": 0, "after": 0, "panels": 16,
	"top": TOP, "grade": Vector2.ZERO, "hw": HW,
}

# Surveyed vertices of trail[65] immediately NW and SE of Woodruff Road.
const NW_ANCHOR := Vector2(5122.8, 1408.0)
const OLD_NW := Vector2(5173.6, 1489.2)
const OLD_SE := Vector2(5195.8, 1519.8)
const SE_PTS := [
	Vector2(5195.8, 1519.8),
	Vector2(5217.4, 1547.8),
	Vector2(5234.1, 1567.2),
	Vector2(5251.4, 1586.2),
	Vector2(5277.4, 1612.5),
]

static func surveyed(line: PackedVector2Array) -> bool:
	for i in range(1, line.size() - 1):
		if line[i].is_equal_approx(OLD_NW) and line[i + 1].is_equal_approx(OLD_SE) \
				and line[i - 1].is_equal_approx(NW_ANCHOR):
			return true
	return false

# Replace the vertex inside the NW girder span with the exact deck bearings
# (A and B) so the draped trail ribbon and shoulders split cleanly at both ends.
static func split(line: PackedVector2Array) -> void:
	for i in range(1, line.size() - 1):
		if line[i].is_equal_approx(OLD_NW) and line[i + 1].is_equal_approx(OLD_SE) \
				and line[i - 1].is_equal_approx(NW_ANCHOR):
			line.remove_at(i)
			line.insert(i, CENTER - AXIS * HALF)
			line.insert(i + 1, CENTER + AXIS * HALF)
			return

static func above_road(p: Vector2) -> bool:
	if not AREA.has_point(p): return false
	var d := p - CENTER
	return absf(d.dot(AXIS)) < HALF and absf(d.cross(AXIS)) <= 3.0

# One vegetation exclusion follows the two wing walls and the narrow
# girder between them. Keep the sidewalk under the span open.
static func footprint() -> PackedVector2Array:
	var ring := PackedVector2Array()
	var along := AXIS
	for _end in 2:
		var across := along.orthogonal()
		var shoulder := CENTER + along * (HALF - 6.5)
		var toe := CENTER + along * (HALF + 1.5)
		ring.append(shoulder - across * 2.4)
		ring.append(shoulder - across * 6.4)
		ring.append(toe - across * 6.4)
		ring.append(toe + across * 6.4)
		ring.append(shoulder + across * 6.4)
		ring.append(shoulder + across * 2.4)
		along = -along
	return ring


static func _interp_profile(s: float, stations: PackedFloat32Array, heights: PackedFloat32Array) -> float:
	if s <= stations[0]: return heights[0]
	var last := stations.size() - 1
	if s >= stations[last]: return heights[last]
	for k in last:
		if s <= stations[k + 1]:
			var t := (s - stations[k]) / (stations[k + 1] - stations[k])
			return lerpf(heights[k], heights[k + 1], t)
	return heights[last]

# Grade the Woodruff Road underpass cut (removing the DEM abutment hump that
# gave a 19% bump on SC 146) and restore the NW/SE historic railroad embankments
# behind the concrete abutments, leaving Woodruff Road and both sidewalks clear.
static func grade(terrain) -> void:
	if not terrain.img: return
	var img: Image = terrain.img
	var origin: Vector2 = terrain.origin
	var px: float = terrain.px
	var rperp := Vector2(-ROAD_AXIS.y, ROAD_AXIS.x)
	var a_end := CENTER - AXIS * HALF
	var b_end := CENTER + AXIS * HALF

	var nw_poly := PackedVector2Array([a_end + AXIS * 6.0, a_end, NW_ANCHOR])
	var se_poly := PackedVector2Array([b_end - AXIS * 6.0, b_end])
	for pt: Vector2 in SE_PTS:
		se_poly.append(pt)
	var nw_cum := PackedFloat32Array([-6.0])
	for k in nw_poly.size() - 1:
		nw_cum.append(nw_cum[-1] + nw_poly[k].distance_to(nw_poly[k + 1]))
	var se_cum := PackedFloat32Array([-6.0])
	for k in se_poly.size() - 1:
		se_cum.append(se_cum[-1] + se_poly[k].distance_to(se_poly[k + 1]))

	var road_u := PackedFloat32Array([-45.0, -24.0, 0.0, 24.0, 45.0])
	var road_y := PackedFloat32Array([5.85, 4.95, 4.82, 4.60, 3.95])
	var land_y := TOP - 0.008
	var nw_s := PackedFloat32Array([-6.0, 0.0, 4.0, 90.0, 96.0])
	var nw_h := PackedFloat32Array([land_y, land_y, land_y, 8.20, 8.20])
	var se_s := PackedFloat32Array([-6.0, 0.0, 4.0, 92.0, 125.0])
	var se_h := PackedFloat32Array([land_y, land_y, land_y, 8.35, 8.63])

	var lo := Vector2i(((Vector2(5070.0, 1370.0) - origin) / px).floor())
	var hi := Vector2i(((Vector2(5310.0, 1650.0) - origin) / px).ceil())
	for j in range(maxi(0, lo.y), mini(img.get_height(), hi.y + 1)):
		for i in range(maxi(0, lo.x), mini(img.get_width(), hi.x + 1)):
			var p := origin + Vector2(i, j) * px
			var dp := p - CENTER
			var u := dp.dot(ROAD_AXIS)
			var v := dp.dot(rperp)
			var h: float = img.get_pixel(i, j).r

			# 1. Smooth SC 146 Woodruff Road underpass across 5 lanes + both sidewalks.
			var rw := (1.0 - smoothstep(12.2, 13.8, absf(v))) * (1.0 - smoothstep(26.0, 44.0, absf(u)))
			if rw > 0.0:
				h = lerpf(h, _interp_profile(u, road_u, road_y), rw)

			# 2. Restore NW & SE railbed embankments behind the abutments (|v| >= 13.8 m).
			var road_clear := smoothstep(13.8, 15.4, absf(v))
			if road_clear > 0.0:
				var is_nw := dp.dot(AXIS) < 0.0
				var poly: PackedVector2Array = nw_poly if is_nw else se_poly
				var cum: PackedFloat32Array = nw_cum if is_nw else se_cum
				var best_d := 1e9
				var best_s := 0.0
				for k in poly.size() - 1:
					var q := Geometry2D.get_closest_point_to_segment(p, poly[k], poly[k + 1])
					var dist := p.distance_to(q)
					if dist < best_d:
						best_d = dist
						best_s = cum[k] + poly[k].distance_to(q)
				if best_d < 9.2:
					var prof_s := nw_s if is_nw else se_s
					var prof_h := nw_h if is_nw else se_h
					var s_max := prof_s[prof_s.size() - 1]
					var w_lat := 1.0 - smoothstep(5.6, 9.2, best_d)
					var w_lon := smoothstep(-6.2, -4.6, best_s) * (1.0 - smoothstep(s_max - 14.0, s_max, best_s))
					var wt := w_lat * w_lon * road_clear
					if wt > 0.0:
						h = lerpf(h, _interp_profile(best_s, prof_s, prof_h), wt)

			img.set_pixel(i, j, Color(h, 0.0, 0.0))

# Build the historic green steel through plate-girder railroad bridge with
# vertical web stiffeners, underside floorbeams, cyclist railings, and flared
# concrete abutments/wing walls matching the 2024/2026 Greenville Pictometry.
static func build(b: Array, id: String, terrain) -> Node3D:
	var root := Node3D.new()
	root.name = id
	root.transform = b[0]
	var body := StaticBody3D.new()
	body.name = "WoodruffDeck"
	root.add_child(body)

	var concrete := SurfaceTool.new()
	var coping := SurfaceTool.new()
	var girder := SurfaceTool.new()
	var rail_steel := SurfaceTool.new()
	var iron := SurfaceTool.new()
	var asphalt := SurfaceTool.new()
	var paint_y := SurfaceTool.new()
	var paint_w := SurfaceTool.new()
	for st in [concrete, coping, girder, rail_steel, iron, asphalt, paint_y, paint_w]:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Full-length riding deck concrete slab + solid collider (local deck top at y = +0.20).
	Beams._beam(concrete, body, Vector3(-HALF, -0.08, 0.0), Vector3(HALF, -0.08, 0.0), HW * 2.0, 0.56)
	# Paved asphalt trail surface + yellow dashed centerline + white edge stripes.
	Beams._beam(asphalt, body, Vector3(-HALF, 0.191, 0.0), Vector3(HALF, 0.191, 0.0), HW * 2.0 - 0.44, 0.03, false)
	var x_dash := -HALF + 2.0
	while x_dash + 3.048 < HALF - 1.0:
		Beams._beam(paint_y, body, Vector3(x_dash, 0.208, 0.0), Vector3(x_dash + 3.048, 0.208, 0.0), 0.10, 0.006, false)
		x_dash += 10.0
	for side: float in [-1.0, 1.0]:
		Beams._beam(paint_w, body, Vector3(-HALF, 0.207, side * 1.88), Vector3(HALF, 0.207, side * 1.88), 0.09, 0.005, false)

	# Transverse steel floorbeams underneath the plate-girder span.
	var bays := 16
	var bay_len := (GIRDER_HALF * 2.0) / float(bays)
	for k in bays + 1:
		var x := -GIRDER_HALF + float(k) * bay_len
		Beams._beam(iron, body, Vector3(x, -0.34, -HW - 0.04), Vector3(x, -0.34, HW + 0.04), 0.22, 0.24, false)

	# Historic green steel plate girders, flanges, web stiffeners, and safety rails.
	for side: float in [-1.0, 1.0]:
		var z_g := side * (HW - 0.02)
		# Continuous solid guardrail collider along the full 43 m deck.
		var guard := CollisionShape3D.new()
		guard.shape = BoxShape3D.new()
		guard.shape.size = Vector3(LENGTH, 1.45, 0.18)
		guard.position = Vector3(0.0, 0.925, side * (HW - 0.10))
		body.add_child(guard)

		# Steel plate girder web + wide top & bottom flanges across the 35.2 m span.
		Beams._beam(girder, body, Vector3(-GIRDER_HALF, 0.36, z_g), Vector3(GIRDER_HALF, 0.36, z_g), 0.14, 1.40, false)
		Beams._beam(girder, body, Vector3(-GIRDER_HALF - 0.12, 1.08, z_g), Vector3(GIRDER_HALF + 0.12, 1.08, z_g), 0.34, 0.10, false)
		Beams._beam(girder, body, Vector3(-GIRDER_HALF - 0.12, -0.36, z_g), Vector3(GIRDER_HALF + 0.12, -0.36, z_g), 0.34, 0.10, false)

		# Vertical web stiffeners + inner knee braces + upper cyclist railing posts.
		for k in bays + 1:
			var x := -GIRDER_HALF + float(k) * bay_len
			Beams._beam(girder, body, Vector3(x, -0.32, z_g + side * 0.11), Vector3(x, 1.04, z_g + side * 0.11), 0.09, 0.10, false)
			Beams._beam(girder, body, Vector3(x, -0.32, z_g - side * 0.10), Vector3(x, 1.04, z_g - side * 0.10), 0.09, 0.10, false)
			# Upper cyclist safety post above the top flange.
			Beams._beam(rail_steel, body, Vector3(x, 1.10, z_g), Vector3(x, 1.46, z_g), 0.075, 0.075, false)

		# Two horizontal cyclist safety rails above the steel plate girder.
		for y_r: float in [1.26, 1.45]:
			Beams._beam(rail_steel, body, Vector3(-GIRDER_HALF, y_r, z_g), Vector3(GIRDER_HALF, y_r, z_g), 0.07, 0.07, false)

		# Bearing pedestals under the girder ends on the concrete bridge seats.
		for end_s: float in [-1.0, 1.0]:
			var xb := end_s * (GIRDER_HALF - 0.9)
			Beams._beam(iron, body, Vector3(xb - 0.35, -0.50, z_g), Vector3(xb + 0.35, -0.50, z_g), 0.42, 0.22, false)

		# Approach curbs and matching green safety rails from girder ends to abutment exits.
		for end_s: float in [-1.0, 1.0]:
			var x0 := end_s * GIRDER_HALF
			var x1 := end_s * HALF
			var xa := minf(x0, x1)
			var xb := maxf(x0, x1)
			Beams._beam(coping, body, Vector3(xa, 0.38, z_g), Vector3(xb, 0.38, z_g), 0.24, 0.38, false)
			for y_r: float in [0.76, 1.02, 1.26, 1.45]:
				Beams._beam(rail_steel, body, Vector3(xa, y_r, z_g), Vector3(xb, y_r, z_g), 0.065, 0.065, false)
			for k in range(1, 3):
				var xp := lerpf(xa, xb, float(k) / 2.0)
				Beams._beam(rail_steel, body, Vector3(xp, 0.56, z_g), Vector3(xp, 1.46, z_g), 0.075, 0.075, false)

	# Concrete abutments (breast wall, bridge seat, and flared wing walls) at both ends.
	for end_s: float in [-1.0, 1.0]:
		var p_seat: Vector3 = root.transform * Vector3(end_s * 15.8, 0.0, 0.0)
		var foot_y: float = minf(terrain.height(p_seat.x, p_seat.z) - root.position.y - 1.2, -6.8)
		# Main concrete breast wall under the girder bearings (x = 15.2..17.6 m, clearing sidewalks).
		var x_face := end_s * 15.3
		var x_back := end_s * 17.8
		var xm := (x_face + x_back) * 0.5
		var wall_h := -0.58 - foot_y
		Beams._beam(concrete, body, Vector3(xm, foot_y, -2.75), Vector3(xm, foot_y, 2.75), absf(x_back - x_face), 0.1, false)
		Beams._beam(concrete, body, Vector3(xm, foot_y + wall_h * 0.5, -2.75), Vector3(xm, foot_y + wall_h * 0.5, 2.75), absf(x_back - x_face), wall_h)
		# Bridge seat coping ledge.
		Beams._beam(coping, body, Vector3(xm, -0.54, -2.90), Vector3(xm, -0.54, 2.90), absf(x_back - x_face) + 0.24, 0.22, false)
		# Backwall behind girder ends supporting the approach slab to x = +/-HALF.
		var x_bw_a := end_s * 17.6
		var x_bw_b := end_s * HALF
		var bw_h := -0.25 - foot_y
		Beams._beam(concrete, body, Vector3((x_bw_a + x_bw_b) * 0.5, foot_y + bw_h * 0.5, -2.50),
			Vector3((x_bw_a + x_bw_b) * 0.5, foot_y + bw_h * 0.5, 2.50), absf(x_bw_b - x_bw_a), bw_h, false)

		# Flared concrete wing walls retaining the railbed embankment on all four corners.
		for side: float in [-1.0, 1.0]:
			var w0 := Vector2(end_s * 16.0, side * 2.55)
			var w1 := Vector2(end_s * 21.4, side * 6.05)
			var steps := 4
			for k in steps:
				var q0 := w0.lerp(w1, float(k) / steps)
				var q1 := w0.lerp(w1, float(k + 1) / steps)
				var top_y := lerpf(0.26, -1.65, (float(k) + 0.5) / steps)
				var seg_h := top_y - foot_y
				Beams._beam(concrete, body,
					Vector3(q0.x, foot_y + seg_h * 0.5, q0.y),
					Vector3(q1.x, foot_y + seg_h * 0.5, q1.y),
					0.55, seg_h, false)
				Beams._beam(coping, body,
					Vector3(q0.x, top_y + 0.08, q0.y),
					Vector3(q1.x, top_y + 0.08, q1.y),
					0.68, 0.16, false)

	for part in [
		[paint_y, "PaintYellow", Color("ecb82b"), 0.85, 0.0],
		[paint_w, "PaintWhite", Color("ebe8df"), 0.85, 0.0],
		[concrete, "Concrete", Color("b8b3a6"), 0.90, 0.0],
		[coping, "Coping", Color("cac4b7"), 0.88, 0.0],
		[girder, "PlateGirder", Color("3a5b44"), 0.72, 0.25],
		[rail_steel, "RailSteel", Color("486952"), 0.72, 0.20],
		[iron, "UnderIron", Color("2d3b32"), 0.78, 0.30],
		[asphalt, "Asphalt", Color("636261"), 0.90, 0.0],
	]:
		var node := MeshInstance3D.new()
		node.name = part[1]
		node.mesh = part[0].commit()
		var mat := StandardMaterial3D.new()
		mat.albedo_color = part[2]
		mat.roughness = part[3]
		mat.metallic = part[4]
		node.material_override = mat
		root.add_child(node)
	return root
