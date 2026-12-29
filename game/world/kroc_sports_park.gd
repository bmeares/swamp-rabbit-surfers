extends RefCounted
## Kroc Tennis Center & Kroc Park Sports Complex (424 Westfield St / Gibbs St, Greenville, SC).
## Iconic 25-acre Salvation Army Kroc Center athletic campus flanking the Reedy River
## and the Swamp Rabbit Trail between Unity Park (S Hudson St) and Westfield Street Bridge:
##   1. Kroc Tennis Center (North Bank of Reedy River):
##      - Kroc Tennis Clubhouse / Pro Shop ("Tennis House", replacing dt_m0637_m0522 / OSM #497)
##        at (-636.62, -522.10): warm Carolina brick base, cream Craftsman siding, covered
##        L-shaped shaded viewing veranda overlooking the Stadium Show Court & East Clay Courts,
##        west parking-entry gable portico, dark-slate hipped roof with central louvered lantern
##        cupola, Pro Shop glazing, and crisp "KROC TENNIS CENTER" fascia signage.
##      - Tiny Court Equipment Shed (replacing dt_m0621_m0584 / OSM #6186) at (-621.30, -583.95).
##      - All 16 Regulation Outdoor Courts + 1 Practice Mini-Court aligned to the 2026 Pictometry:
##        * 8 US-Open Blue Hard Courts with forest-green outer aprons (NW pair, Mid-West pair,
##          NE single court, Stadium Show Court flanked by twin 5-tier spectator grandstands,
##          and SW river-overlook pair) + NE dark-blue youth/practice court.
##        * 8 Har-Tru Green-Gray Clay Courts across the terraced East hillside banks (3 + 3 + 2).
##        * Every regulation court includes crisp white baselines, doubles/singles sidelines,
##          service lines, raised center net posts & white-taped nets, dark-green perimeter
##          chain-link fencing with open gated entryways, court-side benches, and 14 LED floodlights.
##   2. Kroc Park Athletic Fields (South Bank of Reedy River, directly across the SRT):
##      - Regulation 100.4 m x 64.8 m Striped Emerald Turf Soccer Field (-699.8, -293.5):
##        terrain-draped alternating mowed stripes, full white touchlines, halfway line,
##        16-segment center circle, 18-yd penalty boxes, 6-yd goal boxes, twin white soccer goals
##        with angled rear frames & net panels, twin 4-tier aluminum spectator bleachers,
##        two sideline team benches, and 4 tall 14.5 m stadium floodlight stanchions.
##      - Outdoor Basketball Court (-791.8, -301.2): dark slate-charcoal court with painted
##        terracotta-red keys, center circle, crisp white markings, and twin hoop stanchions.
##      - Shaded Picnic Plaza (-772.5, -324.5): concrete terrace beside the Kroc trail spur with
##        steel-and-cedar shade pergola and 4 picnic tables.
##      - Neighborhood Playground Pad (-791.5, -274.5): bordered wood-mulch pad with colorful
##        climbing tower, chute slide, and A-frame swing set.
##      - Swamp Rabbit Trail Wayfinding Monument & Cyclist Rest Plaza (-712.8, -389.2, 8.0 m
##        south of SRT trail[25] centerline) plus Kroc Tennis Center Entry Sign (-676.0, -458.0).
##
## Primary sources:
## - City of Greenville 2026 Pictometry orthophoto (CityImagery/2026_Pictometry_SP):
##     Wide campus:
##       https://citygis.greenvillesc.gov/arcgis/rest/services/CityImagery/2026_Pictometry_SP/MapServer/export?bbox=-9174003.43675644%2C4143093.774208328%2C-9173416.491023779%2C4143680.719940987&bboxSR=3857&imageSR=3857&size=1400%2C1400&format=jpg&f=image
##     Kroc Tennis Center zoom:
##       https://citygis.greenvillesc.gov/arcgis/rest/services/CityImagery/2026_Pictometry_SP/MapServer/export?bbox=-9173713.559002932%2C4143423.928761442%2C-9173475.110842604%2C4143662.37692177&bboxSR=3857&imageSR=3857&size=1400%2C1400&format=jpg&f=image
##     Kroc Park Fields zoom:
##       https://citygis.greenvillesc.gov/arcgis/rest/services/CityImagery/2026_Pictometry_SP/MapServer/export?bbox=-9173862.107174907%2C4143091.41800116%2C-9173557.789452326%2C4143395.7357237395&bboxSR=3857&imageSR=3857&size=1400%2C1400&format=jpg&f=image
## - game/assets/v2/downtown/downtown_catalog.json (dt_m0637_m0522, dt_m0621_m0584; keeps
##   dt_m0837_m0313 and dt_m0756_m0185 untouched)
## - game/data/world.json (trail[25] SRT, river[25/33], Westfield St, S Hudson St, Martin St, Gibbs St)
## - VisitGreenvilleSC / Salvation Army Kroc Center Greenville facility specifications
##
## One joined indexed opaque SurfaceTool mesh (<= 3,800 tris) using court_square.gdshader
## plus distance-culled Label3D civic signage and solid walkable BoxShape3D collision.

const SHADER = preload("res://world/court_square.gdshader")
const FONTS = preload("res://ui/ui_fonts.gd")

const ORIGIN := Vector2(-680.0, -420.0)

const ARCH_RANGE := 850.0
const SIGN_FAR := 250.0
const SIGN_NEAR := 155.0

# court_square.gdshader finish IDs (UV2.x = finish / 16.0)
const F_MATTE := 0.0
const F_BRICK := 2.0
const F_STONE := 3.0
const F_WIN := 4.0
const F_SHOP := 5.0
const F_LAMP := 6.0
const F_METAL := 8.0

# Exact replaced footprints (Kroc Tennis Clubhouse + tiny NE equipment shed ONLY;
# keeps Kroc Center main building dt_m0756_m0185 & AJ Whittenberg dt_m0837_m0313 intact!)
const REPLACED_CENTERS := [
	Vector2(-636.62, -522.10), # dt_m0637_m0522 / OSM #497 Kroc Tennis Clubhouse
	Vector2(-635.20, -523.30), # OSM #497 centroid
	Vector2(-621.30, -583.95), # dt_m0621_m0584 / OSM #6186 tiny court equipment shed
	Vector2(-620.00, -585.30), # OSM #6186 centroid
]

# Right-handed orthonormal 2D frames (det = ax.x * az.y - ax.y * az.x = +1)
# 1. Kroc Tennis Center frame (derived from surveyed dt_m0637_m0522 footprint):
#    +X = ENE across courts, +Z = SSE down court length toward Reedy River
const TENNIS_X := Vector2(0.96499, -0.26227)
const TENNIS_Z := Vector2(0.26227, 0.96499)

const CLUB_POS := Vector2(-636.62, -522.10)      # Kroc Tennis Clubhouse / Pro Shop
const SHED_POS := Vector2(-621.30, -583.95)      # Tiny NE equipment shed
const TENNIS_SIGN_POS := Vector2(-676.0, -458.0) # Tennis Center parking-loop entry monument

# 9 exact Kroc Tennis Center court banks (2026 Pictometry verified):
#   [center, hx, hz, kind, court_offsets_u, use_bilinear, gate_side]
#   kind: 0=blue_hard, 1=clay_hartru, 2=practice_mini, 3=stadium_blue
#   gate_side: 0=east(+X), 1=west(-X), 2=north(-Z), 3=south(+Z)
const COURT_BANKS := [
	[Vector2(-668.0, -590.5), 16.5, 17.5, 0, [-7.6, 7.6],       false, 0], # NW 2-Blue Hard
	[Vector2(-657.2, -551.0), 16.5, 17.5, 0, [-7.6, 7.6],       false, 0], # Mid-W 2-Blue Hard
	[Vector2(-632.5, -576.0),  9.2, 17.2, 0, [0.0],             true,  1], # NE 1-Blue Hard
	[Vector2(-609.0, -576.5),  8.0,  9.2, 2, [0.0],             true,  1], # NE Youth/Practice Mini-Blue
	[Vector2(-629.3, -490.7),  9.8, 17.5, 3, [0.0],             false, 2], # Stadium Show Court (+ twin bleachers)
	[Vector2(-632.5, -448.0), 17.2, 17.0, 0, [-7.8, 7.8],       false, 2], # SW 2-Blue Hard (river terrace)
	[Vector2(-602.7, -543.5), 24.8, 17.0, 1, [-15.4, 0.0, 15.4], true, 1], # East-N 3-Har-Tru Clay
	[Vector2(-586.0, -503.0), 24.8, 17.0, 1, [-15.4, 0.0, 15.4], true, 1], # East-M 3-Har-Tru Clay
	[Vector2(-595.8, -456.5), 17.5, 17.0, 1, [-7.8, 7.8],       true,  1], # East-S 2-Har-Tru Clay
]

# 2. Kroc Park Athletic Fields frame (2026 Pictometry white soccer touchlines):
#    +X = ESE along 100.4 m pitch length, +Z = SSW across 64.8 m pitch width
const SOCCER_POS := Vector2(-699.80, -293.50)
const SOCCER_X := Vector2(0.95589, 0.29374)
const SOCCER_Z := Vector2(-0.29374, 0.95589)
const SOCCER_HL := 50.20 # Half-length (100.4 m pitch)
const SOCCER_HW := 32.40 # Half-width (64.8 m pitch)

const BLEACHER_SW_POS := Vector2(-745.5, -267.8)
const BLEACHER_SC_POS := Vector2(-725.0, -261.5)
const BENCH_NW_POS := Vector2(-746.5, -339.5)
const BENCH_W_POS := Vector2(-762.5, -282.5)

# Outdoor Basketball Court (2026 Pictometry slate pad with red keys)
const BBALL_POS := Vector2(-791.8, -301.2)
const BBALL_X := Vector2(0.87250, 0.48862)
const BBALL_Z := Vector2(-0.48862, 0.87250)

# Shaded Picnic Plaza & Neighborhood Playground beside Kroc Center trail spur
const PICNIC_POS := Vector2(-772.5, -324.5)
const PLAY_POS := Vector2(-791.5, -274.5)

# Swamp Rabbit Trail Wayfinding Monument (8.0 m south of trail[25] centerline)
const SRT_SIGN_POS := Vector2(-712.8, -389.2)
const SRT_SIGN_X := Vector2(0.85651, 0.51613)
const SRT_SIGN_Z := Vector2(-0.51613, 0.85651)

# Authentic Greenville Kroc Sports Complex palette (sRGB; court_square.gdshader squares to linear)
const COURT_BLUE := Color("275d96")      # Crisp US-Open tournament blue hard court
const COURT_BLUE_DK := Color("334c66")   # Dark practice/mini-court slate blue
const COURT_APRON := Color("3a6e47")     # Forest-green acrylic outer court apron
const CLAY_SURFACE := Color("768478")    # Authentic Har-Tru green-gray clay court surface
const CLAY_APRON := Color("556657")      # Deeper sage-green Har-Tru clay surround
const LINE_WHITE := Color("f5f6f4")      # Crisp painted court & turf markings
const NET_DARK := Color("222a25")        # Taut tennis net body & dark steel hardware
const FENCE_GREEN := Color("223a2c")     # Dark forest-green chain-link & windscreen
const FENCE_POST := Color("28342e")      # Powder-coated dark-green fence/light poles

const BRICK_WARM := Color("9d4c3b")      # Warm Carolina red-terracotta clubhouse brick
const SIDING_CREAM := Color("ece5d5")    # Warm cream Craftsman siding & columns
const TRIM_DARK := Color("2b323a")       # Deep charcoal-navy fascia, trim & signage board
const ROOF_SLATE := Color("434950")      # Dark architectural shingle hipped roof
const SOFFIT_WARM := Color("c8a172")     # Warm cedar veranda soffit
const STONE_CURB := Color("b4aea4")      # Concrete/limestone curbs, slabs & grandstands
const STONE_LIGHT := Color("d6d0c5")     # Limestone copings, steps & window sills
const GLASS_COOL := Color("8ca8b8")      # Clubhouse observation windows
const SHOP_GLOW := Color("ffe3ae")       # Warm Pro Shop storefront entry glow
const LAMP_WARM := Color("ffe5a3")       # LED court/stadium floodlight & lantern glow

const TURF_DARK := Color("287236")       # Alternating rich mowed emerald turf stripe
const TURF_LIGHT := Color("368944")      # Alternating sunlit mowed emerald turf stripe
const TURF_APRON := Color("235e2e")      # Outer turf surround border
const BLEACHER_AL := Color("c9cfd6")     # Brushed aluminum spectator bleacher planks
const STEEL_DARK := Color("343c44")      # Galvanized dark bleacher frames & basketball poles

const BBALL_SLATE := Color("353e48")     # Dark slate-charcoal outdoor basketball court
const BBALL_RED := Color("ba4634")       # Painted terracotta-crimson basketball key & circles
const RIM_ORANGE := Color("e25624")      # Safety-orange basketball hoop rims

