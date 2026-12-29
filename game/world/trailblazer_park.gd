extends RefCounted
## Trailblazer Park (235 Trailblazer Drive, Travelers Rest, SC).
## Travelers Rest's signature trailside community park just off the Prisma Health
## Swamp Rabbit Trail, featuring:
##   1. Open-air Amphitheater Stage with twin cantilevered tensioned sail-fabric
##      canopies on three stacked-fieldstone piers & black-steel V-masts, bowed
##      stone-faced concrete stage deck, flanking stairs, backstage wing walls,
##      curved concrete apron, 7 concentric terraced seating arcs, upper rim
##      promenade with sound/overlook pad, park benches, and 4 event floodlights.
##   2. Covered Travelers Rest Farmers Market Pavilion (way/289464712): 26.6 m x
##      9.9 m open-air steel & stacked-stone pavilion with signature raised
##      clerestory monitor dark-green standing-seam metal roof, warm Edison string
##      lights, timber vendor tables, and iconic hexagonal navy gable crest signs.
##   3. Civic Restroom & Water Pavilion (way/289464713): stacked-stone lower walls,
##      warm horizontal siding, transom louvers, and matching standing-seam gable.
##   4. Stacked-Stone Trailblazer Park Entry Monument Wall & Cyclist Bike Racks.
##
## Primary sources:
## - Greenville County GIS 2024 Orthophoto (ORTHO2024MDS; outside City of Greenville
##   2026 Pictometry municipal mask)
## - Arbor Land Design Trailblazer Park portfolio photography (trailblazer-1..5.jpg)
## - City of Travelers Rest official amphitheater & market photography
## - OSM footprints ways 289464711 (Amphitheatre), 289464712 (Farmers Market),
##   and 289464713 (Restrooms)
##
## World-aligned local frame anchored at Amphitheater stage center (-3742.6, -12104.8):
##   Local +X = East, Local +Y = Up, Local +Z = South (stage faces due North -Z).
##
## One joined opaque SurfaceTool mesh using court_square.gdshader plus
## distance-culled Label3D civic signage and solid StaticBody3D collision.

const SHADER = preload("res://world/court_square.gdshader")
const FONTS = preload("res://ui/ui_fonts.gd")

const ORIGIN := Vector2(-3742.6, -12104.8) # Amphitheater stage center (world X, Z)
const ARC_CENTER := Vector2(0.0, 3.6)      # Center of concentric amphitheater seating arcs

# Sub-structure centers in local XZ relative to ORIGIN (exact OSM centroids)
const MKT_POS := Vector2(-54.18, -71.25)   # way/289464712 Farmers Market (-3796.78, -12176.05)
const MKT_X := Vector2(0.9019, -0.4320)    # ENE across pavilion width (9.93 m)
const MKT_Z := Vector2(0.4320, 0.9019)     # SSE along pavilion length (26.65 m)

const RST_POS := Vector2(-30.11, -38.10)   # way/289464713 Restrooms (-3772.71, -12142.90)
const RST_X := Vector2(0.8943, -0.4474)    # ENE across restroom width (9.98 m)
const RST_Z := Vector2(0.4474, 0.8943)     # SSE along restroom depth (7.70 m)

const MON_POS := Vector2(-35.5, -106.4)    # North Lawn arrival monument wall (-3778.1, -12211.2)
const MON_X := Vector2(0.8943, -0.4474)    # Aligned along Trailblazer Drive frontage
const MON_Z := Vector2(0.4474, 0.8943)     # +Z toward Great Lawn, -Z toward Trailblazer Dr

const ARCH_RANGE := 850.0
const SIGN_FAR := 320.0
const SIGN_NEAR := 180.0

# court_square.gdshader finish IDs (UV2.x = finish / 16.0)
const F_MATTE := 0.0
const F_STONE := 3.0
const F_WIN := 4.0
const F_LAMP := 6.0
const F_METAL := 8.0

# Replaced OSM centroids (defensive guard if future data adds boxes here)
const REPLACED_CENTERS := [
	Vector2(-3744.4, -12116.9), # way/289464711 Amphitheatre
	Vector2(-3798.1, -12177.5), # way/289464712 Farmers Market
	Vector2(-3772.2, -12144.0), # way/289464713 Restrooms
]

# Verified Trailblazer Park architectural palette (sRGB; court_square.gdshader squares to linear)
const STONE_WARM := Color("b49b7c")
const STONE_DARK := Color("947d62")
const CONCRETE := Color("d7d3c9")
const CONCRETE_CAP := Color("e4e0d5")
const CONCRETE_DARK := Color("a8a49b")
const STEEL_BLACK := Color("30363c")
const STEEL_MID := Color("49525a")
const ROOF_GREEN := Color("2e5240")
const ROOF_GREEN_RIB := Color("234031")
const SOFFIT_LIGHT := Color("bcc2c6")
const SAIL_TOP := Color("e0d4be")
const SAIL_UNDER := Color("c6b8a0")
const CEDAR_WOOD := Color("b67a47")
const CEDAR_DARK := Color("885730")
const SIDING_WARM := Color("9f866b")
const LAWN_GREEN := Color("599147")
const LAWN_STRIPE := Color("639d50")
const NAVY_SIGN := Color("273b68")
const SIGN_WHITE := Color("f2efe6")
const GLASS_TINT := Color("8ca3b2")
const LAMP_WARM := Color("ffe39e")
const BRONZE_LETTER := Color("2d241c")

static var _mat: ShaderMaterial


static func _material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = SHADER
	return _mat


static func _world_xz(local_x: float, local_z: float) -> Vector2:
	return Vector2(ORIGIN.x + local_x, ORIGIN.y + local_z)


static func _basis_2d(ax: Vector2, az: Vector2) -> Basis:
	return Basis(Vector3(ax.x, 0.0, ax.y), Vector3.UP, Vector3(az.x, 0.0, az.y))


static func _sub_rect_world(center: Vector2, ax: Vector2, az: Vector2, x0: float, x1: float, z0: float, z1: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for c: Vector2 in [Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1)]:
		var l := center + ax * c.x + az * c.y
		pts.append(_world_xz(l.x, l.y))
	return pts


static func owns_footprint(c: Vector2) -> bool:
	for p: Vector2 in REPLACED_CENTERS:
		if c.distance_squared_to(p) < 64.0:
			return true
	return false


## Four tight clearing polygons added to lm_keep: keeps procedural forest/park
## trees cleanly off the Amphitheater bowl & stage, Farmers Market Pavilion,
## Restroom Pavilion, and North Monument Wall while preserving scenic perimeter trees.
static func clearings() -> Array[PackedVector2Array]:
	# 1. Amphitheater stage, wing walls & curved terraced bowl
	var amphi := PackedVector2Array([
		_world_xz(-22.0, 14.0),
		_world_xz(22.0, 14.0),
		_world_xz(31.0, -16.0),
		_world_xz(22.0, -34.0),
		_world_xz(0.0, -39.5),
		_world_xz(-22.0, -34.0),
		_world_xz(-31.0, -16.0),
	])
	# 2. Covered Farmers Market Pavilion & bike-rack apron
	var market := _sub_rect_world(MKT_POS, MKT_X, MKT_Z, -7.2, 7.2, -16.2, 18.8)
	# 3. Civic Restroom & Water Pavilion
	var restroom := _sub_rect_world(RST_POS, RST_X, RST_Z, -7.0, 7.0, -6.0, 6.0)
	# 4. North Lawn Entry Monument Wall
	var monument := _sub_rect_world(MON_POS, MON_X, MON_Z, -6.8, 6.8, -2.5, 2.5)
	return [amphi, market, restroom, monument]


static func _base_y(w, local_x: float, local_z: float) -> float:
	return w.ground_y(_world_xz(local_x, local_z), false, false)