const CEDAR := Color("b47c48")           # Warm cedar picnic tables, benches & pergola slats
const CEDAR_DARK := Color("7e502a")      # Dark timber bench frames & trim
const MULCH_TAN := Color("bfa07a")       # Playground wood-chip mulch pad
const PLAY_BLUE := Color("2e6da8")       # Playground chute slide & accent
const PLAY_YELLOW := Color("e4b538")     # Playground deck & canopy accent
const PLAY_GREEN := Color("34764a")      # Playground canopy & posts
const PLAY_CORAL := Color("d14f38")      # Swing seats & play rail accent
const SIGN_NAVY := Color("1f354d")       # Deep Kroc civic navy monument plaque
const SIGN_GOLD := Color("f0cf7b")       # Warm gold civic headline accent

static var _mat: ShaderMaterial


static func _material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = SHADER
	return _mat


static func _gy(src, p: Vector2) -> float:
	if src.has_method("ground_y"):
		return src.ground_y(p, false, false)
	return src.height(p.x, p.y)


static func _max_y_rect(src, c: Vector2, ax: Vector2, az: Vector2, hx: float, hz: float) -> float:
	var ym := _gy(src, c)
	for sx: float in [-hx, 0.0, hx]:
		for sz: float in [-hz, 0.0, hz]:
			ym = maxf(ym, _gy(src, c + ax * sx + az * sz))
	return ym


## Fits a 4-corner bilinear surface over a sloped hillside court pad and lifts it
## above the maximum terrain bulge so zero grass pokes through anywhere on the court.
## Returns [h00, h10, h01, h11] at (-hx,-hz), (+hx,-hz), (-hx,+hz), (+hx,+hz).
static func _fit_bilinear_pad(src, c: Vector2, ax: Vector2, az: Vector2, hx: float, hz: float) -> PackedFloat32Array:
	var h00 := _gy(src, c - ax * hx - az * hz)
	var h10 := _gy(src, c + ax * hx - az * hz)
	var h01 := _gy(src, c - ax * hx + az * hz)
	var h11 := _gy(src, c + ax * hx + az * hz)
	var max_res := 0.0
	for i in 7:
		var s := float(i) / 6.0
		var u := (2.0 * s - 1.0) * hx
		for j in 7:
			var t := float(j) / 6.0
			var v := (2.0 * t - 1.0) * hz
			var hb := lerpf(lerpf(h00, h10, s), lerpf(h01, h11, s), t)
			var d := _gy(src, c + ax * u + az * v) - hb
			if d > max_res:
				max_res = d
	var lift := max_res + 0.14
	return PackedFloat32Array([h00 + lift, h10 + lift, h01 + lift, h11 + lift])


static func _flat_pad(src, c: Vector2, ax: Vector2, az: Vector2, hx: float, hz: float) -> PackedFloat32Array:
	var y := _max_y_rect(src, c, ax, az, hx, hz) + 0.10
	return PackedFloat32Array([y, y, y, y])


static func _pad_y(h: PackedFloat32Array, u: float, v: float, hx: float, hz: float) -> float:
	var s := clampf((u / hx + 1.0) * 0.5, 0.0, 1.0)
	var t := clampf((v / hz + 1.0) * 0.5, 0.0, 1.0)
	return lerpf(lerpf(h[0], h[1], s), lerpf(h[2], h[3], s), t)


static func _pad_normal(h: PackedFloat32Array, hx: float, hz: float) -> Vector3:
	var du := ((h[1] - h[0]) + (h[3] - h[2])) * 0.5 / (2.0 * hx)
	var dv := ((h[2] - h[0]) + (h[3] - h[1])) * 0.5 / (2.0 * hz)
	return Vector3(-du, 1.0, -dv).normalized()


static func _sub_xf(pos: Vector3, ax: Vector2, az: Vector2) -> Transform3D:
	return Transform3D(Basis(Vector3(ax.x, 0.0, ax.y), Vector3.UP, Vector3(az.x, 0.0, az.y)), pos)


static func _loc(p: Vector2, y: float, y_ref: float) -> Vector3:
	return Vector3(p.x - ORIGIN.x, y - y_ref, p.y - ORIGIN.y)


static func _rect_ring(center: Vector2, ax: Vector2, az: Vector2, hx: float, hz: float) -> PackedVector2Array:
	return PackedVector2Array([
		center - ax * hx - az * hz,
		center + ax * hx - az * hz,
		center + ax * hx + az * hz,
		center - ax * hx + az * hz,
	])


## True inside the Kroc Tennis Center & Kroc Park Sports Complex footprint.
static func is_in_zone(cx: float, cz: float) -> bool:
	return cx >= -920.0 and cx <= -520.0 and cz >= -620.0 and cz <= -180.0


## Replaces only the Kroc Tennis Clubhouse (dt_m0637_m0522 / OSM #497) and tiny
## NE court equipment shed (dt_m0621_m0584 / OSM #6186); preserves Kroc Center main
## building (dt_m0756_m0185) and AJ Whittenberg Elementary (dt_m0837_m0313).
static func owns_footprint(c: Vector2) -> bool:
	for p: Vector2 in REPLACED_CENTERS:
		if c.distance_squared_to(p) < 36.0:
			return true
	return false


## Tight tree-clearing polygons ONLY around authored courts, clubhouse, soccer field,
## basketball court, picnic plaza, playground, and signage — preserving the riparian
## Reedy River & Swamp Rabbit Trail tree canopy right between both banks.
static func clearings() -> Array[PackedVector2Array]:
	var rings: Array[PackedVector2Array] = []
	for bank: Array in COURT_BANKS:
		var c: Vector2 = bank[0]
		var hx: float = float(bank[1]) + (6.6 if int(bank[3]) == 3 else 1.4)
		var hz: float = float(bank[2]) + 1.4
		rings.append(_rect_ring(c, TENNIS_X, TENNIS_Z, hx, hz))
	rings.append(_rect_ring(CLUB_POS, TENNIS_X, TENNIS_Z, 12.6, 10.6))
	rings.append(_rect_ring(SHED_POS, TENNIS_X, TENNIS_Z, 2.8, 2.8))
	rings.append(_rect_ring(TENNIS_SIGN_POS, TENNIS_X, TENNIS_Z, 3.2, 1.8))
	rings.append(_rect_ring(SOCCER_POS, SOCCER_X, SOCCER_Z, SOCCER_HL + 5.5, SOCCER_HW + 6.5))
	rings.append(_rect_ring(BBALL_POS, BBALL_X, BBALL_Z, 8.6, 9.2))
	rings.append(_rect_ring(PICNIC_POS, SOCCER_X, SOCCER_Z, 7.2, 6.2))
	rings.append(_rect_ring(PLAY_POS, SOCCER_X, SOCCER_Z, 9.0, 10.2))
	rings.append(_rect_ring(SRT_SIGN_POS, SRT_SIGN_X, SRT_SIGN_Z, 3.5, 2.2))
	return rings


static func clearing() -> Array[PackedVector2Array]:
	return clearings()


static func _emit_box(sink, xf: Transform3D, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float) -> void:
	var shape := BoxShape3D.new()
	shape.size = Vector3(x1 - x0, y1 - y0, z1 - z0)
	var center := Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5)
	var world_xf := xf.translated_local(center)
	if sink is StaticBody3D:
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.transform = world_xf
		sink.add_child(cs)
	else:
		sink._collide(shape, world_xf)


## Installs solid walkable slabs, clubhouse walls/columns/roof, stadium grandstands,
## court perimeter fences (with open gated entryways!), nets, soccer goals, bleachers,
## basketball hoop poles, picnic pergola, playground equipment, and monument signs.
static func reserve(w) -> void:
	_install_colliders(w, w)


static func _install_colliders(src, sink) -> void:
	# 1. Kroc Tennis Clubhouse (walkable veranda + enclosed hall + west portico + roof)
	var cy := _max_y_rect(src, CLUB_POS, TENNIS_X, TENNIS_Z, 9.2, 9.2) + 0.14
	var cxf := _sub_xf(Vector3(CLUB_POS.x, cy, CLUB_POS.y), TENNIS_X, TENNIS_Z)
	_emit_box(sink, cxf, -9.2, 9.2, -1.7, 0.02, -9.1, 9.1)      # Full slab + veranda floor
	_emit_box(sink, cxf, -11.7, -9.0, -1.5, 0.02, -3.5, 3.5)    # West entry stoop
	_emit_box(sink, cxf, -8.95, 6.2, 0.0, 3.85, -8.95, 5.8)     # Enclosed Pro Shop / Locker core
	_emit_box(sink, cxf, -9.85, 9.85, 3.78, 7.15, -9.85, 9.85)  # Hipped shingle roof & cupola
	_emit_box(sink, cxf, -11.9, -8.9, 3.45, 5.10, -3.7, 3.7)    # West entry gable canopy
	for col_p: Vector2 in [
		Vector2(-8.6, 8.6), Vector2(-3.0, 8.6), Vector2(3.0, 8.6), Vector2(8.6, 8.6),
		Vector2(8.6, 2.8), Vector2(8.6, -3.0), Vector2(8.6, -8.6),
		Vector2(-11.3, -3.0), Vector2(-11.3, 3.0),
	]:
		_emit_box(sink, cxf, col_p.x - 0.36, col_p.x + 0.36, 0.0, 3.82, col_p.y - 0.36, col_p.y + 0.36)

	# 2. Tiny NE Court Equipment Shed
	var sy := _max_y_rect(src, SHED_POS, TENNIS_X, TENNIS_Z, 1.7, 1.7) + 0.08
	var sxf := _sub_xf(Vector3(SHED_POS.x, sy, SHED_POS.y), TENNIS_X, TENNIS_Z)
	_emit_box(sink, sxf, -1.65, 1.65, -1.2, 3.25, -1.65, 1.65)

	# 3. All 9 Kroc Tennis Center Court Banks (slabs, nets, open-gate fences, Stadium bleachers)
	for bank: Array in COURT_BANKS:
		var bc: Vector2 = bank[0]
		var hx: float = float(bank[1])
		var hz: float = float(bank[2])
		var kind: int = int(bank[3])
		var offsets: Array = bank[4]
		var use_bilin: bool = bool(bank[5])
		var gate_side: int = int(bank[6])
		var h: PackedFloat32Array = _fit_bilinear_pad(src, bc, TENNIS_X, TENNIS_Z, hx, hz) if use_bilin else _flat_pad(src, bc, TENNIS_X, TENNIS_Z, hx, hz)
		var yc := (h[0] + h[1] + h[2] + h[3]) * 0.25
		var bxf := _sub_xf(Vector3(bc.x, yc, bc.y), TENNIS_X, TENNIS_Z)
		if use_bilin:
			var n := _pad_normal(h, hx, hz)
			var bx := Vector3(1.0, -n.x / n.y, 0.0).normalized()
			var bz := bx.cross(n).normalized()
			var tilt := Basis(bx, n, bz)
			var slab_xf := Transform3D(bxf.basis * tilt, bxf.origin)
			_emit_box(sink, slab_xf, -hx, hx, -0.45, 0.0, -hz, hz)
		else:
			_emit_box(sink, bxf, -hx, hx, -2.5, 0.0, -hz, hz)

		# Perimeter fences with 2.8 m open gated entryway on `gate_side` so players walk right in!
		var fh := 3.05
		var yn_l := _pad_y(h, 0.0, -hz, hx, hz) - yc
		var ys_l := _pad_y(h, 0.0, hz, hx, hz) - yc
		var yw_l := _pad_y(h, -hx, 0.0, hx, hz) - yc
		var ye_l := _pad_y(h, hx, 0.0, hx, hz) - yc
		# North fence (-Z)
		if gate_side == 2:
			_emit_box(sink, bxf, -hx, -1.5, yn_l, yn_l + fh, -hz - 0.14, -hz + 0.14)
			_emit_box(sink, bxf, 1.5, hx, yn_l, yn_l + fh, -hz - 0.14, -hz + 0.14)
		else:
			_emit_box(sink, bxf, -hx, hx, yn_l, yn_l + fh, -hz - 0.14, -hz + 0.14)
		# South fence (+Z)
		if gate_side == 3:
			_emit_box(sink, bxf, -hx, -1.5, ys_l, ys_l + fh, hz - 0.14, hz + 0.14)
			_emit_box(sink, bxf, 1.5, hx, ys_l, ys_l + fh, hz - 0.14, hz + 0.14)
		else:
			_emit_box(sink, bxf, -hx, hx, ys_l, ys_l + fh, hz - 0.14, hz + 0.14)
		# West fence (-X)
		if gate_side == 1:
			_emit_box(sink, bxf, -hx - 0.14, -hx + 0.14, yw_l, yw_l + fh, -hz, -1.5)
			_emit_box(sink, bxf, -hx - 0.14, -hx + 0.14, yw_l, yw_l + fh, 1.5, hz)
		else:
			_emit_box(sink, bxf, -hx - 0.14, -hx + 0.14, yw_l, yw_l + fh, -hz, hz)
		# East fence (+X)
		if gate_side == 0:
			_emit_box(sink, bxf, hx - 0.14, hx + 0.14, ye_l, ye_l + fh, -hz, -1.5)
			_emit_box(sink, bxf, hx - 0.14, hx + 0.14, ye_l, ye_l + fh, 1.5, hz)
		else:
			_emit_box(sink, bxf, hx - 0.14, hx + 0.14, ye_l, ye_l + fh, -hz, hz)

		# Center net barriers for every court
		var net_hw := 4.4 if kind == 2 else 5.65
		for cu_v in offsets:
			var cu := float(cu_v)
			var ny := _pad_y(h, cu, 0.0, hx, hz) - yc
			_emit_box(sink, bxf, cu - net_hw, cu + net_hw, ny, ny + 1.05, -0.10, 0.10)

		# Stadium Show Court twin 5-tier concrete/aluminum grandstands
		if kind == 3:
			for side_s: float in [-1.0, 1.0]:
				var gx0 := side_s * 10.3 if side_s > 0.0 else -15.3
				var gx1 := side_s * 15.3 if side_s > 0.0 else -10.3
				_emit_box(sink, bxf, gx0, gx1, -1.5, 2.35, -11.5, 11.5)

	# 4. Soccer Field: two white goals, twin 4-tier bleachers, team benches & 4 stadium light poles
	for side_x: float in [-1.0, 1.0]:
		var gp := SOCCER_POS + SOCCER_X * (side_x * SOCCER_HL)
		var gy := _gy(src, gp)
		var gxf := _sub_xf(Vector3(gp.x, gy, gp.y), SOCCER_X, SOCCER_Z)
		var x0 := 0.0 if side_x > 0.0 else -2.15
		var x1 := 2.15 if side_x > 0.0 else 0.0
		_emit_box(sink, gxf, x0, x1, -0.3, 2.55, -3.75, 3.75)
	for bp: Vector2 in [BLEACHER_SW_POS, BLEACHER_SC_POS]:
		var by := _max_y_rect(src, bp, SOCCER_X, SOCCER_Z, 5.2, 2.0) + 0.06
		var blxf := _sub_xf(Vector3(bp.x, by, bp.y), SOCCER_X, SOCCER_Z)
		_emit_box(sink, blxf, -5.2, 5.2, -0.8, 1.95, -2.0, 2.0)
	for lp: Vector2 in [
		SOCCER_POS + SOCCER_X * -40.0 + SOCCER_Z * -36.8,
		SOCCER_POS + SOCCER_X * 40.0 + SOCCER_Z * -36.8,
		SOCCER_POS + SOCCER_X * -40.0 + SOCCER_Z * 36.8,
		SOCCER_POS + SOCCER_X * 40.0 + SOCCER_Z * 36.8,
	]:
		var ly := _gy(src, lp)
		_emit_box(sink, Transform3D(Basis.IDENTITY, Vector3(lp.x, ly, lp.y)), -0.25, 0.25, -0.5, 14.8, -0.25, 0.25)

	# 5. Outdoor Basketball Court (walkable court slab + twin hoop stanchions)
	var bby := _max_y_rect(src, BBALL_POS, BBALL_X, BBALL_Z, 7.2, 7.8) + 0.08
	var bbxf := _sub_xf(Vector3(BBALL_POS.x, bby, BBALL_POS.y), BBALL_X, BBALL_Z)
	_emit_box(sink, bbxf, -7.4, 7.4, -1.2, 0.02, -8.0, 8.0)
	for sz: float in [-7.15, 7.15]:
		_emit_box(sink, bbxf, -0.25, 0.25, 0.0, 3.85, sz - 0.25, sz + 0.25)

	# 6. Shaded Picnic Plaza (walkable patio, pergola corner columns & overhead roof, tables)
	var pcy := _max_y_rect(src, PICNIC_POS, SOCCER_X, SOCCER_Z, 6.0, 5.0) + 0.08
	var pcxf := _sub_xf(Vector3(PICNIC_POS.x, pcy, PICNIC_POS.y), SOCCER_X, SOCCER_Z)
	_emit_box(sink, pcxf, -6.1, 6.1, -1.2, 0.02, -5.1, 5.1)
	_emit_box(sink, pcxf, -4.5, 4.5, 2.95, 3.45, -3.4, 3.4)
	for px: float in [-4.1, 4.1]:
		for pz: float in [-3.0, 3.0]:
			_emit_box(sink, pcxf, px - 0.16, px + 0.16, 0.0, 3.05, pz - 0.16, pz + 0.16)
	for tx: float in [-2.1, 2.1]:
		for tz: float in [-1.45, 1.45]:
			_emit_box(sink, pcxf, tx - 1.05, tx + 1.05, 0.0, 0.78, tz - 0.80, tz + 0.80)

	# 7. Neighborhood Playground Pad (play tower + swing frame)
	var ply := _max_y_rect(src, PLAY_POS, SOCCER_X, SOCCER_Z, 7.5, 8.8) + 0.06
	var plxf := _sub_xf(Vector3(PLAY_POS.x, ply, PLAY_POS.y), SOCCER_X, SOCCER_Z)
	_emit_box(sink, plxf, -7.6, 7.6, -1.0, 0.02, -8.9, 8.9)
	_emit_box(sink, plxf, -2.0, 2.2, 0.0, 3.8, -3.5, -0.5)
	_emit_box(sink, plxf, -2.6, 2.6, 0.0, 2.7, 3.2, 5.4)

	# 8. Trailhead Wayfinding Monument & Tennis Center Entry Monument
	var sgy := _gy(src, SRT_SIGN_POS)
	var sgxf := _sub_xf(Vector3(SRT_SIGN_POS.x, sgy, SRT_SIGN_POS.y), SRT_SIGN_X, SRT_SIGN_Z)
	_emit_box(sink, sgxf, -2.3, 2.3, -0.8, 2.45, -0.45, 0.45)
	var tsy := _gy(src, TENNIS_SIGN_POS)
	var tsxf := _sub_xf(Vector3(TENNIS_SIGN_POS.x, tsy, TENNIS_SIGN_POS.y), TENNIS_X, TENNIS_Z)
	_emit_box(sink, tsxf, -2.1, 2.1, -0.8, 2.30, -0.42, 0.42)


## Primary world_builder.gd entry point.
static func build(w) -> Node3D:
	var root := _build_node(w)
	w.add_child(root)
	return root


## Standalone builder accepting Terrain directly (bundles visuals + StaticBody3D collision).
static func build_static(terrain) -> Node3D:
	var root := _build_node(terrain)
	var body := StaticBody3D.new()
	body.name = "KrocSportsPark_colliders"
	var holder := Node3D.new()
	holder.name = "WorldColliderOffset"
	holder.position = -root.position
	holder.add_child(body)
	root.add_child(holder)
	_install_colliders(terrain, body)
	return root


static func _build_node(src) -> Node3D:
	var y_ref := _gy(src, ORIGIN)
	var root := Node3D.new()
	root.name = "KrocSportsPark"
	root.position = Vector3(ORIGIN.x, y_ref, ORIGIN.y)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	_build_tennis_clubhouse(src, st, root, y_ref)
	_build_tennis_courts_and_lights(src, st, y_ref)
	_build_soccer_complex(src, st, y_ref)
	_build_basketball_picnic_playground(src, st, y_ref)
	_build_wayfinding_monuments(src, st, root, y_ref)

	st.index()
	var mi := MeshInstance3D.new()
	mi.name = "KrocSportsPark_mesh"
	mi.mesh = st.commit()
	mi.material_override = _material()
	mi.visibility_range_end = ARCH_RANGE
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(mi)
	return root


# ==============================================================================
# 1. KROC TENNIS CLUBHOUSE / PRO SHOP ("TENNIS HOUSE") & COURT EQUIPMENT SHED
# ==============================================================================

static func _build_tennis_clubhouse(src, st: SurfaceTool, root: Node3D, y_ref: float) -> void:
	var cy := _max_y_rect(src, CLUB_POS, TENNIS_X, TENNIS_Z, 9.2, 9.2) + 0.14
	var xf := _sub_xf(_loc(CLUB_POS, cy, y_ref), TENNIS_X, TENNIS_Z)

	# Full flagstone/concrete veranda slab + warm brick foundation skirt (-1.65 m)
	_box_xf(st, xf, -9.20, 9.20, -1.65, -0.08, -9.10, 9.10, BRICK_WARM, F_BRICK, 0.12, false)
	_box_xf(st, xf, -9.25, 9.25, -0.08, 0.04, -9.15, 9.15, STONE_LIGHT, F_STONE, 0.18, false)
	# Wide front steps down from South Veranda toward Stadium Show Court & East Walkway
	_box_xf(st, xf, -2.20, 2.20, -0.65, -0.08, 9.15, 9.85, STONE_LIGHT, F_STONE, 0.20, false)
	_box_xf(st, xf, 9.25, 9.95, -0.65, -0.08, -2.0, 2.2, STONE_LIGHT, F_STONE, 0.22, false)

	# Enclosed Pro Shop & Locker Hall body (leaves South & East covered viewing verandas open!)
	_box_xf(st, xf, -8.90, 6.20, 0.04, 1.38, -8.90, 5.80, BRICK_WARM, F_BRICK, 0.25, false)
	_box_xf(st, xf, -8.98, 6.28, 1.36, 1.48, -8.98, 5.88, STONE_LIGHT, F_STONE, 0.0, false)
	_box_xf(st, xf, -8.88, 6.18, 1.48, 3.84, -8.88, 5.78, SIDING_CREAM, F_MATTE, 0.0, false)

	# Covered West Entry Portico facing parking lot (-X, x = -11.65 .. -8.88)
	_box_xf(st, xf, -11.65, -8.90, -1.50, 0.04, -3.45, 3.45, STONE_LIGHT, F_STONE, 0.28, false)
	for pz: float in [-3.05, 3.05]:
		_box_xf(st, xf, -11.55, -10.95, 0.04, 1.25, pz - 0.30, pz + 0.30, BRICK_WARM, F_BRICK, 0.31, false)
		_box_xf(st, xf, -11.60, -10.90, 1.25, 1.36, pz - 0.35, pz + 0.35, STONE_LIGHT, F_STONE, 0.0, false)
		_box_xf(st, xf, -11.42, -11.08, 1.36, 3.55, pz - 0.17, pz + 0.17, SIDING_CREAM, F_MATTE, 0.0, false)
	# Cross-gable shingle portico canopy + fascia board
	_box_xf(st, xf, -11.72, -8.85, 3.46, 3.84, -3.55, 3.55, TRIM_DARK, F_MATTE, 0.0, true)
	_gable_roof_x(st, xf, -11.95, -8.65, -3.85, 3.85, 3.82, 5.15, ROOF_SLATE, SOFFIT_WARM)

	# L-shaped Shaded Viewing Veranda columns (brick piers + limestone caps + cream Craftsman posts)
	for cp: Vector2 in [
		Vector2(-8.65, 8.65), Vector2(-3.0, 8.65), Vector2(3.0, 8.65), Vector2(8.65, 8.65),
		Vector2(8.65, 2.8), Vector2(8.65, -3.0), Vector2(8.65, -8.65),
	]:
		_pillar_xf(st, xf, cp.x - 0.28, cp.x + 0.28, 0.04, 1.18, cp.y - 0.28, cp.y + 0.28, BRICK_WARM, F_BRICK, 0.41)
		_box_xf(st, xf, cp.x - 0.34, cp.x + 0.34, 1.18, 1.28, cp.y - 0.34, cp.y + 0.34, STONE_LIGHT, F_STONE, 0.0, false)
		_pillar_xf(st, xf, cp.x - 0.15, cp.x + 0.15, 1.28, 3.80, cp.y - 0.15, cp.y + 0.15, SIDING_CREAM, F_MATTE, 0.0)
	# Veranda perimeter header beams & sleek dark safety rail bays (open step mouths!)
	_box_xf(st, xf, -8.90, 8.90, 3.56, 3.86, 8.50, 8.85, TRIM_DARK, F_MATTE, 0.0, true)
	_box_xf(st, xf, 8.50, 8.85, 3.56, 3.86, -8.90, 8.85, TRIM_DARK, F_MATTE, 0.0, true)
	_quad_pz_xf(st, xf, -8.50, -3.15, 0.90, 1.02, 8.65, TRIM_DARK, F_METAL, 0.0)
	_quad_pz_xf(st, xf, 3.15, 8.50, 0.90, 1.02, 8.65, TRIM_DARK, F_METAL, 0.0)
	_quad_px_xf(st, xf, 8.65, 0.90, 1.02, 2.95, 8.50, TRIM_DARK, F_METAL, 0.0)
	_quad_px_xf(st, xf, 8.65, 0.90, 1.02, -8.50, -3.15, TRIM_DARK, F_METAL, 0.0)

	# Sweeping dark-slate hipped roof + warm soffit + central louvered cupola lantern
	_hipped_roof_xf(st, xf, -9.85, 9.85, -9.80, 9.80, 3.82, 6.95, 1.45, 1.40, ROOF_SLATE, SOFFIT_WARM)
	_pillar_xf(st, xf, -1.35, 1.35, 6.65, 7.65, -1.35, 1.35, SIDING_CREAM, F_MATTE, 0.0)
	_quad_pz_xf(st, xf, -1.05, 1.05, 6.95, 7.50, 1.39, LAMP_WARM, F_LAMP, 0.45)
	_quad_nz_xf(st, xf, -1.05, 1.05, 6.95, 7.50, -1.39, LAMP_WARM, F_LAMP, 0.45)
	_quad_px_xf(st, xf, 1.39, 6.95, 7.50, -1.05, 1.05, LAMP_WARM, F_LAMP, 0.55)
	_quad_nx_xf(st, xf, -1.39, 6.95, 7.50, -1.05, 1.05, LAMP_WARM, F_LAMP, 0.55)
	_hipped_roof_xf(st, xf, -1.75, 1.75, -1.75, 1.75, 7.62, 8.48, 0.0, 0.0, ROOF_SLATE, SOFFIT_WARM)

	# Pro Shop glazed entrance doors & court-viewing Craftsman windows + warm porch sconces
	_quad_nx_xf(st, xf, -8.92, 0.12, 2.65, -1.75, 1.75, SHOP_GLOW, F_SHOP, 0.35)
	_quad_pz_xf(st, xf, -5.80, -2.40, 1.48, 3.05, 5.82, GLASS_COOL, F_WIN, 0.22)
	_quad_pz_xf(st, xf, -1.20, 2.20, 0.18, 2.75, 5.82, SHOP_GLOW, F_SHOP, 0.48)
	_quad_pz_xf(st, xf, 3.00, 5.40, 1.48, 3.05, 5.82, GLASS_COOL, F_WIN, 0.61)
	_quad_px_xf(st, xf, 6.22, 1.48, 3.05, -6.20, -2.40, GLASS_COOL, F_WIN, 0.31)
	_quad_px_xf(st, xf, 6.22, 1.48, 3.05, -1.00, 3.60, GLASS_COOL, F_WIN, 0.72)
	_quad_nz_xf(st, xf, -5.60, -1.80, 1.48, 3.05, -8.92, GLASS_COOL, F_WIN, 0.42)
	_quad_nz_xf(st, xf, 0.40, 4.20, 1.48, 3.05, -8.92, GLASS_COOL, F_WIN, 0.58)
	for lx: float in [-5.8, 0.0, 5.8]:
		_quad_pz_xf(st, xf, lx - 0.14, lx + 0.14, 3.24, 3.52, 8.46, LAMP_WARM, F_LAMP, 0.35)
	for lz: float in [-2.05, 2.05]:
		_quad_nx_xf(st, xf, -8.96, 2.12, 2.46, lz - 0.12, lz + 0.12, LAMP_WARM, F_LAMP, 0.40)

	# Twin spectator benches on the shaded South Veranda overlooking Stadium Show Court
	_bench_xf(st, xf, -5.8, 0.04, 7.2, 0.0)
	_bench_xf(st, xf, 5.8, 0.04, 7.2, 0.0)

	# Raised civic fascia plaques + distance-culled Label3D signage
	_box_xf(st, xf, -4.40, 4.40, 3.25, 3.92, 8.78, 8.95, SIGN_NAVY, F_MATTE, 0.0, true)
	var south_yaw := atan2(TENNIS_Z.x, TENNIS_Z.y)
	_label(root, "KROC TENNIS CENTER", xf * Vector3(0.0, 3.68, 8.99), south_yaw, 7.4,
		SIDING_CREAM, FONTS.heading(), SIGN_FAR, 4, TRIM_DARK)
	_label(root, "PRO SHOP  •  16 OUTDOOR COURTS", xf * Vector3(0.0, 3.39, 8.99), south_yaw, 5.0,
		SIGN_GOLD, FONTS.caps(), SIGN_NEAR, 2, TRIM_DARK)
	var west_dir := -TENNIS_X
	var west_yaw := atan2(west_dir.x, west_dir.y)
	_label(root, "KROC TENNIS CENTER", xf * Vector3(-11.76, 3.65, 0.0), west_yaw, 5.8,
		SIDING_CREAM, FONTS.heading(), SIGN_FAR, 4, TRIM_DARK)

	# Tiny NE Court Equipment Shed (replaces dt_m0621_m0584 / OSM #6186)
	var sy := _max_y_rect(src, SHED_POS, TENNIS_X, TENNIS_Z, 1.7, 1.7) + 0.08
	var sxf := _sub_xf(_loc(SHED_POS, sy, y_ref), TENNIS_X, TENNIS_Z)
	_box_xf(st, sxf, -1.60, 1.60, -1.25, 0.85, -1.60, 1.60, BRICK_WARM, F_BRICK, 0.65, false)
	_box_xf(st, sxf, -1.56, 1.56, 0.85, 2.38, -1.56, 1.56, SIDING_CREAM, F_MATTE, 0.0, false)
	_hipped_roof_xf(st, sxf, -1.92, 1.92, -1.92, 1.92, 2.36, 3.22, 0.0, 0.0, ROOF_SLATE, SOFFIT_WARM)