static func _stage_y_ref(w) -> float:
	return _base_y(w, 0.0, 0.0)


static func _solid(w, pose: Transform3D, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float) -> void:
	var shape := BoxShape3D.new()
	shape.size = Vector3(x1 - x0, y1 - y0, z1 - z0)
	var center := Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5)
	w._collide(shape, pose.translated_local(center))


static func reserve(w) -> void:
	var y_ref := _stage_y_ref(w)
	var root_pose := Transform3D(Basis.IDENTITY, Vector3(ORIGIN.x, y_ref, ORIGIN.y))

	# --- 1. Amphitheater Stage & Canopy ---
	var y_stage := 0.88
	# Walkable/rideable raised stage deck (main body + bowed front projection)
	_solid(w, root_pose, -10.8, 10.8, -1.0, y_stage, -5.4, 3.6)
	_solid(w, root_pose, -6.8, 6.8, -1.0, y_stage, -7.1, -5.3)
	# Three rear stacked-stone piers + steel masts
	for px: float in [-9.8, 0.0, 9.8]:
		_solid(w, root_pose, px - 0.62, px + 0.62, y_stage, y_stage + 6.3, 2.45, 3.65)
	# Overhead tensioned canopy roof clearance slab
	_solid(w, root_pose, -10.0, 10.0, y_stage + 3.4, y_stage + 5.7, -6.9, 2.8)
	# Twin backstage stacked-stone wing walls
	var w_west_xf := Transform3D(Basis(Vector3.UP, atan2(3.8, 6.6)), Vector3(-14.1, _base_y(w, -14.1, 10.3) - y_ref, 10.3))
	_solid(w, root_pose * w_west_xf, -3.9, 3.9, -0.8, 2.25, -0.35, 0.35)
	var w_east_xf := Transform3D(Basis(Vector3.UP, -atan2(3.8, 6.6)), Vector3(14.1, _base_y(w, 14.1, 10.3) - y_ref, 10.3))
	_solid(w, root_pose * w_east_xf, -3.9, 3.9, -0.8, 2.25, -0.35, 0.35)
	# 4 tall event floodlight pole shafts
	for fp: Vector2 in [Vector2(-15.5, -16.8), Vector2(15.0, -16.8), Vector2(-9.5, -39.5), Vector2(7.8, -39.5)]:
		var fy := _base_y(w, fp.x, fp.y) - y_ref
		_solid(w, root_pose, fp.x - 0.22, fp.x + 0.22, fy - 0.5, fy + 8.6, fp.y - 0.22, fp.y + 0.22)
	# Upper rim sound/overlook low retaining wall
	var oy := _base_y(w, 0.0, -29.8) - y_ref
	_solid(w, root_pose, -3.2, 3.2, oy - 0.5, oy + 0.58, -30.5, -29.1)

	# --- 2. Travelers Rest Farmers Market Pavilion (open-air center stays 100% rideable!) ---
	var y_mkt := _base_y(w, MKT_POS.x, MKT_POS.y) - y_ref
	var mkt_pose := root_pose * Transform3D(_basis_2d(MKT_X, MKT_Z), Vector3(MKT_POS.x, y_mkt, MKT_POS.y))
	# 10 stacked-stone piers & structural steel columns (5 per side)
	for sx: float in [-4.55, 4.55]:
		for sz: float in [-12.6, -6.3, 0.0, 6.3, 12.6]:
			_solid(w, mkt_pose, sx - 0.52, sx + 0.52, -0.5, 3.25, sz - 0.52, sz + 0.52)
	# Overhead lower side eaves & elevated clerestory monitor roof slabs
	_solid(w, mkt_pose, -5.65, -2.35, 3.15, 3.95, -13.9, 13.9)
	_solid(w, mkt_pose, 2.35, 5.65, 3.15, 3.95, -13.9, 13.9)
	_solid(w, mkt_pose, -2.95, 2.95, 4.55, 5.75, -13.9, 13.9)
	# 4 flanking market vendor tables (central 5.5 m promenade remains wide open!)
	for tx: float in [-3.45, 3.45]:
		for tz: float in [-9.4, 9.4]:
			_solid(w, mkt_pose, tx - 0.48, tx + 0.48, 0.0, 0.84, tz - 1.35, tz + 1.35)

	# --- 3. Civic Restroom & Water Pavilion ---
	var y_rst := _base_y(w, RST_POS.x, RST_POS.y) - y_ref
	var rst_pose := root_pose * Transform3D(_basis_2d(RST_X, RST_Z), Vector3(RST_POS.x, y_rst, RST_POS.y))
	_solid(w, rst_pose, -5.0, 5.0, -0.8, 4.7, -3.85, 3.85)

	# --- 4. North Lawn Entry Monument Wall ---
	var y_mon := _base_y(w, MON_POS.x, MON_POS.y) - y_ref
	var mon_pose := root_pose * Transform3D(_basis_2d(MON_X, MON_Z), Vector3(MON_POS.x, y_mon, MON_POS.y))
	_solid(w, mon_pose, -5.2, 5.2, -0.6, 1.55, -0.4, 0.4)
	_solid(w, mon_pose, -5.6, -4.4, -0.6, 2.0, -0.55, 0.55)


static func build(w) -> Node3D:
	var y_ref := _stage_y_ref(w)
	var root := Node3D.new()
	root.name = "TrailblazerPark"
	root.transform = Transform3D(Basis.IDENTITY, Vector3(ORIGIN.x, y_ref, ORIGIN.y))
	w.add_child(root)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	_build_amphitheater_stage(st, w, y_ref)
	_build_amphitheater_bowl(st, w, y_ref)
	_build_farmers_market(st, w, y_ref)
	_build_restroom_pavilion(st, w, y_ref)
	_build_monument_and_bike_racks(st, w, y_ref)

	var mi := MeshInstance3D.new()
	mi.name = "TrailblazerPark_mesh"
	mi.mesh = st.commit()
	mi.material_override = _material()
	mi.visibility_range_end = ARCH_RANGE
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(mi)

	_build_signs(root, w, y_ref)
	return root


## 1. Amphitheater Stage Deck, Curved Apron, 3 Stone Piers, Twin Cantilevered
##    Tensioned Shade-Sail Canopies, Side Stairs & Backstage Stone Wing Walls.
static func _build_amphitheater_stage(st: SurfaceTool, w, y_ref: float) -> void:
	var y_stage := 0.88
	var y_apron := 0.22
	var y_skirt := -1.10

	# --- A. Raised Stage Platform (straight flanks + graceful bowed center front) ---
	# Main rectangular rear half (z = -5.4 .. +3.6)
	_box(st, -10.8, 10.8, y_skirt, y_stage - 0.10, -5.4, 3.6, STONE_WARM, F_STONE, 0.15)
	# Overhanging cast-concrete stage deck slab & coping
	_box(st, -10.92, 10.92, y_stage - 0.10, y_stage, -5.45, 3.70, CONCRETE, F_STONE, 0.05)

	# Bowed curved front projection (x = -7.0 .. +7.0, 10 smooth segments)
	var segs := 10
	for i in segs:
		var t0 := float(i) / float(segs)
		var t1 := float(i + 1) / float(segs)
		var x0 := lerpf(-7.0, 7.0, t0)
		var x1 := lerpf(-7.0, 7.0, t1)
		var z0 := -5.4 - 1.9 * cos(PI * (t0 - 0.5))
		var z1 := -5.4 - 1.9 * cos(PI * (t1 - 0.5))
		# Top concrete bow slice (anchored slightly inside deck at -5.35 so end segments stay non-degenerate)
		_emit_quad(st, Vector3(x0, y_stage, -5.35), Vector3(x1, y_stage, -5.35),
			Vector3(x1, y_stage, z1), Vector3(x0, y_stage, z0), Vector3.UP, CONCRETE, F_STONE, 0.08)
		# Stacked-stone curved front face + overhanging bullnose concrete coping
		var fn := Vector3(z1 - z0, 0.0, -(x1 - x0)).normalized()
		_emit_quad(st, Vector3(x1, y_stage - 0.10, z1), Vector3(x0, y_stage - 0.10, z0),
			Vector3(x0, y_skirt, z0), Vector3(x1, y_skirt, z1), fn, STONE_WARM, F_STONE, 0.22)
		var z0c := z0 - 0.08
		var z1c := z1 - 0.08
		_emit_quad(st, Vector3(x1, y_stage, z1c), Vector3(x0, y_stage, z0c),
			Vector3(x0, y_stage - 0.10, z0c), Vector3(x1, y_stage - 0.10, z1c), fn, CONCRETE_CAP, F_STONE, 0.04)

	# Front recessed stainless power outlet panels along stone riser (Arbor ref 1)
	for ox: float in [-8.6, -3.4, 3.4, 8.6]:
		var oz := -5.44 if absf(ox) > 7.0 else (-5.44 - 1.9 * cos(PI * (ox / 14.0)))
		_box(st, ox - 0.22, ox + 0.22, y_apron + 0.18, y_apron + 0.44, oz - 0.04, oz + 0.06, STEEL_MID, F_METAL, 0.0)

	# --- B. Curved Lower Concrete Apron hugging stage front ---
	var ap_segs := 12
	var r_in := 10.6
	var r_out := 13.6
	for i in ap_segs:
		var a0 := deg_to_rad(lerpf(-50.0, 50.0, float(i) / float(ap_segs)))
		var a1 := deg_to_rad(lerpf(-50.0, 50.0, float(i + 1) / float(ap_segs)))
		var p0i := Vector2(sin(a0) * r_in, ARC_CENTER.y - cos(a0) * r_in)
		var p1i := Vector2(sin(a1) * r_in, ARC_CENTER.y - cos(a1) * r_in)
		var p0o := Vector2(sin(a0) * r_out, ARC_CENTER.y - cos(a0) * r_out)
		var p1o := Vector2(sin(a1) * r_out, ARC_CENTER.y - cos(a1) * r_out)
		_emit_quad(st, Vector3(p0i.x, y_apron, p0i.y), Vector3(p1i.x, y_apron, p1i.y),
			Vector3(p1o.x, y_apron, p1o.y), Vector3(p0o.x, y_apron, p0o.y), Vector3.UP, CONCRETE, F_STONE, 0.1)
		var fn := Vector3(sin((a0 + a1) * 0.5), 0.0, -cos((a0 + a1) * 0.5))
		_emit_quad(st, Vector3(p1o.x, y_apron, p1o.y), Vector3(p0o.x, y_apron, p0o.y),
			Vector3(p0o.x, y_apron - 0.55, p0o.y), Vector3(p1o.x, y_apron - 0.55, p1o.y), fn, CONCRETE_DARK, F_STONE, 0.1)

	# --- C. Flanking Concrete Side Staircases + Black Tubular Handrails ---
	for side: float in [-1.0, 1.0]:
		var sx_in := side * 10.8
		var sx_out := side * 12.7
		var x_lo := minf(sx_in, sx_out)
		var x_hi := maxf(sx_in, sx_out)
		# Landing pad at foot of stairs
		_box(st, x_lo - 0.2, x_hi + 0.2, y_skirt, y_apron, -5.6, -0.8, CONCRETE, F_STONE, 0.06)
		# 4 ascending concrete steps toward rear landing
		for s in 4:
			var t := float(s + 1) / 4.0
			var sy := lerpf(y_apron, y_stage, t)
			var sz0 := lerpf(-4.8, -2.0, float(s) / 4.0)
			var sz1 := lerpf(-4.8, -2.0, t)
			_box(st, x_lo, x_hi, y_apron - 0.1, sy, sz0, sz1, CONCRETE, F_STONE, 0.08)
		# Upper stage side landing
		_box(st, x_lo, x_hi, y_apron - 0.1, y_stage, -2.0, -0.9, CONCRETE, F_STONE, 0.05)
		# Twin black-steel handrails flanking each staircase
		for rx: float in [x_lo + 0.12, x_hi - 0.12]:
			_beam(st, Vector3(rx, y_apron + 0.92, -4.85), Vector3(rx, y_stage + 0.92, -1.95), 0.055, STEEL_BLACK, F_METAL)
			_box(st, rx - 0.03, rx + 0.03, y_apron, y_apron + 0.94, -4.88, -4.82, STEEL_BLACK, F_METAL, 0.0)
			_box(st, rx - 0.03, rx + 0.03, y_stage, y_stage + 0.94, -1.98, -1.92, STEEL_BLACK, F_METAL, 0.0)

	# --- D. Three Stacked-Fieldstone Rear Piers + Black-Steel Cantilevered V-Masts ---
	var pier_top := y_stage + 2.32
	var mast_top := y_stage + 6.25
	var front_z := -6.85
	var rear_z := 2.95
	var front_y := y_stage + 5.25
	var rear_y := pier_top + 0.42
	for px: float in [-9.8, 0.0, 9.8]:
		# Stacked mountain-stone pier shaft + cast-concrete overhanging cap
		_box(st, px - 0.56, px + 0.56, y_stage - 0.1, pier_top, rear_z - 0.56, rear_z + 0.56, STONE_WARM, F_STONE, 0.3)
		_box(st, px - 0.66, px + 0.66, pier_top, pier_top + 0.14, rear_z - 0.66, rear_z + 0.66, CONCRETE_CAP, F_STONE, 0.05)
		# Heavy black-steel vertical rear mast rising from pier cap
		_box(st, px - 0.14, px + 0.14, pier_top + 0.12, mast_top, rear_z - 0.14, rear_z + 0.14, STEEL_BLACK, F_METAL, 0.0)
		# Forward-cantilevered lower structural steel boom sloping upward toward audience
		_beam(st, Vector3(px, rear_y, rear_z), Vector3(px, front_y, front_z), 0.24, STEEL_BLACK, F_METAL)
		# Upper diagonal tension stay from mast peak down to forward boom tip
		_beam(st, Vector3(px, mast_top - 0.18, rear_z), Vector3(px, front_y + 0.06, front_z), 0.13, STEEL_BLACK, F_METAL)
		# Mid-span steel web strut stiffening the cantilevered wing
		_beam(st, Vector3(px, lerpf(rear_y, front_y, 0.45), lerpf(rear_z, front_z, 0.45)),
			Vector3(px, mast_top - 1.35, rear_z), 0.11, STEEL_BLACK, F_METAL)

	# Longitudinal cross-stage steel headers (rear, mid, and high forward beam)
	_beam(st, Vector3(-9.85, rear_y, rear_z - 0.25), Vector3(9.85, rear_y, rear_z - 0.25), 0.16, STEEL_BLACK, F_METAL)
	_beam(st, Vector3(-9.85, lerpf(rear_y, front_y, 0.52), lerpf(rear_z, front_z, 0.52)),
		Vector3(9.85, lerpf(rear_y, front_y, 0.52), lerpf(rear_z, front_z, 0.52)), 0.16, STEEL_BLACK, F_METAL)
	_beam(st, Vector3(-9.85, front_y, front_z), Vector3(9.85, front_y, front_z), 0.20, STEEL_BLACK, F_METAL)

	# 6 warm stage wash floodlights mounted beneath the front header beam
	for lx: float in [-7.8, -4.6, -1.6, 1.6, 4.6, 7.8]:
		_box(st, lx - 0.16, lx + 0.16, front_y - 0.26, front_y - 0.08, front_z + 0.06, front_z + 0.24, LAMP_WARM, F_LAMP, 0.0)

	# --- E. Twin Tensioned Catenary / Hypar Shade-Sail Canopy Bays ---
	# 6x4 double-sided curved membrane grid per bay (smooth hyperbolic sweep!)
	var nu := 6
	var nv := 4
	for bay in 2:
		var bx0 := -9.65 if bay == 0 else 0.15
		var bx1 := -0.15 if bay == 0 else 9.65
		for iu in nu:
			var u0 := float(iu) / float(nu)
			var u1 := float(iu + 1) / float(nu)
			for iv in nv:
				var v0 := float(iv) / float(nv)
				var v1 := float(iv + 1) / float(nv)
				var p00 := _sail_pt(bx0, bx1, rear_z - 0.25, front_z + 0.08, rear_y + 0.18, front_y + 0.14, u0, v0)
				var p10 := _sail_pt(bx0, bx1, rear_z - 0.25, front_z + 0.08, rear_y + 0.18, front_y + 0.14, u1, v0)
				var p11 := _sail_pt(bx0, bx1, rear_z - 0.25, front_z + 0.08, rear_y + 0.18, front_y + 0.14, u1, v1)
				var p01 := _sail_pt(bx0, bx1, rear_z - 0.25, front_z + 0.08, rear_y + 0.18, front_y + 0.14, u0, v1)
				var n_top := (p10 - p00).cross(p01 - p00).normalized()
				if n_top.y < 0.0:
					n_top = -n_top
				_emit_quad(st, p00, p10, p11, p01, n_top, SAIL_TOP, F_MATTE, 0.0)
				var off := Vector3(0.0, -0.04, 0.0)
				_emit_quad(st, p01 + off, p11 + off, p10 + off, p00 + off, -n_top, SAIL_UNDER, F_MATTE, 0.0)

	# --- F. Twin Backstage Stacked-Stone Wing Walls (framing rear corners, Arbor ref 1) ---
	var w_west_xf := Transform3D(Basis(Vector3.UP, atan2(3.8, 6.6)), Vector3(-14.1, _base_y(w, -14.1, 10.3) - y_ref, 10.3))
	_xform_box(st, w_west_xf, -3.85, 3.85, -0.7, 2.05, -0.28, 0.28, STONE_WARM, F_STONE, 0.25)
	_xform_box(st, w_west_xf, -3.95, 3.95, 2.05, 2.20, -0.35, 0.35, CONCRETE_CAP, F_STONE, 0.05)

	var w_east_xf := Transform3D(Basis(Vector3.UP, -atan2(3.8, 6.6)), Vector3(14.1, _base_y(w, 14.1, 10.3) - y_ref, 10.3))
	_xform_box(st, w_east_xf, -3.85, 3.85, -0.7, 2.05, -0.28, 0.28, STONE_WARM, F_STONE, 0.25)
	_xform_box(st, w_east_xf, -3.95, 3.95, 2.05, 2.20, -0.35, 0.35, CONCRETE_CAP, F_STONE, 0.05)