# ==============================================================================
# 2. ALL 16 REGULATION TENNIS COURTS + PRACTICE COURT, BLEACHERS, FENCES & LIGHTS
# ==============================================================================

static func _build_tennis_courts_and_lights(src, st: SurfaceTool, y_ref: float) -> void:
	for b_idx in COURT_BANKS.size():
		var bank: Array = COURT_BANKS[b_idx]
		var bc: Vector2 = bank[0]
		var hx: float = float(bank[1])
		var hz: float = float(bank[2])
		var kind: int = int(bank[3])
		var offsets: Array = bank[4]
		var use_bilin: bool = bool(bank[5])
		var gate_side: int = int(bank[6])
		var h: PackedFloat32Array = _fit_bilinear_pad(src, bc, TENNIS_X, TENNIS_Z, hx, hz) if use_bilin else _flat_pad(src, bc, TENNIS_X, TENNIS_Z, hx, hz)

		var apron_col := CLAY_APRON if kind == 1 else (COURT_BLUE_DK if kind == 2 else COURT_APRON)
		var court_col := CLAY_SURFACE if kind == 1 else (COURT_BLUE_DK.lightened(0.08) if kind == 2 else COURT_BLUE)
		var skirt_drop := 3.4 if b_idx == 5 else (2.4 if use_bilin else 2.2)

		# Pad retaining curb skirt (all 4 vertical sides) + outer court apron surface
		_build_pad_slab(st, bc, TENNIS_X, TENNIS_Z, hx, hz, h, y_ref, skirt_drop, apron_col, STONE_CURB, 0.1 + float(b_idx) * 0.09)

		# Individual regulation tennis courts (or compact youth practice court)
		for cu_v in offsets:
			var cu := float(cu_v)
			if kind == 2:
				_build_single_tennis_court(st, bc, hx, hz, h, y_ref, cu, 4.10, 7.60, court_col, true)
			else:
				_build_single_tennis_court(st, bc, hx, hz, h, y_ref, cu, 5.485, 11.885, court_col, false)

		# Perimeter dark-green chain-link fencing with open 2.8 m gated entryway on `gate_side`
		_build_court_bank_fence(st, bc, hx, hz, h, y_ref, gate_side)

		# Twin 5-tier concrete & aluminum spectator grandstands flanking the Stadium Show Court
		if kind == 3:
			var sy := h[0]
			var sxf := _sub_xf(_loc(bc, sy, y_ref), TENNIS_X, TENNIS_Z)
			_build_stadium_grandstand(st, sxf, -10.35, -1.0)
			_build_stadium_grandstand(st, sxf, 10.35, 1.0)

		# Slender dark athletic floodlight poles (14 poles across the 9 tennis banks, clear of all gates!)
		var light_coords: Array = []
		if kind == 3:
			light_coords = [Vector2(-10.1, -13.5), Vector2(10.1, -13.5), Vector2(-10.1, 13.5), Vector2(10.1, 13.5)]
		elif offsets.size() == 3:
			light_coords = [Vector2(-hx + 0.35, 0.0), Vector2(hx - 0.35, 0.0)]
		elif kind == 0 and b_idx != 2:
			light_coords = [Vector2(-hx + 0.35, 0.0), Vector2(hx - 0.35, 0.0)]
		elif b_idx == 2:
			light_coords = [Vector2(hx - 0.35, 0.0)]
		elif b_idx == 8:
			light_coords = [Vector2(hx - 0.35, 0.0)]
		for lp_v in light_coords:
			var lp: Vector2 = lp_v
			var ly := _pad_y(h, lp.x, lp.y, hx, hz)
			var wpos := bc + TENNIS_X * lp.x + TENNIS_Z * lp.y
			var aim_x := -1.0 if lp.x > 0.0 else 1.0
			_build_light_pole(st, _loc(wpos, ly, y_ref), TENNIS_X * aim_x, TENNIS_Z, 8.2, 1.35)

	# 4 court-side spectator benches along the central Tennis Center pedestrian promenade
	for bp: Vector2 in [
		Vector2(-641.5, -567.0), Vector2(-636.0, -544.5),
		Vector2(-619.2, -523.5), Vector2(-614.0, -497.0),
	]:
		var by := _gy(src, bp)
		var bxf := _sub_xf(_loc(bp, by, y_ref), TENNIS_X, TENNIS_Z)
		_bench_xf(st, bxf, 0.0, 0.0, 0.0, PI * 0.5)


static func _pad_pt(bc: Vector2, ax: Vector2, az: Vector2, hx: float, hz: float, h: PackedFloat32Array, u: float, v: float, dy: float, y_ref: float) -> Vector3:
	var wp := bc + ax * u + az * v
	return Vector3(wp.x - ORIGIN.x, _pad_y(h, u, v, hx, hz) + dy - y_ref, wp.y - ORIGIN.y)


static func _pad_quad(st: SurfaceTool, bc: Vector2, ax: Vector2, az: Vector2, hx: float, hz: float, h: PackedFloat32Array,
		u0: float, u1: float, v0: float, v1: float, dy: float, y_ref: float, col: Color, fin := F_MATTE) -> void:
	var n_loc := _pad_normal(h, hx, hz)
	var n := (Basis(Vector3(ax.x, 0.0, ax.y), Vector3.UP, Vector3(az.x, 0.0, az.y)) * n_loc).normalized()
	var p00 := _pad_pt(bc, ax, az, hx, hz, h, u0, v0, dy, y_ref)
	var p10 := _pad_pt(bc, ax, az, hx, hz, h, u1, v0, dy, y_ref)
	var p11 := _pad_pt(bc, ax, az, hx, hz, h, u1, v1, dy, y_ref)
	var p01 := _pad_pt(bc, ax, az, hx, hz, h, u0, v1, dy, y_ref)
	_emit_quad_world(st, p00, p10, p11, p01, n, col, fin, 0.0)


static func _build_pad_slab(st: SurfaceTool, bc: Vector2, ax: Vector2, az: Vector2, hx: float, hz: float,
		h: PackedFloat32Array, y_ref: float, drop: float, top_col: Color, skirt_col: Color, seed_v: float) -> void:
	_pad_quad(st, bc, ax, az, hx, hz, h, -hx, hx, -hz, hz, 0.0, y_ref, top_col, F_MATTE)
	# Four vertical concrete retaining skirt sides anchored cleanly underground
	var tl := _pad_pt(bc, ax, az, hx, hz, h, -hx, -hz, 0.0, y_ref)
	var tr := _pad_pt(bc, ax, az, hx, hz, h, hx, -hz, 0.0, y_ref)
	var br := _pad_pt(bc, ax, az, hx, hz, h, hx, hz, 0.0, y_ref)
	var bl := _pad_pt(bc, ax, az, hx, hz, h, -hx, hz, 0.0, y_ref)
	var d := Vector3(0.0, drop, 0.0)
	var nz := Vector3(-az.x, 0.0, -az.y)
	var pz := Vector3(az.x, 0.0, az.y)
	var nx := Vector3(-ax.x, 0.0, -ax.y)
	var px := Vector3(ax.x, 0.0, ax.y)
	_emit_quad_world(st, tr, tl, tl - d, tr - d, nz, skirt_col, F_STONE, seed_v)
	_emit_quad_world(st, bl, br, br - d, bl - d, pz, skirt_col, F_STONE, seed_v + 0.1)
	_emit_quad_world(st, tl, bl, bl - d, tl - d, nx, skirt_col, F_STONE, seed_v + 0.2)
	_emit_quad_world(st, br, tr, tr - d, br - d, px, skirt_col, F_STONE, seed_v + 0.3)