static func _sail_pt(x0: float, x1: float, z_rear: float, z_front: float, y_rear: float, y_front: float, u: float, v: float) -> Vector3:
	var x := lerpf(x0, x1, u)
	# Subtle inward catenary scalloped curve along the exposed front & rear edges
	var edge_pull := 0.28 * 4.0 * u * (1.0 - u)
	var z := lerpf(z_rear - edge_pull, z_front + edge_pull, v)
	# Graceful upward sweep from rear to front + soft double-curved sail sag in center
	var arch_u := 4.0 * u * (1.0 - u)
	var sag_v := 4.0 * v * (1.0 - v)
	var y := lerpf(y_rear, y_front, v) - 0.36 * arch_u - 0.14 * sag_v + 0.16 * (1.0 - arch_u) * (1.0 - sag_v)
	return Vector3(x, y, z)


## 2. Concentric Curved Amphitheater Seating Terraces, Upper Rim Promenade,
##    Overlook/Sound Pad, Park Benches & 4 Tall Event Floodlight Poles.
static func _build_amphitheater_bowl(st: SurfaceTool, w, y_ref: float) -> void:
	# 7 concentric curved pale-concrete terrace curbs + lush emerald lawn tiers
	# Radii verified directly against the 2024 orthophoto (verify_footprints.png)
	var radii := [15.8, 18.0, 20.2, 22.4, 24.6, 26.8, 29.0]
	var arc_segs := 12
	var half_deg := 53.0
	for r_idx in radii.size():
		var r_curb: float = radii[r_idx]
		var r_back: float = r_curb + 0.40
		var r_grass: float = r_curb + 2.18
		var lawn_col := LAWN_GREEN if (r_idx % 2 == 0) else LAWN_STRIPE
		for i in arc_segs:
			var a0 := deg_to_rad(lerpf(-half_deg, half_deg, float(i) / float(arc_segs)))
			var a1 := deg_to_rad(lerpf(-half_deg, half_deg, float(i + 1) / float(arc_segs)))
			var c0 := Vector2(sin(a0) * r_curb, ARC_CENTER.y - cos(a0) * r_curb)
			var c1 := Vector2(sin(a1) * r_curb, ARC_CENTER.y - cos(a1) * r_curb)
			var b0 := Vector2(sin(a0) * r_back, ARC_CENTER.y - cos(a0) * r_back)
			var b1 := Vector2(sin(a1) * r_back, ARC_CENTER.y - cos(a1) * r_back)
			var g0 := Vector2(sin(a0) * r_grass, ARC_CENTER.y - cos(a0) * r_grass)
			var g1 := Vector2(sin(a1) * r_grass, ARC_CENTER.y - cos(a1) * r_grass)

			# Ground each arc segment directly on the real terrain DEM slope!
			var y0 := _base_y(w, c0.x, c0.y) - y_ref + 0.14
			var y1 := _base_y(w, c1.x, c1.y) - y_ref + 0.14
			var yg0 := _base_y(w, g0.x, g0.y) - y_ref + 0.08
			var yg1 := _base_y(w, g1.x, g1.y) - y_ref + 0.08

			# Crisp pale-concrete terrace curb top + vertical front riser into ground
			_emit_quad(st, Vector3(b0.x, y0, b0.y), Vector3(b1.x, y1, b1.y),
				Vector3(c1.x, y1, c1.y), Vector3(c0.x, y0, c0.y), Vector3.UP, CONCRETE_CAP, F_STONE, 0.05)
			var fn := Vector3(-sin((a0 + a1) * 0.5), 0.0, cos((a0 + a1) * 0.5))
			_emit_quad(st, Vector3(c0.x, y0, c0.y), Vector3(c1.x, y1, c1.y),
				Vector3(c1.x, y1 - 0.52, c1.y), Vector3(c0.x, y0 - 0.52, c0.y), fn, CONCRETE_DARK, F_STONE, 0.1)
			# Lush terraced lawn bench strip behind each concrete curb
			if r_idx < radii.size() - 1:
				_emit_quad(st, Vector3(g0.x, yg0, g0.y), Vector3(g1.x, yg1, g1.y),
					Vector3(b1.x, y1 - 0.02, b1.y), Vector3(b0.x, y0 - 0.02, b0.y), Vector3.UP, lawn_col, F_MATTE, 0.0)

	# Curved upper rim concrete promenade walk (R = 31.0 .. 33.4 m)
	var p_segs := 14
	for i in p_segs:
		var a0 := deg_to_rad(lerpf(-58.0, 58.0, float(i) / float(p_segs)))
		var a1 := deg_to_rad(lerpf(-58.0, 58.0, float(i + 1) / float(p_segs)))
		var p0i := Vector2(sin(a0) * 31.0, ARC_CENTER.y - cos(a0) * 31.0)
		var p1i := Vector2(sin(a1) * 31.0, ARC_CENTER.y - cos(a1) * 31.0)
		var p0o := Vector2(sin(a0) * 33.4, ARC_CENTER.y - cos(a0) * 33.4)
		var p1o := Vector2(sin(a1) * 33.4, ARC_CENTER.y - cos(a1) * 33.4)
		var y0 := _base_y(w, (p0i.x + p0o.x) * 0.5, (p0i.y + p0o.y) * 0.5) - y_ref + 0.07
		var y1 := _base_y(w, (p1i.x + p1o.x) * 0.5, (p1i.y + p1o.y) * 0.5) - y_ref + 0.07
		_emit_quad(st, Vector3(p0o.x, y0, p0o.y), Vector3(p1o.x, y1, p1o.y),
			Vector3(p1i.x, y1, p1i.y), Vector3(p0i.x, y0, p0i.y), Vector3.UP, CONCRETE, F_STONE, 0.08)

	# Central upper-rim sound/tech overlook bench wall & pad at north rim center
	var oy := _base_y(w, 0.0, -29.8) - y_ref
	_box(st, -3.1, 3.1, oy - 0.5, oy + 0.48, -30.35, -29.35, STONE_WARM, F_STONE, 0.2)
	_box(st, -3.22, 3.22, oy + 0.48, oy + 0.58, -30.45, -29.25, CONCRETE_CAP, F_STONE, 0.04)

	# 4 Tall Black Event Floodlight Poles with twin crossbar LED luminaires (Arbor ref 2 & ortho)
	for fp: Vector2 in [Vector2(-15.5, -16.8), Vector2(15.0, -16.8), Vector2(-9.5, -39.5), Vector2(7.8, -39.5)]:
		var fy := _base_y(w, fp.x, fp.y) - y_ref
		_box(st, fp.x - 0.24, fp.x + 0.24, fy - 0.4, fy + 0.55, fp.y - 0.24, fp.y + 0.24, CONCRETE_DARK, F_STONE, 0.0)
		_box(st, fp.x - 0.10, fp.x + 0.10, fy + 0.55, fy + 8.45, fp.y - 0.10, fp.y + 0.10, STEEL_BLACK, F_METAL, 0.0)
		# Top luminaire crossbar + twin warm glowing floodlights
		_box(st, fp.x - 0.72, fp.x + 0.72, fy + 8.32, fy + 8.46, fp.y - 0.08, fp.y + 0.08, STEEL_BLACK, F_METAL, 0.0)
		for hx: float in [-0.46, 0.46]:
			_box(st, fp.x + hx - 0.18, fp.x + hx + 0.18, fy + 8.06, fy + 8.34, fp.y - 0.14, fp.y + 0.20, STEEL_MID, F_METAL, 0.0)
			_box(st, fp.x + hx - 0.15, fp.x + hx + 0.15, fy + 8.02, fy + 8.24, fp.y + 0.18, fp.y + 0.25, LAMP_WARM, F_LAMP, 0.0)

	# 4 Curved Promenade Park Benches flanking the upper amphitheater rim
	for deg: float in [-42.0, -20.0, 20.0, 42.0]:
		var a := deg_to_rad(deg)
		var bx := sin(a) * 32.2
		var bz := ARC_CENTER.y - cos(a) * 32.2
		var by := _base_y(w, bx, bz) - y_ref + 0.07
		var b_xf := Transform3D(Basis(Vector3.UP, -a), Vector3(bx, by, bz))
		_park_bench(st, b_xf)