static func _build_single_tennis_court(st: SurfaceTool, bc: Vector2, hx: float, hz: float, h: PackedFloat32Array,
		y_ref: float, cu: float, cw: float, cl: float, court_col: Color, mini: bool) -> void:
	# Playing court surface (+0.015 m above outer apron)
	_pad_quad(st, bc, TENNIS_X, TENNIS_Z, hx, hz, h, cu - cw, cu + cw, -cl, cl, 0.016, y_ref, court_col, F_MATTE)
	# Crisp white lines (+0.032 m above apron; 0.12 m wide for crisp visibility at biking distance)
	var lw := 0.065
	var ly := 0.032
	# Baselines (north & south)
	_pad_quad(st, bc, TENNIS_X, TENNIS_Z, hx, hz, h, cu - cw - lw, cu + cw + lw, -cl - lw, -cl + lw, ly, y_ref, LINE_WHITE)
	_pad_quad(st, bc, TENNIS_X, TENNIS_Z, hx, hz, h, cu - cw - lw, cu + cw + lw, cl - lw, cl + lw, ly, y_ref, LINE_WHITE)
	# Doubles sidelines (west & east)
	_pad_quad(st, bc, TENNIS_X, TENNIS_Z, hx, hz, h, cu - cw - lw, cu - cw + lw, -cl, cl, ly, y_ref, LINE_WHITE)
	_pad_quad(st, bc, TENNIS_X, TENNIS_Z, hx, hz, h, cu + cw - lw, cu + cw + lw, -cl, cl, ly, y_ref, LINE_WHITE)
	if not mini:
		# Singles sidelines (±4.115 m), service lines (±6.40 m), and center service line
		var sw := 4.115
		var sl := 6.40
		_pad_quad(st, bc, TENNIS_X, TENNIS_Z, hx, hz, h, cu - sw - lw, cu - sw + lw, -cl, cl, ly, y_ref, LINE_WHITE)
		_pad_quad(st, bc, TENNIS_X, TENNIS_Z, hx, hz, h, cu + sw - lw, cu + sw + lw, -cl, cl, ly, y_ref, LINE_WHITE)
		_pad_quad(st, bc, TENNIS_X, TENNIS_Z, hx, hz, h, cu - sw, cu + sw, -sl - lw, -sl + lw, ly, y_ref, LINE_WHITE)
		_pad_quad(st, bc, TENNIS_X, TENNIS_Z, hx, hz, h, cu - sw, cu + sw, sl - lw, sl + lw, ly, y_ref, LINE_WHITE)
		_pad_quad(st, bc, TENNIS_X, TENNIS_Z, hx, hz, h, cu - lw, cu + lw, -sl, sl, ly, y_ref, LINE_WHITE)
	else:
		_pad_quad(st, bc, TENNIS_X, TENNIS_Z, hx, hz, h, cu - cw, cu + cw, -3.8 - lw, -3.8 + lw, ly, y_ref, LINE_WHITE)
		_pad_quad(st, bc, TENNIS_X, TENNIS_Z, hx, hz, h, cu - cw, cu + cw, 3.8 - lw, 3.8 + lw, ly, y_ref, LINE_WHITE)

	# Raised center net: twin slender steel posts, dark net sheet, and crisp white top tape
	var pL := _pad_pt(bc, TENNIS_X, TENNIS_Z, hx, hz, h, cu - cw - 0.35, 0.0, 0.0, y_ref)
	var pR := _pad_pt(bc, TENNIS_X, TENNIS_Z, hx, hz, h, cu + cw + 0.35, 0.0, 0.0, y_ref)
	var up := Vector3.UP
	var nz := Vector3(TENNIS_Z.x, 0.0, TENNIS_Z.y)
	# Slender crossed-quad steel net posts (4 tris per post; cull_disabled renders cleanly from 360 deg)
	_slim_post_world(st, pL, 0.06, 1.07, FENCE_POST)
	_slim_post_world(st, pR, 0.06, 1.07, FENCE_POST)
	# Dark net mesh body (0.14 .. 0.93 m) + bright white vinyl headband (0.93 .. 1.03 m)
	_emit_quad_world(st, pL + up * 0.93, pR + up * 0.93, pR + up * 0.14, pL + up * 0.14, nz, NET_DARK, F_MATTE, 0.0)
	_emit_quad_world(st, pL + up * 1.03, pR + up * 1.03, pR + up * 0.93, pL + up * 0.93, nz, LINE_WHITE, F_MATTE, 0.0)


static func _build_court_bank_fence(st: SurfaceTool, bc: Vector2, hx: float, hz: float, h: PackedFloat32Array,
		y_ref: float, gate_side: int) -> void:
	# Emit each of the 4 corner posts once (no double-drawn corner posts!)
	for cu: float in [-hx, hx]:
		for cv: float in [-hz, hz]:
			_slim_post_world(st, _pad_pt(bc, TENNIS_X, TENNIS_Z, hx, hz, h, cu, cv, 0.0, y_ref), 0.07, 3.12, FENCE_POST)

	# 4 perimeter sides with a crisp 2.8 m open walk-through gateway on `gate_side`
	var sides := [
		[-hx, -hz, hx, -hz, gate_side == 2, true],  # North baseline (-Z)
		[-hx, hz, hx, hz, gate_side == 3, true],    # South baseline (+Z)
		[-hx, -hz, -hx, hz, gate_side == 1, false], # West flank (-X)
		[hx, -hz, hx, hz, gate_side == 0, false],   # East flank (+X)
	]
	for sd: Array in sides:
		var u0: float = sd[0]
		var v0: float = sd[1]
		var u1: float = sd[2]
		var v1: float = sd[3]
		var gated: bool = sd[4]
		var has_screen: bool = sd[5]
		var segs: Array = []
		if gated:
			var um := (u0 + u1) * 0.5
			var vm := (v0 + v1) * 0.5
			var du := signf(u1 - u0) * 1.45
			var dv := signf(v1 - v0) * 1.45
			segs.append([u0, v0, um - du, vm - dv])
			segs.append([um + du, vm + dv, u1, v1])
			_slim_post_world(st, _pad_pt(bc, TENNIS_X, TENNIS_Z, hx, hz, h, um - du, vm - dv, 0.0, y_ref), 0.065, 3.12, FENCE_POST)
			_slim_post_world(st, _pad_pt(bc, TENNIS_X, TENNIS_Z, hx, hz, h, um + du, vm + dv, 0.0, y_ref), 0.065, 3.12, FENCE_POST)
		else:
			segs.append([u0, v0, u1, v1])
			if Vector2(u1 - u0, v1 - v0).length() > 26.0:
				_slim_post_world(st, _pad_pt(bc, TENNIS_X, TENNIS_Z, hx, hz, h, (u0 + u1) * 0.5, (v0 + v1) * 0.5, 0.0, y_ref), 0.06, 3.10, FENCE_POST)

		for sg: Array in segs:
			var a := _pad_pt(bc, TENNIS_X, TENNIS_Z, hx, hz, h, sg[0], sg[1], 0.0, y_ref)
			var b := _pad_pt(bc, TENNIS_X, TENNIS_Z, hx, hz, h, sg[2], sg[3], 0.0, y_ref)
			var ab := b - a
			var n := Vector3(-ab.z, 0.0, ab.x).normalized()
			var up := Vector3.UP
			_emit_quad_world(st, a + up * 3.12, b + up * 3.12, b + up * 3.00, a + up * 3.00, n, FENCE_POST, F_METAL, 0.0)
			_emit_quad_world(st, a + up * 1.80, b + up * 1.80, b + up * 1.72, a + up * 1.72, n, FENCE_POST, F_METAL, 0.0)
			if has_screen:
				_emit_quad_world(st, a + up * 1.72, b + up * 1.72, b + up * 0.22, a + up * 0.22, n, FENCE_GREEN, F_MATTE, 0.0)


static func _build_stadium_grandstand(st: SurfaceTool, xf: Transform3D, inner_x: float, dir_out: float) -> void:
	# Lean 5-tier stepped concrete-and-aluminum stadium grandstand (z = -11.2 .. +11.2)
	var x_back := inner_x + dir_out * 4.75
	var x_lo := minf(inner_x, x_back)
	var x_hi := maxf(inner_x, x_back)
	var nx_face := Vector3(-dir_out, 0.0, 0.0)
	# Rear concrete wall & buried skirt (-1.40 .. +2.10 m) + end cheek walls
	if dir_out > 0.0:
		_quad_px_xf(st, xf, x_back, -1.40, 2.08, -11.2, 11.2, STONE_CURB, F_STONE, 0.32)
	else:
		_quad_nx_xf(st, xf, x_back, -1.40, 2.08, -11.2, 11.2, STONE_CURB, F_STONE, 0.32)
	_quad_nz_xf(st, xf, x_lo, x_hi, -1.40, 2.05, -11.2, STONE_CURB, F_STONE, 0.28)
	_quad_pz_xf(st, xf, x_lo, x_hi, -1.40, 2.05, 11.2, STONE_CURB, F_STONE, 0.29)
	# 5 clean stepped concrete risers & brushed aluminum seating planks
	for tier in 5:
		var t0 := inner_x + dir_out * (float(tier) * 0.92 + 0.12)
		var t1 := inner_x + dir_out * (float(tier + 1) * 0.92 + 0.12)
		var y0 := -0.40 if tier == 0 else (0.38 + float(tier - 1) * 0.40)
		var y_seat := 0.38 + float(tier) * 0.40
		_emit_quad_xf(st, xf, Vector3(t0, y_seat, -11.2), Vector3(t0, y_seat, 11.2),
			Vector3(t0, y0, 11.2), Vector3(t0, y0, -11.2), nx_face, STONE_CURB, F_STONE, 0.15 + float(tier) * 0.07)
		_quad_py_xf(st, xf, minf(t0, t1), maxf(t0, t1), -11.2, 11.2, y_seat, BLEACHER_AL, F_METAL, 0.0)
	# Rear safety rail strip (cull_disabled quad)
	_emit_quad_xf(st, xf, Vector3(x_back, 2.95, -11.1), Vector3(x_back, 2.95, 11.1),
		Vector3(x_back, 2.84, 11.1), Vector3(x_back, 2.84, -11.1), nx_face, FENCE_POST, F_METAL, 0.0)
	for rz: float in [-11.0, 0.0, 11.0]:
		_emit_quad_xf(st, xf, Vector3(x_back, 2.95, rz - 0.05), Vector3(x_back, 2.95, rz + 0.05),
			Vector3(x_back, 2.05, rz + 0.05), Vector3(x_back, 2.05, rz - 0.05), nx_face, FENCE_POST, F_METAL, 0.0)


static func _build_light_pole(st: SurfaceTool, base_loc: Vector3, aim_dir: Vector2, cross_dir: Vector2, h: float, bar_hw: float) -> void:
	var xf := _sub_xf(base_loc, aim_dir.normalized(), cross_dir.normalized())
	# Lean 4-side dark steel athletic mast (8 tris) + compact crossbar luminaire head (10 tris) + LED face (2 tris)
	_pillar_xf(st, xf, -0.10, 0.10, -0.45, h, -0.10, 0.10, FENCE_POST, F_METAL, 0.0)
	_box_xf(st, xf, -0.16, 0.22, h - 0.24, h + 0.10, -bar_hw, bar_hw, STEEL_DARK, F_METAL, 0.0, false)
	_quad_px_xf(st, xf, 0.25, h - 0.24, h + 0.06, -bar_hw * 0.90, bar_hw * 0.90, LAMP_WARM, F_LAMP, 0.65)


# ==============================================================================
# 3. KROC PARK REGULATION SOCCER FIELD, GOALS, BLEACHERS & STADIUM LIGHTS
# ==============================================================================

static func _soccer_pt(src, u: float, v: float, lift: float, y_ref: float) -> Vector3:
	var wp := SOCCER_POS + SOCCER_X * u + SOCCER_Z * v
	return Vector3(wp.x - ORIGIN.x, _gy(src, wp) + lift - y_ref, wp.y - ORIGIN.y)


static func _build_soccer_complex(src, st: SurfaceTool, y_ref: float) -> void:
	# A. 10-Stripe x 4-Row Terrain-Draped Emerald Turf Soccer Field (100.4 m x 64.8 m + 2.2 m apron)
	const NU := 10
	const NV := 4
	var turf_lift := 0.09
	var line_lift := 0.125
	var u_min := -SOCCER_HL - 2.2
	var u_max := SOCCER_HL + 2.2
	var v_min := -SOCCER_HW - 2.2
	var v_max := SOCCER_HW + 2.2

	# Subtle outer dark-turf surround border strips (4 perimeter ribbons hugging terrain)
	for i in 4:
		var u0 := lerpf(u_min, u_max, float(i) / 4.0)
		var u1 := lerpf(u_min, u_max, float(i + 1) / 4.0)
		_draped_quad(src, st, u0, u1, v_min, -SOCCER_HW, turf_lift - 0.015, y_ref, TURF_APRON)
		_draped_quad(src, st, u0, u1, SOCCER_HW, v_max, turf_lift - 0.015, y_ref, TURF_APRON)
	for j in 2:
		var v0 := lerpf(-SOCCER_HW, SOCCER_HW, float(j) / 2.0)
		var v1 := lerpf(-SOCCER_HW, SOCCER_HW, float(j + 1) / 2.0)
		_draped_quad(src, st, u_min, -SOCCER_HL, v0, v1, turf_lift - 0.015, y_ref, TURF_APRON)
		_draped_quad(src, st, SOCCER_HL, u_max, v0, v1, turf_lift - 0.015, y_ref, TURF_APRON)

	# Alternating mowed-stripe emerald inner pitch (80 tris total!)
	for i in NU:
		var u0 := lerpf(-SOCCER_HL, SOCCER_HL, float(i) / float(NU))
		var u1 := lerpf(-SOCCER_HL, SOCCER_HL, float(i + 1) / float(NU))
		var col := TURF_DARK if (i % 2 == 0) else TURF_LIGHT
		for j in NV:
			var v0 := lerpf(-SOCCER_HW, SOCCER_HW, float(j) / float(NV))
			var v1 := lerpf(-SOCCER_HW, SOCCER_HW, float(j + 1) / float(NV))
			_draped_quad(src, st, u0, u1, v0, v1, turf_lift, y_ref, col)

	# B. Complete Crisp Regulation White Turf Markings (draped cleanly at +0.125 m)
	var lw := 0.14
	_draped_line_u(src, st, -SOCCER_HL, SOCCER_HL, -SOCCER_HW, lw, 4, line_lift, y_ref)
	_draped_line_u(src, st, -SOCCER_HL, SOCCER_HL, SOCCER_HW, lw, 4, line_lift, y_ref)
	_draped_line_v(src, st, -SOCCER_HL, -SOCCER_HW, SOCCER_HW, lw, 3, line_lift, y_ref)
	_draped_line_v(src, st, SOCCER_HL, -SOCCER_HW, SOCCER_HW, lw, 3, line_lift, y_ref)
	_draped_line_v(src, st, 0.0, -SOCCER_HW, SOCCER_HW, lw, 3, line_lift, y_ref)

	# Center circle (r = 9.15 m, 12 crisp ring quads) + center kickoff spot
	var r_in := 9.00
	var r_out := 9.30
	for k in 12:
		var a0 := float(k) * TAU / 12.0
		var a1 := float(k + 1) * TAU / 12.0
		var p0 := _soccer_pt(src, cos(a0) * r_in, sin(a0) * r_in, line_lift, y_ref)
		var p1 := _soccer_pt(src, cos(a0) * r_out, sin(a0) * r_out, line_lift, y_ref)
		var p2 := _soccer_pt(src, cos(a1) * r_out, sin(a1) * r_out, line_lift, y_ref)
		var p3 := _soccer_pt(src, cos(a1) * r_in, sin(a1) * r_in, line_lift, y_ref)
		_emit_quad_world(st, p0, p1, p2, p3, Vector3.UP, LINE_WHITE, F_MATTE, 0.0)
	_draped_quad(src, st, -0.45, 0.45, -0.45, 0.45, line_lift, y_ref, LINE_WHITE)

	# Both 18-yard penalty areas (16.5 m x 40.3 m) & 6-yard goal boxes (5.5 m x 18.3 m)
	for s_x: float in [-1.0, 1.0]:
		var gx := s_x * SOCCER_HL
		var px := gx - s_x * 16.5
		var bx := gx - s_x * 5.5
		var u_p0 := minf(gx, px)
		var u_p1 := maxf(gx, px)
		var u_b0 := minf(gx, bx)
		var u_b1 := maxf(gx, bx)
		_draped_line_u(src, st, u_p0, u_p1, -20.15, lw, 1, line_lift, y_ref)
		_draped_line_u(src, st, u_p0, u_p1, 20.15, lw, 1, line_lift, y_ref)
		_draped_line_v(src, st, px, -20.15, 20.15, lw, 2, line_lift, y_ref)
		_draped_line_u(src, st, u_b0, u_b1, -9.15, lw, 1, line_lift, y_ref)
		_draped_line_u(src, st, u_b0, u_b1, 9.15, lw, 1, line_lift, y_ref)
		_draped_line_v(src, st, bx, -9.15, 9.15, lw, 1, line_lift, y_ref)
		var spx := gx - s_x * 11.0
		_draped_quad(src, st, spx - 0.35, spx + 0.35, -0.35, 0.35, line_lift, y_ref, LINE_WHITE)

	# C. Two Regulation White Soccer Goals (7.32 m wide x 2.44 m tall x 2.1 m deep)
	for side_x: float in [-1.0, 1.0]:
		var gp := SOCCER_POS + SOCCER_X * (side_x * SOCCER_HL)
		var gy := _gy(src, gp) + 0.08
		var gxf := _sub_xf(_loc(gp, gy, y_ref), SOCCER_X * side_x, SOCCER_Z * side_x)
		# Lean 4-side white goalposts & crossbar + angled rear frame & pale net panels
		_pillar_xf(st, gxf, -0.07, 0.07, -0.20, 2.48, -3.72, -3.58, LINE_WHITE, F_METAL, 0.0)
		_pillar_xf(st, gxf, -0.07, 0.07, -0.20, 2.48, 3.58, 3.72, LINE_WHITE, F_METAL, 0.0)
		_box_xf(st, gxf, -0.07, 0.07, 2.38, 2.52, -3.72, 3.72, LINE_WHITE, F_METAL, 0.0, true)
		_beam_xf(st, gxf, Vector3(0.0, 2.44, -3.65), Vector3(2.05, 0.05, -3.65), 0.08, LINE_WHITE, F_METAL)
		_beam_xf(st, gxf, Vector3(0.0, 2.44, 3.65), Vector3(2.05, 0.05, 3.65), 0.08, LINE_WHITE, F_METAL)
		_quad_py_xf(st, gxf, 1.98, 2.10, -3.68, 3.68, 0.06, LINE_WHITE, F_METAL, 0.0)
		var net_col := Color("d6e0d8")
		_emit_quad_xf(st, gxf, Vector3(0.05, 2.42, -3.65), Vector3(0.05, 2.42, 3.65),
			Vector3(2.05, 0.06, 3.65), Vector3(2.05, 0.06, -3.65), Vector3(0.75, 0.66, 0.0), net_col, F_MATTE, 0.0)
		_tri_xf(st, gxf, Vector3(0.0, 2.42, -3.65), Vector3(0.0, 0.06, -3.65), Vector3(2.05, 0.06, -3.65), Vector3.FORWARD, net_col, F_MATTE, 0.0)
		_tri_xf(st, gxf, Vector3(0.0, 2.42, 3.65), Vector3(2.05, 0.06, 3.65), Vector3(0.0, 0.06, 3.65), Vector3.BACK, net_col, F_MATTE, 0.0)

	# D. Twin 4-Tier Aluminum Spectator Bleachers along South Touchline (exact 2026 aerial!)
	for bp: Vector2 in [BLEACHER_SW_POS, BLEACHER_SC_POS]:
		var by := _max_y_rect(src, bp, SOCCER_X, SOCCER_Z, 5.2, 2.0) + 0.06
		var blxf := _sub_xf(_loc(bp, by, y_ref), SOCCER_X, SOCCER_Z)
		_box_xf(st, blxf, -5.20, 5.20, -0.75, 0.04, -1.95, 1.95, STONE_CURB, F_STONE, 0.14, false)
		for tier in 4:
			var tz := -1.45 + float(tier) * 0.85
			var ty := 0.44 + float(tier) * 0.36
			_quad_py_xf(st, blxf, -4.95, 4.95, tz - 0.17, tz + 0.17, ty, BLEACHER_AL, F_METAL, 0.0)
			_quad_nz_xf(st, blxf, -4.95, 4.95, ty - 0.08, ty, tz - 0.17, BLEACHER_AL, F_METAL, 0.0)
		# Twin angled structural stringer triangles + rear safety guardrail
		for sx: float in [-4.3, 4.3]:
			_tri_xf(st, blxf, Vector3(sx, 0.04, -1.65), Vector3(sx, 0.04, 1.62), Vector3(sx, 1.56, 1.62), Vector3.RIGHT, STEEL_DARK, F_METAL, 0.0)
			_quad_pz_xf(st, blxf, sx - 0.06, sx + 0.06, 0.04, 2.28, 1.58, STEEL_DARK, F_METAL, 0.0)
		_quad_pz_xf(st, blxf, -4.95, 4.95, 2.18, 2.28, 1.58, STEEL_DARK, F_METAL, 0.0)

	# E. Two Sideline Team Benches (NW & West touchlines, matching 2026 aerial)
	var bnw_xf := _sub_xf(_loc(BENCH_NW_POS, _gy(src, BENCH_NW_POS), y_ref), SOCCER_X, SOCCER_Z)
	_team_bench_xf(st, bnw_xf, 0.0)
	var bw_xf := _sub_xf(_loc(BENCH_W_POS, _gy(src, BENCH_W_POS), y_ref), SOCCER_Z, -SOCCER_X)
	_team_bench_xf(st, bw_xf, 0.0)

	# F. Four Tall 14.5 m Athletic Field Floodlight Stanchions
	for s_u: float in [-40.0, 40.0]:
		for s_v: float in [-36.8, 36.8]:
			var lp := SOCCER_POS + SOCCER_X * s_u + SOCCER_Z * s_v
			var ly := _gy(src, lp)
			var aim := -SOCCER_Z * signf(s_v)
			var cross := Vector2(-aim.y, aim.x)
			_build_light_pole(st, _loc(lp, ly, y_ref), aim, cross, 14.5, 2.05)


static func _draped_quad(src, st: SurfaceTool, u0: float, u1: float, v0: float, v1: float, lift: float, y_ref: float, col: Color) -> void:
	var p00 := _soccer_pt(src, u0, v0, lift, y_ref)
	var p10 := _soccer_pt(src, u1, v0, lift, y_ref)
	var p11 := _soccer_pt(src, u1, v1, lift, y_ref)
	var p01 := _soccer_pt(src, u0, v1, lift, y_ref)
	var n := (p10 - p00).cross(p01 - p00).normalized()
	if n.y < 0.0:
		n = -n
	_emit_quad_world(st, p00, p10, p11, p01, n, col, F_MATTE, 0.0)


static func _draped_line_u(src, st: SurfaceTool, u0: float, u1: float, vc: float, hw: float, segs: int, lift: float, y_ref: float) -> void:
	for i in segs:
		var a := lerpf(u0, u1, float(i) / float(segs))
		var b := lerpf(u0, u1, float(i + 1) / float(segs))
		_draped_quad(src, st, a, b, vc - hw, vc + hw, lift, y_ref, LINE_WHITE)


static func _draped_line_v(src, st: SurfaceTool, uc: float, v0: float, v1: float, hw: float, segs: int, lift: float, y_ref: float) -> void:
	for i in segs:
		var a := lerpf(v0, v1, float(i) / float(segs))
		var b := lerpf(v0, v1, float(i + 1) / float(segs))
		_draped_quad(src, st, uc - hw, uc + hw, a, b, lift, y_ref, LINE_WHITE)


static func _team_bench_xf(st: SurfaceTool, xf: Transform3D, rot_y: float) -> void:
	var txf := xf * Transform3D(Basis(Vector3.UP, rot_y), Vector3.ZERO)
	_box_xf(st, txf, -2.45, 2.45, 0.42, 0.49, -0.22, 0.22, BLEACHER_AL, F_METAL, 0.0, false)
	for lx: float in [-1.95, 1.95]:
		_quad_px_xf(st, txf, lx, -0.20, 0.42, -0.18, 0.18, STEEL_DARK, F_METAL, 0.0)


# ==============================================================================
# 4. OUTDOOR BASKETBALL COURT, SHADED PICNIC PLAZA & NEIGHBORHOOD PLAYGROUND
# ==============================================================================