static func _park_bench(st: SurfaceTool, xf: Transform3D) -> void:
	# Seat & backrest in warm cedar slats + black steel frame
	_xform_box(st, xf, -0.95, 0.95, 0.42, 0.49, -0.22, 0.22, CEDAR_WOOD, F_MATTE, 0.0)
	_xform_box(st, xf, -0.95, 0.95, 0.56, 0.88, -0.26, -0.19, CEDAR_DARK, F_MATTE, 0.0)
	for lx: float in [-0.78, 0.78]:
		_xform_box(st, xf, lx - 0.05, lx + 0.05, 0.0, 0.45, -0.22, 0.22, STEEL_BLACK, F_METAL, 0.0)


## 3. Travelers Rest Farmers Market Pavilion (way/289464712, Arbor ref 3 & 4).
##    Open-air heavy-steel & stacked-stone pavilion with signature raised
##    clerestory monitor dark-green standing-seam roof, warm Edison lights,
##    vendor tables, and hexagonal navy crest signs at both gable peaks.
static func _build_farmers_market(st: SurfaceTool, w, y_ref: float) -> void:
	var y_mkt := _base_y(w, MKT_POS.x, MKT_POS.y) - y_ref
	var xf := Transform3D(_basis_2d(MKT_X, MKT_Z), Vector3(MKT_POS.x, y_mkt, MKT_POS.y))

	# Smooth troweled light-grey concrete market slab + curb skirt
	_xform_box(st, xf, -5.45, 5.45, -0.65, 0.10, -14.15, 14.15, CONCRETE, F_STONE, 0.08)
	_xform_box(st, xf, -5.58, 5.58, -0.65, 0.06, -14.28, 14.28, CONCRETE_DARK, F_STONE, 0.15)

	# 10 Stacked-Fieldstone Piers + Black-Steel H-Columns (5 bents along length)
	var bents := [-12.6, -6.3, 0.0, 6.3, 12.6]
	var pier_h := 1.24
	var eave_y := 3.16
	var mid_y := 3.88
	var mon_eave_y := 4.66
	var ridge_y := 5.68

	for bz: float in bents:
		for sx: float in [-4.55, 4.55]:
			# Stacked mountain-stone pier base + overhanging concrete cap (Arbor ref 3!)
			_xform_box(st, xf, sx - 0.47, sx + 0.47, 0.08, pier_h, bz - 0.47, bz + 0.47, STONE_WARM, F_STONE, 0.35)
			_xform_box(st, xf, sx - 0.55, sx + 0.55, pier_h, pier_h + 0.12, bz - 0.55, bz + 0.55, CONCRETE_CAP, F_STONE, 0.05)
			# Dark structural steel H-column rising from stone pier to roof frame
			_xform_box(st, xf, sx - 0.12, sx + 0.12, pier_h + 0.10, eave_y + 0.25, bz - 0.12, bz + 0.12, STEEL_BLACK, F_METAL, 0.0)
		# Lower angled side-aisle steel rafters + horizontal center tie beam
		_xform_beam(st, xf, Vector3(-5.55, eave_y - 0.04, bz), Vector3(-2.35, mid_y, bz), 0.18, STEEL_BLACK, F_METAL)
		_xform_beam(st, xf, Vector3(5.55, eave_y - 0.04, bz), Vector3(2.35, mid_y, bz), 0.18, STEEL_BLACK, F_METAL)
		_xform_beam(st, xf, Vector3(-4.55, eave_y + 0.06, bz), Vector3(4.55, eave_y + 0.06, bz), 0.14, STEEL_BLACK, F_METAL)
		# Clerestory monitor vertical steel posts (open daylight monitor band!)
		for mx: float in [-2.42, 2.42]:
			_xform_box(st, xf, mx - 0.09, mx + 0.09, eave_y + 0.06, mon_eave_y + 0.08, bz - 0.09, bz + 0.09, STEEL_BLACK, F_METAL, 0.0)
		# Upper monitor gable rafters meeting at central ridge
		_xform_beam(st, xf, Vector3(-2.95, mon_eave_y - 0.04, bz), Vector3(0.0, ridge_y - 0.08, bz), 0.16, STEEL_BLACK, F_METAL)
		_xform_beam(st, xf, Vector3(2.95, mon_eave_y - 0.04, bz), Vector3(0.0, ridge_y - 0.08, bz), 0.16, STEEL_BLACK, F_METAL)

	# Longitudinal steel eave girders, monitor side girders & ridge purlin
	for sx: float in [-4.55, 4.55]:
		_xform_box(st, xf, sx - 0.11, sx + 0.11, eave_y - 0.04, eave_y + 0.20, -13.75, 13.75, STEEL_BLACK, F_METAL, 0.0)
	for mx: float in [-2.42, 2.42]:
		_xform_box(st, xf, mx - 0.09, mx + 0.09, mon_eave_y - 0.06, mon_eave_y + 0.14, -13.75, 13.75, STEEL_BLACK, F_METAL, 0.0)
	_xform_box(st, xf, -0.10, 0.10, ridge_y - 0.24, ridge_y - 0.04, -13.75, 13.75, STEEL_BLACK, F_METAL, 0.0)

	# --- Signature Two-Tier Clerestory Standing-Seam Metal Roof (dark forest green!) ---
	var z0 := -13.90
	var z1 := 13.90
	var th := 0.12
	# Lower flanking side-aisle shed slopes (west & east)
	_sloped_roof_plane(st, xf, -2.30, mid_y + 0.06, -5.65, eave_y - 0.06, z0, z1, th, ROOF_GREEN, SOFFIT_LIGHT)
	_sloped_roof_plane(st, xf, 2.30, mid_y + 0.06, 5.65, eave_y - 0.06, z0, z1, th, ROOF_GREEN, SOFFIT_LIGHT)
	# Elevated central gabled clerestory monitor slopes (west & east)
	_sloped_roof_plane(st, xf, 0.0, ridge_y, -2.98, mon_eave_y - 0.05, z0, z1, th, ROOF_GREEN, SOFFIT_LIGHT)
	_sloped_roof_plane(st, xf, 0.0, ridge_y, 2.98, mon_eave_y - 0.05, z0, z1, th, ROOF_GREEN, SOFFIT_LIGHT)
	# Crisp central ridge cap + dark fascia eaves + standing-seam ribs
	_xform_box(st, xf, -0.18, 0.18, ridge_y - 0.04, ridge_y + 0.08, z0 - 0.04, z1 + 0.04, ROOF_GREEN_RIB, F_METAL, 0.0)
	for sx: float in [-5.66, 5.66]:
		_xform_box(st, xf, sx - 0.05, sx + 0.05, eave_y - 0.22, eave_y - 0.02, z0, z1, STEEL_BLACK, F_METAL, 0.0)
	for bz: float in bents:
		_xform_beam(st, xf, Vector3(-5.60, eave_y - 0.02, bz), Vector3(-2.32, mid_y + 0.10, bz), 0.06, ROOF_GREEN_RIB, F_METAL)
		_xform_beam(st, xf, Vector3(5.60, eave_y - 0.02, bz), Vector3(2.32, mid_y + 0.10, bz), 0.06, ROOF_GREEN_RIB, F_METAL)
		_xform_beam(st, xf, Vector3(-2.95, mon_eave_y - 0.01, bz), Vector3(0.0, ridge_y + 0.04, bz), 0.06, ROOF_GREEN_RIB, F_METAL)
		_xform_beam(st, xf, Vector3(2.95, mon_eave_y - 0.01, bz), Vector3(0.0, ridge_y + 0.04, bz), 0.06, ROOF_GREEN_RIB, F_METAL)

	# Iconic Hexagonal Navy-Blue Crest Signs in both North & South clerestory gables (Arbor ref 3!)
	for sz: float in [-13.68, 13.68]:
		_hex_sign_board(st, xf, 0.0, 4.42, sz, 1.32, 1.05, 0.10)

	# Warm glowing Edison market string lights suspended under both interior bays
	for sx: float in [-3.15, 3.15]:
		for i in 7:
			var lz := lerpf(-11.4, 11.4, float(i) / 6.0)
			_xform_box(st, xf, sx - 0.06, sx + 0.06, eave_y - 0.24, eave_y - 0.08, lz - 0.06, lz + 0.06, LAMP_WARM, F_LAMP, 0.0)

	# 4 Timber Farmers Market Vendor Display Tables along outer bays (wide 5.5 m center stays clear!)
	for tx: float in [-3.45, 3.45]:
		for tz: float in [-9.4, 9.4]:
			_xform_box(st, xf, tx - 0.45, tx + 0.45, 0.74, 0.82, tz - 1.30, tz + 1.30, CEDAR_WOOD, F_MATTE, 0.0)
			for lz: float in [tz - 1.05, tz + 1.05]:
				_xform_box(st, xf, tx - 0.36, tx + 0.36, 0.10, 0.74, lz - 0.06, lz + 0.06, STEEL_BLACK, F_METAL, 0.0)