static func _build_basketball_picnic_playground(src, st: SurfaceTool, y_ref: float) -> void:
	# --- A. Outdoor Basketball Court (exact 2026 aerial dark slate court with terracotta keys) ---
	var bby := _max_y_rect(src, BBALL_POS, BBALL_X, BBALL_Z, 7.2, 7.8) + 0.08
	var bbxf := _sub_xf(_loc(BBALL_POS, bby, y_ref), BBALL_X, BBALL_Z)

	# Concrete border pad (-1.15 m skirt) + dark slate asphalt court surface
	_box_xf(st, bbxf, -7.35, 7.35, -1.15, 0.0, -7.95, 7.95, STONE_CURB, F_STONE, 0.21, false)
	_quad_py_xf(st, bbxf, -7.10, 7.10, -7.70, 7.70, 0.015, BBALL_SLATE, F_MATTE, 0.0)

	# Painted terracotta-red keys (both ends) & center jump circle
	_quad_py_xf(st, bbxf, -1.85, 1.85, -6.95, -3.55, 0.028, BBALL_RED, F_MATTE, 0.0)
	_quad_py_xf(st, bbxf, -1.85, 1.85, 3.55, 6.95, 0.028, BBALL_RED, F_MATTE, 0.0)
	_oct_disk_xf(st, bbxf, Vector2.ZERO, 1.55, 0.028, BBALL_RED)

	# Crisp white boundary lines, half-court line & free-throw lines
	_quad_py_xf(st, bbxf, -6.45, 6.45, -7.02, -6.90, 0.04, LINE_WHITE, F_MATTE, 0.0)
	_quad_py_xf(st, bbxf, -6.45, 6.45, 6.90, 7.02, 0.04, LINE_WHITE, F_MATTE, 0.0)
	_quad_py_xf(st, bbxf, -6.50, -6.38, -6.95, 6.95, 0.04, LINE_WHITE, F_MATTE, 0.0)
	_quad_py_xf(st, bbxf, 6.38, 6.50, -6.95, 6.95, 0.04, LINE_WHITE, F_MATTE, 0.0)
	_quad_py_xf(st, bbxf, -6.40, 6.40, -0.06, 0.06, 0.04, LINE_WHITE, F_MATTE, 0.0)
	_quad_py_xf(st, bbxf, -1.90, 1.90, -3.62, -3.50, 0.04, LINE_WHITE, F_MATTE, 0.0)
	_quad_py_xf(st, bbxf, -1.90, 1.90, 3.50, 3.62, 0.04, LINE_WHITE, F_MATTE, 0.0)

	# Twin heavy-duty outdoor basketball hoop stanchions (north & south baselines)
	for sz: float in [-1.0, 1.0]:
		var pole_z := sz * 7.20
		var arm_z := sz * 6.25
		var rim_z := sz * 5.88
		_pillar_xf(st, bbxf, -0.10, 0.10, -0.20, 3.45, pole_z - 0.10, pole_z + 0.10, STEEL_DARK, F_METAL, 0.0)
		_beam_xf(st, bbxf, Vector3(0.0, 3.35, pole_z), Vector3(0.0, 3.35, arm_z), 0.12, STEEL_DARK, F_METAL)
		_box_xf(st, bbxf, -0.92, 0.92, 2.92, 4.02, arm_z - 0.05, arm_z + 0.05, LINE_WHITE, F_METAL, 0.0, false)
		_quad_py_xf(st, bbxf, -0.25, 0.25, minf(arm_z, rim_z - sz * 0.23), maxf(arm_z, rim_z - sz * 0.23), 3.04, RIM_ORANGE, F_METAL, 0.0)
		_prism_y_xf(st, bbxf, Vector2(0.0, rim_z), 0.22, 0.13, 2.62, 3.02, 4, LINE_WHITE, F_MATTE)

	# --- B. Shaded Picnic Plaza beside Kroc Center Trail Spur (-772.5, -324.5) ---
	var pcy := _max_y_rect(src, PICNIC_POS, SOCCER_X, SOCCER_Z, 6.0, 5.0) + 0.08
	var pcxf := _sub_xf(_loc(PICNIC_POS, pcy, y_ref), SOCCER_X, SOCCER_Z)
	_box_xf(st, pcxf, -6.05, 6.05, -1.15, 0.04, -5.05, 5.05, STONE_LIGHT, F_STONE, 0.29, false)
	# Modern steel-and-cedar Shade Pergola Canopy
	for px: float in [-4.10, 4.10]:
		for pz: float in [-3.00, 3.00]:
			_pillar_xf(st, pcxf, px - 0.11, px + 0.11, 0.04, 3.05, pz - 0.11, pz + 0.11, STEEL_DARK, F_METAL, 0.0)
	_box_xf(st, pcxf, -4.45, 4.45, 2.98, 3.20, -3.15, -2.85, STEEL_DARK, F_METAL, 0.0, false)
	_box_xf(st, pcxf, -4.45, 4.45, 2.98, 3.20, 2.85, 3.15, STEEL_DARK, F_METAL, 0.0, false)
	for lx: float in [-3.3, -1.1, 1.1, 3.3]:
		_quad_py_xf(st, pcxf, lx - 0.16, lx + 0.16, -3.35, 3.35, 3.28, CEDAR, F_MATTE, 0.0)
		_quad_px_xf(st, pcxf, lx + 0.16, 3.14, 3.28, -3.35, 3.35, CEDAR_DARK, F_MATTE, 0.0)
	# 4 crisp cedar & steel picnic tables beneath the shade pergola
	for tx: float in [-2.10, 2.10]:
		for tz: float in [-1.45, 1.45]:
			_picnic_table_xf(st, pcxf, tx, 0.04, tz)

	# --- C. Compact Neighborhood Playground Pad (-791.5, -274.5) ---
	var ply := _max_y_rect(src, PLAY_POS, SOCCER_X, SOCCER_Z, 7.5, 8.8) + 0.06
	var plxf := _sub_xf(_loc(PLAY_POS, ply, y_ref), SOCCER_X, SOCCER_Z)
	_box_xf(st, plxf, -7.50, 7.50, -0.95, 0.02, -8.80, 8.80, STONE_CURB, F_STONE, 0.35, false)
	_quad_py_xf(st, plxf, -7.20, 7.20, -8.50, 8.50, 0.035, MULCH_TAN, F_MATTE, 0.0)
	# Colorful Play Tower (centered at (0, -2.0)) with peaked green/yellow roof & cobalt chute slide
	for px: float in [-1.35, 1.35]:
		for pz: float in [-3.20, -0.80]:
			_pillar_xf(st, plxf, px - 0.07, px + 0.07, 0.02, 3.15, pz - 0.07, pz + 0.07, PLAY_GREEN, F_METAL, 0.0)
	_box_xf(st, plxf, -1.40, 1.40, 1.50, 1.64, -3.25, -0.75, PLAY_YELLOW, F_MATTE, 0.0, false)
	_quad_nz_xf(st, plxf, -1.40, 1.40, 1.64, 2.38, -3.25, PLAY_CORAL, F_METAL, 0.0)
	_hipped_roof_xf(st, plxf, -1.75, 1.75, -3.60, -0.40, 3.10, 3.92, 0.0, 0.0, PLAY_GREEN, PLAY_YELLOW)
	_beam_xf(st, plxf, Vector3(1.38, 1.56, -2.0), Vector3(4.25, 0.14, -2.0), 0.72, PLAY_BLUE, F_METAL)
	_beam_xf(st, plxf, Vector3(-1.38, 1.52, -2.0), Vector3(-3.35, 0.08, -2.0), 0.75, PLAY_CORAL, F_MATTE)
	# Compact A-Frame Swing Set at south half of mulch pad (z = +4.2)
	for sx: float in [-2.35, 2.35]:
		_beam_xf(st, plxf, Vector3(sx, 0.0, 3.20), Vector3(sx, 2.65, 4.20), 0.09, STEEL_DARK, F_METAL)
		_beam_xf(st, plxf, Vector3(sx, 0.0, 5.20), Vector3(sx, 2.65, 4.20), 0.09, STEEL_DARK, F_METAL)
	_beam_xf(st, plxf, Vector3(-2.45, 2.65, 4.20), Vector3(2.45, 2.65, 4.20), 0.10, PLAY_BLUE, F_METAL)
	for swx: float in [-1.05, 1.05]:
		_quad_py_xf(st, plxf, swx - 0.28, swx + 0.28, 4.08, 4.32, 0.62, PLAY_CORAL, F_MATTE, 0.0)
	_bench_xf(st, plxf, 4.6, 0.03, 3.2, -PI * 0.5)


# ==============================================================================
# 5. SWAMP RABBIT TRAIL WAYFINDING MONUMENT & KROC TENNIS ENTRY SIGN
# ==============================================================================

static func _build_wayfinding_monuments(src, st: SurfaceTool, root: Node3D, y_ref: float) -> void:
	# A. Main Swamp Rabbit Trail Wayfinding Monument & Cyclist Rest Bench (-712.8, -389.2)
	#    8.0 m south of SRT trail[25] centerline — clear of all corridors, super visible to riders!
	var sy := _gy(src, SRT_SIGN_POS)
	var xf := _sub_xf(_loc(SRT_SIGN_POS, sy, y_ref), SRT_SIGN_X, SRT_SIGN_Z)

	# Flagstone turnout pad + warm Carolina brick & limestone monument base
	_box_xf(st, xf, -3.20, 3.20, -0.55, 0.05, -1.35, 1.35, STONE_LIGHT, F_STONE, 0.16, false)
	_box_xf(st, xf, -2.15, 2.15, -0.60, 0.65, -0.36, 0.36, BRICK_WARM, F_BRICK, 0.21, false)
	_box_xf(st, xf, -2.25, 2.25, 0.65, 0.78, -0.44, 0.44, STONE_LIGHT, F_STONE, 0.0, false)
	# Twin brick flanking piers + limestone caps + navy-bronze sign tablet + subtle uplight
	for sx: float in [-2.05, 2.05]:
		_box_xf(st, xf, sx - 0.28, sx + 0.28, 0.05, 2.22, -0.34, 0.34, BRICK_WARM, F_BRICK, 0.33, false)
		_box_xf(st, xf, sx - 0.34, sx + 0.34, 2.22, 2.34, -0.40, 0.40, STONE_LIGHT, F_STONE, 0.0, false)
	_box_xf(st, xf, -1.82, 1.82, 0.78, 2.14, -0.18, 0.18, SIGN_NAVY, F_METAL, 0.0, true)
	_box_xf(st, xf, -1.86, 1.86, 2.12, 2.22, -0.24, 0.24, SIGN_GOLD, F_METAL, 0.0, true)
	_box_xf(st, xf, -0.35, 0.35, 0.78, 0.88, -0.38, -0.22, LAMP_WARM, F_LAMP, 0.4, false)

	# Double-sided Label3D so both Swamp Rabbit Trail riders (-Z) & park visitors (+Z) read cleanly
	var srt_dir := -SRT_SIGN_Z
	var srt_yaw := atan2(srt_dir.x, srt_dir.y)
	var park_yaw := atan2(SRT_SIGN_Z.x, SRT_SIGN_Z.y)
	_label(root, "KROC TENNIS CENTER • KROC PARK", xf * Vector3(0.0, 1.66, -0.22), srt_yaw, 3.40,
		SIDING_CREAM, FONTS.heading(), SIGN_FAR, 4, TRIM_DARK)
	_label(root, "TENNIS • SOCCER • BASKETBALL • TRAIL", xf * Vector3(0.0, 1.22, -0.22), srt_yaw, 3.20,
		SIGN_GOLD, FONTS.caps(), SIGN_NEAR, 2, TRIM_DARK)
	_label(root, "KROC TENNIS CENTER • KROC PARK", xf * Vector3(0.0, 1.66, 0.22), park_yaw, 3.40,
		SIDING_CREAM, FONTS.heading(), SIGN_NEAR, 4, TRIM_DARK)

	# Cyclist rest bench just east of the SRT monument facing the trail
	_bench_xf(st, xf, 2.85, 0.05, 0.20, PI)

	# B. North-Bank Kroc Tennis Center Entry Monument Sign (-676.0, -458.0 by parking turnaround)
	var ty := _gy(src, TENNIS_SIGN_POS)
	var txf := _sub_xf(_loc(TENNIS_SIGN_POS, ty, y_ref), TENNIS_X, TENNIS_Z)
	_box_xf(st, txf, -1.95, 1.95, -0.80, 0.62, -0.34, 0.34, BRICK_WARM, F_BRICK, 0.44, false)
	_box_xf(st, txf, -2.05, 2.05, 0.62, 0.74, -0.40, 0.40, STONE_LIGHT, F_STONE, 0.0, false)
	_box_xf(st, txf, -1.78, 1.78, 0.74, 2.06, -0.16, 0.16, SIGN_NAVY, F_METAL, 0.0, true)
	_box_xf(st, txf, -1.84, 1.84, 2.04, 2.16, -0.22, 0.22, STONE_LIGHT, F_STONE, 0.0, true)
	var t_yaw := atan2(TENNIS_Z.x, TENNIS_Z.y)
	_label(root, "KROC TENNIS CENTER", txf * Vector3(0.0, 1.56, 0.20), t_yaw, 3.10,
		SIDING_CREAM, FONTS.heading(), SIGN_FAR, 4, TRIM_DARK)
	_label(root, "SALVATION ARMY KROC COMPLEX", txf * Vector3(0.0, 1.14, 0.20), t_yaw, 2.90,
		SIGN_GOLD, FONTS.caps(), SIGN_NEAR, 2, TRIM_DARK)


# ==============================================================================
# SHARED ARCHITECTURAL & GEOMETRY PRIMITIVES
# ==============================================================================

static func _bench_xf(st: SurfaceTool, xf: Transform3D, cx: float, y: float, cz: float, rot_y: float) -> void:
	var bxf := xf * Transform3D(Basis(Vector3.UP, rot_y), Vector3(cx, y, cz))
	_box_xf(st, bxf, -0.92, 0.92, 0.42, 0.48, -0.24, 0.22, CEDAR, F_MATTE, 0.0, false)
	_quad_pz_xf(st, bxf, -0.92, 0.92, 0.54, 0.88, -0.22, CEDAR, F_MATTE, 0.0)
	for lx: float in [-0.74, 0.74]:
		_quad_px_xf(st, bxf, lx, -0.12, 0.86, -0.23, 0.20, TRIM_DARK, F_METAL, 0.0)


static func _picnic_table_xf(st: SurfaceTool, xf: Transform3D, cx: float, y: float, cz: float) -> void:
	_box_xf(st, xf, cx - 1.02, cx + 1.02, y + 0.70, y + 0.77, cz - 0.38, cz + 0.38, CEDAR, F_MATTE, 0.0, false)
	_quad_py_xf(st, xf, cx - 1.02, cx + 1.02, cz - 0.80, cz - 0.54, y + 0.46, CEDAR_DARK, F_MATTE, 0.0)
	_quad_nz_xf(st, xf, cx - 1.02, cx + 1.02, y + 0.40, y + 0.46, cz - 0.80, CEDAR_DARK, F_MATTE, 0.0)
	_quad_py_xf(st, xf, cx - 1.02, cx + 1.02, cz + 0.54, cz + 0.80, y + 0.46, CEDAR_DARK, F_MATTE, 0.0)
	_quad_pz_xf(st, xf, cx - 1.02, cx + 1.02, y + 0.40, y + 0.46, cz + 0.80, CEDAR_DARK, F_MATTE, 0.0)
	for lx: float in [cx - 0.74, cx + 0.74]:
		_quad_px_xf(st, xf, lx, y, y + 0.70, cz - 0.68, cz + 0.68, STEEL_DARK, F_METAL, 0.0)


static func _pillar_xf(st: SurfaceTool, xf: Transform3D, x0: float, x1: float, y0: float, y1: float,
		z0: float, z1: float, col: Color, fin: float, seed_v: float) -> void:
	# 4-side vertical column (8 tris; omits hidden top/bottom caps)
	_quad_pz_xf(st, xf, x0, x1, y0, y1, z1, col, fin, seed_v)
	_quad_nz_xf(st, xf, x0, x1, y0, y1, z0, col, fin, seed_v)
	_quad_px_xf(st, xf, x1, y0, y1, z0, z1, col, fin, seed_v)
	_quad_nx_xf(st, xf, x0, y0, y1, z0, z1, col, fin, seed_v)


static func _slim_post_world(st: SurfaceTool, base: Vector3, r: float, h: float, col: Color) -> void:
	# Crossed 2-quad post (4 tris; cull_disabled gives full 360 deg silhouette!)
	var top := base + Vector3(0.0, h, 0.0)
	_emit_quad_world(st, top + Vector3(-r, 0.0, 0.0), top + Vector3(r, 0.0, 0.0),
		base + Vector3(r, 0.0, 0.0), base + Vector3(-r, 0.0, 0.0), Vector3.BACK, col, F_METAL, 0.0)
	_emit_quad_world(st, top + Vector3(0.0, 0.0, -r), top + Vector3(0.0, 0.0, r),
		base + Vector3(0.0, 0.0, r), base + Vector3(0.0, 0.0, -r), Vector3.RIGHT, col, F_METAL, 0.0)


static func _hipped_roof_xf(st: SurfaceTool, xf: Transform3D, x0: float, x1: float, z0: float, z1: float,
		y_eave: float, y_ridge: float, rx: float, rz: float, roof_col: Color, soffit_col: Color) -> void:
	var mx := (x0 + x1) * 0.5
	var mz := (z0 + z1) * 0.5
	var a := Vector3(x0, y_eave, z0)
	var b := Vector3(x1, y_eave, z0)
	var c := Vector3(x1, y_eave, z1)
	var d := Vector3(x0, y_eave, z1)
	var r0 := Vector3(mx - rx, y_ridge, mz - rz)
	var r1 := Vector3(mx + rx, y_ridge, mz - rz)
	var r2 := Vector3(mx + rx, y_ridge, mz + rz)
	var r3 := Vector3(mx - rx, y_ridge, mz + rz)
	_emit_quad_xf(st, xf, r1, r0, a, b, (r0 - a).cross(b - a).normalized(), roof_col, F_MATTE, 0.0)
	_emit_quad_xf(st, xf, r3, r2, c, d, (r2 - c).cross(d - c).normalized(), roof_col, F_MATTE, 0.0)
	_emit_quad_xf(st, xf, r2, r1, b, c, (r1 - b).cross(c - b).normalized(), roof_col, F_MATTE, 0.0)
	_emit_quad_xf(st, xf, r0, r3, d, a, (r3 - d).cross(a - d).normalized(), roof_col, F_MATTE, 0.0)
	if rx > 0.05 and rz > 0.05:
		_emit_quad_xf(st, xf, r0, r1, r2, r3, Vector3.UP, roof_col, F_MATTE, 0.0)
	_quad_ny_xf(st, xf, x0, x1, z0, z1, y_eave - 0.04, soffit_col, F_MATTE, 0.0)


static func _gable_roof_x(st: SurfaceTool, xf: Transform3D, x0: float, x1: float, z0: float, z1: float,
		y_eave: float, y_ridge: float, roof_col: Color, soffit_col: Color) -> void:
	var mz := (z0 + z1) * 0.5
	var n_back := Vector3(0.0, mz - z0, -(y_ridge - y_eave)).normalized()
	var n_front := Vector3(0.0, z1 - mz, y_ridge - y_eave).normalized()
	_emit_quad_xf(st, xf, Vector3(x1, y_ridge, mz), Vector3(x0, y_ridge, mz),
		Vector3(x0, y_eave, z0), Vector3(x1, y_eave, z0), n_back, roof_col, F_MATTE, 0.0)
	_emit_quad_xf(st, xf, Vector3(x0, y_ridge, mz), Vector3(x1, y_ridge, mz),
		Vector3(x1, y_eave, z1), Vector3(x0, y_eave, z1), n_front, roof_col, F_MATTE, 0.0)
	_tri_xf(st, xf, Vector3(x0 + 0.15, y_eave, z0 + 0.15), Vector3(x0 + 0.15, y_eave, z1 - 0.15),
		Vector3(x0 + 0.15, y_ridge - 0.05, mz), Vector3.LEFT, SIDING_CREAM, F_MATTE, 0.0)
	_quad_ny_xf(st, xf, x0, x1, z0, z1, y_eave - 0.08, soffit_col, F_MATTE, 0.0)


static func _oct_disk_xf(st: SurfaceTool, xf: Transform3D, c: Vector2, r: float, y: float, col: Color) -> void:
	var center := Vector3(c.x, y, c.y)
	for i in 8:
		var a0 := float(i) * TAU / 8.0
		var a1 := float(i + 1) * TAU / 8.0
		var v0 := Vector3(c.x + cos(a0) * r, y, c.y + sin(a0) * r)
		var v1 := Vector3(c.x + cos(a1) * r, y, c.y + sin(a1) * r)
		_tri_xf(st, xf, center, v0, v1, Vector3.UP, col, F_MATTE, 0.0)


static func _prism_y_xf(st: SurfaceTool, xf: Transform3D, c: Vector2, r_top: float, r_bot: float,
		y0: float, y1: float, segs: int, col: Color, fin: float) -> void:
	for i in segs:
		var a0 := float(i) * TAU / float(segs)
		var a1 := float(i + 1) * TAU / float(segs)
		var am := (a0 + a1) * 0.5
		var n := Vector3(cos(am), 0.0, sin(am))
		var t0 := Vector3(c.x + cos(a0) * r_top, y1, c.y + sin(a0) * r_top)
		var t1 := Vector3(c.x + cos(a1) * r_top, y1, c.y + sin(a1) * r_top)
		var b1 := Vector3(c.x + cos(a1) * r_bot, y0, c.y + sin(a1) * r_bot)
		var b0 := Vector3(c.x + cos(a0) * r_bot, y0, c.y + sin(a0) * r_bot)
		_emit_quad_xf(st, xf, t1, t0, b0, b1, n, col, fin, 0.0)


static func _beam_xf(st: SurfaceTool, xf: Transform3D, a: Vector3, b: Vector3, thick: float, col: Color, fin: float) -> void:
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
	_emit_quad_xf(st, xf, a - side + up, b - side + up, b + side + up, a + side + up, up.normalized(), col, fin, 0.0)
	_emit_quad_xf(st, xf, a + side - up, b + side - up, b - side - up, a - side - up, -up.normalized(), col, fin, 0.0)
	_emit_quad_xf(st, xf, a - side - up, b - side - up, b - side + up, a - side + up, -side.normalized(), col, fin, 0.0)
	_emit_quad_xf(st, xf, a + side + up, b + side + up, b + side - up, a + side - up, side.normalized(), col, fin, 0.0)


static func _box_xf(st: SurfaceTool, xf: Transform3D, x0: float, x1: float, y0: float, y1: float,
		z0: float, z1: float, col: Color, fin: float, seed_v: float, bottom := false) -> void:
	_quad_pz_xf(st, xf, x0, x1, y0, y1, z1, col, fin, seed_v)
	_quad_nz_xf(st, xf, x0, x1, y0, y1, z0, col, fin, seed_v)
	_quad_px_xf(st, xf, x1, y0, y1, z0, z1, col, fin, seed_v)
	_quad_nx_xf(st, xf, x0, y0, y1, z0, z1, col, fin, seed_v)
	_quad_py_xf(st, xf, x0, x1, z0, z1, y1, col, fin, seed_v)
	if bottom:
		_quad_ny_xf(st, xf, x0, x1, z0, z1, y0, col, fin, seed_v)


static func _quad_pz_xf(st: SurfaceTool, xf: Transform3D, x0: float, x1: float, y0: float, y1: float, z: float, col: Color, fin: float, seed_v: float) -> void:
	_emit_quad_xf(st, xf, Vector3(x0, y1, z), Vector3(x1, y1, z), Vector3(x1, y0, z), Vector3(x0, y0, z), Vector3.BACK, col, fin, seed_v)


static func _quad_nz_xf(st: SurfaceTool, xf: Transform3D, x0: float, x1: float, y0: float, y1: float, z: float, col: Color, fin: float, seed_v: float) -> void:
	_emit_quad_xf(st, xf, Vector3(x1, y1, z), Vector3(x0, y1, z), Vector3(x0, y0, z), Vector3(x1, y0, z), Vector3.FORWARD, col, fin, seed_v)


static func _quad_px_xf(st: SurfaceTool, xf: Transform3D, x: float, y0: float, y1: float, z0: float, z1: float, col: Color, fin: float, seed_v: float) -> void:
	_emit_quad_xf(st, xf, Vector3(x, y1, z1), Vector3(x, y1, z0), Vector3(x, y0, z0), Vector3(x, y0, z1), Vector3.RIGHT, col, fin, seed_v)


static func _quad_nx_xf(st: SurfaceTool, xf: Transform3D, x: float, y0: float, y1: float, z0: float, z1: float, col: Color, fin: float, seed_v: float) -> void:
	_emit_quad_xf(st, xf, Vector3(x, y1, z0), Vector3(x, y1, z1), Vector3(x, y0, z1), Vector3(x, y0, z0), Vector3.LEFT, col, fin, seed_v)


static func _quad_py_xf(st: SurfaceTool, xf: Transform3D, x0: float, x1: float, z0: float, z1: float, y: float, col: Color, fin: float, seed_v: float) -> void:
	_emit_quad_xf(st, xf, Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1), Vector3.UP, col, fin, seed_v)


static func _quad_ny_xf(st: SurfaceTool, xf: Transform3D, x0: float, x1: float, z0: float, z1: float, y: float, col: Color, fin: float, seed_v: float) -> void:
	_emit_quad_xf(st, xf, Vector3(x0, y, z1), Vector3(x1, y, z1), Vector3(x1, y, z0), Vector3(x0, y, z0), Vector3.DOWN, col, fin, seed_v)


static func _emit_quad_xf(st: SurfaceTool, xf: Transform3D, tl: Vector3, tr: Vector3, br: Vector3, bl: Vector3,
		normal: Vector3, col: Color, fin: float, seed_v: float) -> void:
	var n := (xf.basis * normal).normalized()
	_emit_quad_world(st, xf * tl, xf * tr, xf * br, xf * bl, n, col, fin, seed_v)


static func _emit_quad_world(st: SurfaceTool, vtl: Vector3, vtr: Vector3, vbr: Vector3, vbl: Vector3,
		normal: Vector3, col: Color, fin: float, seed_v: float) -> void:
	var uv2 := Vector2(fin / 16.0, seed_v)
	st.set_color(col)
	st.set_normal(normal)
	st.set_uv2(uv2)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(vtl)
	st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(vtr)
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(vbr)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(vtl)
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(vbr)
	st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(vbl)


static func _tri_xf(st: SurfaceTool, xf: Transform3D, a: Vector3, b: Vector3, c: Vector3,
		normal: Vector3, col: Color, fin: float, seed_v: float) -> void:
	var n := (xf.basis * normal).normalized()
	var uv2 := Vector2(fin / 16.0, seed_v)
	st.set_color(col)
	st.set_normal(n)
	st.set_uv2(uv2)
	st.set_uv(Vector2(0.5, 0.5)); st.add_vertex(xf * a)
	st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(xf * b)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(xf * c)


static func _label(parent: Node3D, text: String, pos: Vector3, rot_y: float, width_m: float,
		col: Color, font: Font, far: float, outline := 4, outline_col := Color("181512")) -> Label3D:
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