## Hexagonal dark-navy badge panel with crisp white perimeter border trim.
static func _hex_sign_board(st: SurfaceTool, xf: Transform3D, cx: float, cy: float, cz: float, hw: float, hh: float, thick: float) -> void:
	# Outer white trim octagon/hex silhouette + inner dark navy panel
	_xform_box(st, xf, cx - hw, cx + hw, cy - hh * 0.56, cy + hh * 0.56, cz - thick * 0.5, cz + thick * 0.5, SIGN_WHITE, F_MATTE, 0.0)
	_xform_box(st, xf, cx - hw * 0.62, cx + hw * 0.62, cy - hh, cy + hh, cz - thick * 0.48, cz + thick * 0.48, SIGN_WHITE, F_MATTE, 0.0)
	_xform_box(st, xf, cx - hw * 0.92, cx + hw * 0.92, cy - hh * 0.50, cy + hh * 0.50, cz - thick * 0.62, cz + thick * 0.62, NAVY_SIGN, F_MATTE, 0.0)
	_xform_box(st, xf, cx - hw * 0.56, cx + hw * 0.56, cy - hh * 0.90, cy + hh * 0.90, cz - thick * 0.60, cz + thick * 0.60, NAVY_SIGN, F_MATTE, 0.0)


## 4. Civic Restroom & Water Pavilion (way/289464713).
static func _build_restroom_pavilion(st: SurfaceTool, w, y_ref: float) -> void:
	var y_rst := _base_y(w, RST_POS.x, RST_POS.y) - y_ref
	var xf := Transform3D(_basis_2d(RST_X, RST_Z), Vector3(RST_POS.x, y_rst, RST_POS.y))

	# Concrete foundation apron & recessed drinking-water porch
	_xform_box(st, xf, -5.55, 5.55, -0.65, 0.10, -4.45, 4.45, CONCRETE, F_STONE, 0.08)

	# Stacked-fieldstone lower masonry wainscot + concrete sill band + warm plank upper walls
	_xform_box(st, xf, -4.85, 4.85, 0.08, 1.56, -3.72, 3.72, STONE_WARM, F_STONE, 0.30)
	_xform_box(st, xf, -4.95, 4.95, 1.56, 1.68, -3.82, 3.82, CONCRETE_CAP, F_STONE, 0.05)
	_xform_box(st, xf, -4.82, 4.82, 1.68, 3.12, -3.68, 3.68, SIDING_WARM, F_MATTE, 0.15)
	# Corner stacked-stone pilasters tying into the market & amphitheater masonry
	for cx: float in [-4.72, 4.72]:
		for cz: float in [-3.58, 3.58]:
			_xform_box(st, xf, cx - 0.32, cx + 0.32, 0.08, 3.12, cz - 0.32, cz + 0.32, STONE_DARK, F_STONE, 0.25)

	# Park-facing (+X) recessed restroom entry doors + warm wall sconce + water fountain
	for dz: float in [-1.55, 1.55]:
		_xform_box(st, xf, 4.78, 4.90, 0.10, 2.28, dz - 0.56, dz + 0.56, STEEL_BLACK, F_METAL, 0.0)
	_xform_box(st, xf, 4.82, 5.14, 0.80, 1.15, -0.35, 0.35, STEEL_MID, F_METAL, 0.0) # drinking water station
	_xform_box(st, xf, 4.84, 5.02, 2.48, 2.74, -0.14, 0.14, LAMP_WARM, F_LAMP, 0.0) # warm entry sconce

	# High clerestory transom louver windows on front (+Z) and back (-Z) facades
	for wx: float in [-2.4, 0.0, 2.4]:
		_xform_quad(st, xf, Vector3(wx - 0.72, 2.86, 3.71), Vector3(wx + 0.72, 2.86, 3.71),
			Vector3(wx + 0.72, 2.24, 3.71), Vector3(wx - 0.72, 2.24, 3.71), Vector3.BACK, GLASS_TINT, F_WIN, 0.35)
		_xform_quad(st, xf, Vector3(wx + 0.72, 2.86, -3.71), Vector3(wx - 0.72, 2.86, -3.71),
			Vector3(wx - 0.72, 2.24, -3.71), Vector3(wx + 0.72, 2.24, -3.71), Vector3.FORWARD, GLASS_TINT, F_WIN, 0.45)

	# Gable infill triangles on east (+X) & west (-X) ends
	var eave_y := 3.10
	var ridge_y := 4.68
	for side: float in [-1.0, 1.0]:
		var gx := side * 4.82
		var n := Vector3(side, 0.0, 0.0)
		var p_top := Vector3(gx, ridge_y - 0.08, 0.0)
		var p_a := Vector3(gx, eave_y, -3.68 if side > 0.0 else 3.68)
		var p_b := Vector3(gx, eave_y, 3.68 if side > 0.0 else -3.68)
		_xform_tri(st, xf, p_top, p_b, p_a, n, SIDING_WARM, F_MATTE, 0.1)

	# Matching dark forest-green standing-seam gabled roof (ridge along X)
	_sloped_roof_plane_z(st, xf, -5.65, 5.65, 0.0, ridge_y, 4.55, eave_y - 0.08, 0.14, ROOF_GREEN, SOFFIT_LIGHT)
	_sloped_roof_plane_z(st, xf, -5.65, 5.65, 0.0, ridge_y, -4.55, eave_y - 0.08, 0.14, ROOF_GREEN, SOFFIT_LIGHT)
	_xform_box(st, xf, -5.68, 5.68, ridge_y - 0.04, ridge_y + 0.08, -0.16, 0.16, ROOF_GREEN_RIB, F_METAL, 0.0)


## 5. Stacked-Stone Trailblazer Park Monument Wall (Arbor ref 5) & Cyclist Bike Racks.
static func _build_monument_and_bike_racks(st: SurfaceTool, w, y_ref: float) -> void:
	var y_mon := _base_y(w, MON_POS.x, MON_POS.y) - y_ref
	var xf := Transform3D(_basis_2d(MON_X, MON_Z), Vector3(MON_POS.x, y_mon, MON_POS.y))

	# Signature low stacked-fieldstone entry wall + taller end pier + overhanging concrete caps
	_xform_box(st, xf, -4.85, 5.10, -0.55, 1.34, -0.32, 0.32, STONE_WARM, F_STONE, 0.35)
	_xform_box(st, xf, -4.92, 5.20, 1.34, 1.48, -0.40, 0.40, CONCRETE_CAP, F_STONE, 0.05)
	# Taller flanking stacked-stone corner column (visible on left of Arbor ref 5)
	_xform_box(st, xf, -5.65, -4.55, -0.55, 1.84, -0.46, 0.46, STONE_WARM, F_STONE, 0.25)
	_xform_box(st, xf, -5.76, -4.44, 1.84, 1.98, -0.56, 0.56, CONCRETE_CAP, F_STONE, 0.04)
	# Low concrete plaza apron & twin warm monument uplights facing Trailblazer Dr (-Z)
	_xform_box(st, xf, -5.9, 5.4, -0.35, 0.05, -1.35, 0.85, CONCRETE, F_STONE, 0.08)
	for ux: float in [-1.8, 2.2]:
		_xform_box(st, xf, ux - 0.14, ux + 0.14, 0.05, 0.18, -0.95, -0.75, LAMP_WARM, F_LAMP, 0.0)

	# Cyclist Bike-Rack Pad right outside the south end of the Farmers Market Pavilion
	var br_local := MKT_POS + MKT_Z * 16.4
	var y_br := _base_y(w, br_local.x, br_local.y) - y_ref
	var br_xf := Transform3D(_basis_2d(MKT_X, MKT_Z), Vector3(br_local.x, y_br, br_local.y))
	_xform_box(st, br_xf, -3.4, 3.4, -0.35, 0.06, -1.25, 1.25, CONCRETE, F_STONE, 0.06)
	# 5 black-steel inverted-U Swamp Rabbit Trail cyclist bike hoops
	for i in 5:
		var hx := lerpf(-2.4, 2.4, float(i) / 4.0)
		_xform_box(st, br_xf, hx - 0.035, hx + 0.035, 0.06, 0.86, -0.36, -0.29, STEEL_BLACK, F_METAL, 0.0)
		_xform_box(st, br_xf, hx - 0.035, hx + 0.035, 0.06, 0.86, 0.29, 0.36, STEEL_BLACK, F_METAL, 0.0)
		_xform_box(st, br_xf, hx - 0.035, hx + 0.035, 0.80, 0.88, -0.36, 0.36, STEEL_BLACK, F_METAL, 0.0)


static func _build_signs(root: Node3D, w, y_ref: float) -> void:
	var heading: Font = FONTS.caps()
	var body: Font = FONTS.bold()

	# 1. Farmers Market Pavilion hexagonal gable crest signs (North & South ends)
	var y_mkt := _base_y(w, MKT_POS.x, MKT_POS.y) - y_ref
	var mkt_xf := Transform3D(_basis_2d(MKT_X, MKT_Z), Vector3(MKT_POS.x, y_mkt, MKT_POS.y))
	var mkt_yaw := atan2(MKT_X.y, MKT_X.x) # matches basis rotation around Y
	# South gable (+Z local, facing amphitheater & market entry)
	var p_s := mkt_xf * Vector3(0.0, 4.50, 13.76)
	_label(root, "TRAVELERS REST\nFARMERS MARKET", p_s, -mkt_yaw, 2.25, SIGN_WHITE, heading, SIGN_FAR, 5, NAVY_SIGN)
	# North gable (-Z local, facing Trailblazer Drive arrival)
	var p_n := mkt_xf * Vector3(0.0, 4.50, -13.76)
	_label(root, "TRAVELERS REST\nFARMERS MARKET", p_n, -mkt_yaw + PI, 2.25, SIGN_WHITE, heading, SIGN_FAR, 5, NAVY_SIGN)

	# 2. Trailblazer Park stacked-stone monument wall lettering (Arbor ref 5: dark bronze on warm stone!)
	var y_mon := _base_y(w, MON_POS.x, MON_POS.y) - y_ref
	var mon_xf := Transform3D(_basis_2d(MON_X, MON_Z), Vector3(MON_POS.x, y_mon, MON_POS.y))
	var mon_yaw := atan2(MON_X.y, MON_X.x)
	var p_mon := mon_xf * Vector3(0.15, 0.82, -0.35)
	_label(root, "TRAILBLAZER PARK", p_mon, -mon_yaw + PI, 6.2, BRONZE_LETTER, heading, SIGN_FAR, 3, CONCRETE_CAP)
	var p_sub := mon_xf * Vector3(3.45, 0.42, -0.35)
	_label(root, "TRAVELERS REST", p_sub, -mon_yaw + PI, 2.2, BRONZE_LETTER, body, SIGN_NEAR, 2, CONCRETE_CAP)

	# 3. Restroom & Water Pavilion civic sign facing the Great Lawn (+X local)
	var y_rst := _base_y(w, RST_POS.x, RST_POS.y) - y_ref
	var rst_xf := Transform3D(_basis_2d(RST_X, RST_Z), Vector3(RST_POS.x, y_rst, RST_POS.y))
	var rst_yaw := atan2(RST_X.y, RST_X.x)
	var p_rst := rst_xf * Vector3(4.88, 2.90, 0.0)
	_label(root, "RESTROOMS  •  WATER", p_rst, -rst_yaw + PI * 0.5, 3.2, SIGN_WHITE, body, SIGN_NEAR, 4, STEEL_BLACK)


## Sloped roof slab sloping along X (ridge/high at x_hi, eave/low at x_lo) spanning z0..z1.
static func _sloped_roof_plane(st: SurfaceTool, xf: Transform3D, x_hi: float, y_hi: float, x_lo: float, y_lo: float,
		z0: float, z1: float, thick: float, col_top: Color, col_under: Color) -> void:
	var a := Vector3(x_hi, y_hi, z0)
	var b := Vector3(x_hi, y_hi, z1)
	var c := Vector3(x_lo, y_lo, z1)
	var d := Vector3(x_lo, y_lo, z0)
	var n := (b - a).cross(d - a).normalized()
	if n.y < 0.0:
		n = -n
		_xform_quad(st, xf, a, d, c, b, n, col_top, F_METAL, 0.2)
		var off := Vector3(0.0, -thick, 0.0)
		_xform_quad(st, xf, b + off, c + off, d + off, a + off, -n, col_under, F_METAL, 0.1)
	else:
		_xform_quad(st, xf, a, b, c, d, n, col_top, F_METAL, 0.2)
		var off := Vector3(0.0, -thick, 0.0)
		_xform_quad(st, xf, d + off, c + off, b + off, a + off, -n, col_under, F_METAL, 0.1)


## Sloped roof slab sloping along Z (ridge at z_hi, eave at z_lo) spanning x0..x1.
static func _sloped_roof_plane_z(st: SurfaceTool, xf: Transform3D, x0: float, x1: float, z_hi: float, y_hi: float,
		z_lo: float, y_lo: float, thick: float, col_top: Color, col_under: Color) -> void:
	var a := Vector3(x0, y_hi, z_hi)
	var b := Vector3(x1, y_hi, z_hi)
	var c := Vector3(x1, y_lo, z_lo)
	var d := Vector3(x0, y_lo, z_lo)
	var n := (b - a).cross(d - a).normalized()
	if n.y < 0.0:
		n = -n
		_xform_quad(st, xf, a, d, c, b, n, col_top, F_METAL, 0.2)
		var off := Vector3(0.0, -thick, 0.0)
		_xform_quad(st, xf, b + off, c + off, d + off, a + off, -n, col_under, F_METAL, 0.1)
	else:
		_xform_quad(st, xf, a, b, c, d, n, col_top, F_METAL, 0.2)
		var off := Vector3(0.0, -thick, 0.0)
		_xform_quad(st, xf, d + off, c + off, b + off, a + off, -n, col_under, F_METAL, 0.1)


static func _xform_box(st: SurfaceTool, xf: Transform3D, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float,
		col: Color, fin: float, seed: float) -> void:
	_xform_quad(st, xf, Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y0, z1), Vector3(x0, y0, z1), Vector3.BACK, col, fin, seed)
	_xform_quad(st, xf, Vector3(x1, y1, z0), Vector3(x0, y1, z0), Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3.FORWARD, col, fin, seed)
	_xform_quad(st, xf, Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x1, y0, z0), Vector3(x1, y0, z1), Vector3.RIGHT, col, fin, seed)
	_xform_quad(st, xf, Vector3(x0, y1, z0), Vector3(x0, y1, z1), Vector3(x0, y0, z1), Vector3(x0, y0, z0), Vector3.LEFT, col, fin, seed)
	_xform_quad(st, xf, Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(x0, y1, z1), Vector3.UP, col, fin, seed)
	_xform_quad(st, xf, Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3(x0, y0, z0), Vector3.DOWN, col, fin, seed)


static func _xform_beam(st: SurfaceTool, xf: Transform3D, a: Vector3, b: Vector3, thick: float, col: Color, fin: float) -> void:
	_beam(st, xf * a, xf * b, thick, col, fin)


static func _xform_quad(st: SurfaceTool, xf: Transform3D, tl: Vector3, tr: Vector3, br: Vector3, bl: Vector3,
		normal: Vector3, col: Color, fin: float, seed: float) -> void:
	_emit_quad(st, xf * tl, xf * tr, xf * br, xf * bl, (xf.basis * normal).normalized(), col, fin, seed)


static func _xform_tri(st: SurfaceTool, xf: Transform3D, a: Vector3, b: Vector3, c: Vector3,
		normal: Vector3, col: Color, fin: float, seed: float) -> void:
	var uv2 := Vector2(fin / 16.0, seed)
	var wn := (xf.basis * normal).normalized()
	st.set_color(col)
	st.set_normal(wn)
	st.set_uv2(uv2)
	st.set_uv(Vector2(0.5, 0.0)); st.add_vertex(xf * a)
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(xf * b)
	st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(xf * c)


static func _beam(st: SurfaceTool, a: Vector3, b: Vector3, thick: float, col: Color, fin: float) -> void:
	var d := b - a
	var length := d.length()
	if length < 0.001:
		return
	var dir := d / length
	var side := Vector3.UP.cross(dir)
	if side.length_squared() < 0.001:
		side = Vector3.RIGHT.cross(dir)
	side = side.normalized() * (thick * 0.5)
	var up := dir.cross(side).normalized() * (thick * 0.5)
	_emit_quad(st, a - side + up, b - side + up, b + side + up, a + side + up, up.normalized(), col, fin, 0.0)
	_emit_quad(st, a + side - up, b + side - up, b - side - up, a - side - up, -up.normalized(), col, fin, 0.0)
	_emit_quad(st, a - side - up, b - side - up, b - side + up, a - side + up, -side.normalized(), col, fin, 0.0)
	_emit_quad(st, a + side + up, b + side + up, b + side - up, a + side - up, side.normalized(), col, fin, 0.0)


static func _box(st: SurfaceTool, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float,
		col: Color, fin: float, seed: float) -> void:
	_emit_quad(st, Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y0, z1), Vector3(x0, y0, z1), Vector3.BACK, col, fin, seed)
	_emit_quad(st, Vector3(x1, y1, z0), Vector3(x0, y1, z0), Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3.FORWARD, col, fin, seed)
	_emit_quad(st, Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x1, y0, z0), Vector3(x1, y0, z1), Vector3.RIGHT, col, fin, seed)
	_emit_quad(st, Vector3(x0, y1, z0), Vector3(x0, y1, z1), Vector3(x0, y0, z1), Vector3(x0, y0, z0), Vector3.LEFT, col, fin, seed)
	_emit_quad(st, Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(x0, y1, z1), Vector3.UP, col, fin, seed)
	_emit_quad(st, Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3(x0, y0, z0), Vector3.DOWN, col, fin, seed)


static func _emit_quad(st: SurfaceTool, tl: Vector3, tr: Vector3, br: Vector3, bl: Vector3,
		normal: Vector3, col: Color, fin: float, seed: float) -> void:
	var uv2 := Vector2(fin / 16.0, seed)
	st.set_color(col)
	st.set_normal(normal)
	st.set_uv2(uv2)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(tl)
	st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(tr)
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(br)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(tl)
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(br)
	st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(bl)


static func _label(parent: Node3D, text: String, pos: Vector3, rot_y: float, width_m: float, col: Color, font: Font,
		far: float, outline := 4, outline_col := Color("181512")) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = font
	l.font_size = 96
	var widest := 1.0
	for line in text.split("\n"):
		widest = maxf(widest, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 96).x)
	l.pixel_size = width_m / widest
	l.modulate = col
	l.outline_modulate = outline_col
	l.outline_size = outline
	l.shaded = false
	l.double_sided = false
	l.position = pos
	l.rotation.y = rot_y
	l.visibility_range_end = far
	parent.add_child(l)
	return l
