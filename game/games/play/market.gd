extends "res://games/stage.gd"
## Market Rush: Saturday Market on Greenville's Main Street. Fill your stall's 3D order board before the other team does.
const HALF := Vector2(9.6, 5.8)           # playable Main Street bounds (x to stalls, z front/back)
const STALL_X := 8.05                     # front edge of each team's counter
const ITEM_LIMIT_X := STALL_X - 0.55      # where produce touches the counter
const STALL_Z := -0.55                    # center z of both stalls
const STALL_W := 4.4                      # counter width along z
const ISLAND_R := Vector2(1.38, 2.15)     # central crate island footprint
const KINDS := ["peach", "tomato", "corn", "melon", "carrot", "bread"]
const GOLD_PEACH := "gold_peach"

# Produce metadata: [art_name, color, radius, heavy, points, fallback_scale]
const PROD := {
	"peach":      ["produce_peach",  Color("f49365"), 0.34, false, 1, 1.0],
	"tomato":     ["produce_tomato", Color("df4938"), 0.32, false, 1, 1.0],
	"corn":       ["produce_corn",   Color("f2c641"), 0.34, false, 1, 1.0],
	"melon":      ["produce_melon",  Color("3d7a3a"), 0.50, true,  2, 1.18],
	"carrot":     ["produce_carrot", Color("ea7628"), 0.32, false, 1, 1.12],
	"bread":      ["produce_bread",  Color("d29752"), 0.36, false, 1, 1.05],
	"gold_peach": ["produce_peach",  Color("ffd74d"), 0.38, false, 3, 1.18],
}

# Item states
enum { ON_CRATE, LOOSE, CARRIED, THROWN, DELIVERY }

var _prod_meshes := {}                    # kind -> ArrayMesh (cached fallback)
var _glow_ring_mesh: Mesh
var _shadow_mesh: Mesh
var _mat_shadow: StandardMaterial3D
var _mat_gold_ring: StandardMaterial3D
var _mat_gold_peach: StandardMaterial3D
var _mat_team_ring := []                  # [blue, gold]
var _mat_slot_open: StandardMaterial3D
var _mat_slot_done: StandardMaterial3D
var _mat_warn: StandardMaterial3D

var _crates := []                         # Array[Vector3]: top-center world spots of central island crates
var _stalls := []                         # per team 0..1: {root, board_slots, counter_slots, customer, customer_anim, customer_pos, customer_happy, bell_node, bell_t, order, filled, order_num, celebrate_t}
var _items := []                          # Array[Dictionary]: {id, kind, state, pos, vel, rot, node, ring, shadow, holder, thrower, throw_team, crate_idx, age, no_catch_t}
var _next_item_id := 1
var _carrying := {}                       # seat id -> item dict or null
var _slip := {}                           # seat id -> s left of puddle slip
var _bump_cd := {}                        # seat id -> s until next bump
var _throw_anim := {}                     # seat id -> s left of throw pose

# Delivery bike
var _bike: Node3D
var _bike_pos := Vector3(-4.5, 0.0, -4.75)
var _bike_dir := 1.0
var _bike_t := 0.0
var _spawn_cd := 0.8
var _gold_cd := 4.0
var _golden_on := false

# Street obstacles
var _puddles := []                        # Array[Vector3]
var _planters := []                       # Array[Vector3] (for AI avoidance)
var _dog: Node3D
var _dog_pos := Vector3(0.0, 0.0, 3.2)
var _dog_yaw := 0.0
var _dog_t := 0.0
var _dog_hop := 0.0

var _cart: Node3D
var _cart_pos := Vector3(-4.5, 0.0, -3.5)
var _cart_dir := 1.0
var _cart_lane := -1.0                    # flips between -4.5 and +4.5
var _cart_t := 0.0
var _cart_wheels := []

# 25 s recurring street crossing event (Stroller Parade / Greenville Trolley)
var _next_event_t := 25.0
var _event_count := 0
var _event_kind := 0                      # 0 = none, 1 = stroller parade, 2 = trolley
var _event_phase := 0                     # 0 = idle, 1 = warning, 2 = crossing
var _event_timer := 0.0
var _trolley: Node3D
var _trolley_x := -26.0
var _strollers := []                      # Array[{root, walker, anim, x, z}]
var _warn_trolley: MeshInstance3D
var _warn_stroller := []

# AI memory
var _mind := {}                           # seat id -> {t, target_item, to, avoid_t}

func build():
	# Crisp, warm Saturday morning sunlight on Main Street
	light(Color("9ad0ec"), Color("ffe9c2"), Vector3(-42, -38, 0), 1.24, 0.72, Color("f6e7cb"))
	_init_shared_materials()
	_build_produce_meshes()
	_build_street_and_edges()
	_build_central_island()
	_build_stalls()
	_build_obstacles()
	_build_delivery_bike()
	_build_event_props()
	_setup_guests()
	_populate_opening_market()

	cam = preload("res://games/cam.gd").new()
	cam.pitch = 43.0
	cam.near_d = 14.4
	cam.far_d = 24.8
	cam.margin = 1.35
	cam.lift = 1.0
	cam.limit = Rect2(-2.6, -1.6, 5.2, 3.2)
	add_child(cam)
	cam.current = true

func _init_shared_materials():
	_glow_ring_mesh = KIT.ring(0.46, 0.055)
	_shadow_mesh = KIT.pillar(0.38, 0.015, 0.38, 16)
	_mat_shadow = KIT.mat(Color(0.12, 0.09, 0.07, 0.34), 1.0)
	_mat_gold_ring = KIT.mat(Color("ffdf64"), 0.4, 0.95)
	_mat_gold_peach = StandardMaterial3D.new()
	_mat_gold_peach.albedo_color = Color("ffd94a")
	_mat_gold_peach.metallic = 0.45
	_mat_gold_peach.roughness = 0.24
	_mat_gold_peach.emission_enabled = true
	_mat_gold_peach.emission = Color("ffbb1c")
	_mat_gold_peach.emission_energy_multiplier = 0.85
	_mat_gold_peach.rim_enabled = true
	_mat_gold_peach.rim = 0.45
	_mat_gold_peach.rim_tint = 0.3
	_mat_team_ring = [
		KIT.mat(KIT.TEAM[0].lightened(0.2), 0.5, 0.65),
		KIT.mat(KIT.TEAM[1].lightened(0.2), 0.5, 0.65),
	]
	_mat_slot_open = KIT.mat(Color("f5ebd4"), 0.85)
	_mat_slot_done = KIT.mat(Color("6cb958"), 0.65, 0.35)
	_mat_warn = KIT.mat(Color("f5b935", 0.72), 0.5, 0.55)

func _build_street_and_edges():
	# Wide warm sandstone sidewalk base (no world edge anywhere)
	KIT.put(self, KIT.flat(Vector2(170, 120)), Vector3(0, -0.04, -10), KIT.ground(Color("ccbca0"), Color("bda98b"), 0.0, 0.9)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Main Street roadway: calm medium warm asphalt so guests & produce pop effortlessly
	KIT.put(self, KIT.flat(Vector2(64, 12.6)), Vector3(0, 0.0, 0.0), KIT.ground(Color("8a847c"), Color("7e7971"), 0.0, 0.75)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Floor collision
	KIT.solid(self, KIT.box_shape(Vector3(60, 1.0, 40)), Vector3(0, -0.5, 0))

	# Warm brick sidewalks north & south + behind stalls
	var brick := KIT.ground(Color("c48d6b"), Color("b27b5c"), 0.0, 1.2)
	KIT.put(self, KIT.flat(Vector2(64, 11.0)), Vector3(0, 0.06, -11.8), brick).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	KIT.put(self, KIT.flat(Vector2(64, 9.0)), Vector3(0, 0.06, 10.8), brick).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Raised stone curb edging north & south
	var curb_c := Color("d6cbb9")
	KIT.put(self, KIT.box(Vector3(64, 0.14, 0.42), 0.04), Vector3(0, 0.07, -6.3), curb_c)
	KIT.put(self, KIT.box(Vector3(64, 0.14, 0.42), 0.04), Vector3(0, 0.07, 6.3), curb_c)

	# Subtle cream crosswalk bars at far road edges + north lane dashes (merged into 1 draw call!)
	var chalk_st := SurfaceTool.new()
	chalk_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var chalk_c := Color("ebe3cf")
	for sx in [-11.4, 11.4]:
		for i in 5:
			_add_lump(chalk_st, KIT.box(Vector3(1.4, 0.02, 0.46), 0.005), Transform3D(Basis(), Vector3(sx, 0.01, -4.4 + i * 2.2)), chalk_c, chalk_c, 1.0)
	for dx in [-6.8, -3.4, 3.4, 6.8]:
		_add_lump(chalk_st, KIT.box(Vector3(1.1, 0.02, 0.16), 0.005), Transform3D(Basis(), Vector3(dx, 0.01, -4.75)), chalk_c, chalk_c, 1.0)
	var markings := KIT.put(self, chalk_st.commit(), Vector3.ZERO, KIT.paint())
	markings.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Embedded steel trolley rails along the front lane (z = +3.9, 1 merged mesh!)
	var rail_st := SurfaceTool.new()
	rail_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for dz in [-0.72, 0.72]:
		_add_lump(rail_st, KIT.box(Vector3(62, 0.024, 0.09), 0.008), Transform3D(Basis(), Vector3(0, 0.008, 3.9 + dz)), Color("545250"), Color("6c6a67"), 0.5)
	var rails := KIT.put(self, rail_st.commit(), Vector3.ZERO, KIT.paint())
	rails.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Team-colored woven market runner mats in front of each stall (instant team readability!)
	for team in 2:
		var sx := -1.0 if team == 0 else 1.0
		var tc: Color = KIT.TEAM[team]
		var mat_bg := KIT.put(self, KIT.box(Vector3(2.1, 0.025, STALL_W + 0.45), 0.01), Vector3(sx * (STALL_X - 1.15), 0.012, STALL_Z), tc.lerp(KIT.OAT, 0.45))
		mat_bg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var trim := KIT.put(self, KIT.box(Vector3(0.20, 0.032, STALL_W + 0.50), 0.01), Vector3(sx * (STALL_X - 2.1), 0.015, STALL_Z), tc)
		trim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Invisible perimeter walls keeping players cleanly on the market street
	KIT.solid(self, KIT.box_shape(Vector3(30, 5, 1.0)), Vector3(0, 2.5, -HALF.y - 0.5))
	KIT.solid(self, KIT.box_shape(Vector3(30, 5, 1.0)), Vector3(0, 2.5, HALF.y + 0.5))
	KIT.solid(self, KIT.box_shape(Vector3(1.0, 5, 16)), Vector3(-HALF.x - 0.5, 2.5, 0))
	KIT.solid(self, KIT.box_shape(Vector3(1.0, 5, 16)), Vector3(HALF.x + 0.5, 2.5, 0))

	# ---- Charming Greenville Main Street Backdrop (dense at edges, calm in play area) ----
	# North sidewalk market tents (framing the central delivery lane)
	var tent_specs := [
		[-11.8, -8.5, 0.08, 1],
		[-7.9,  -8.4, -0.05, 2],
		[-4.0,  -8.6, 0.04, 3],
		[4.0,   -8.6, -0.04, 4],
		[7.9,   -8.4, 0.06, 5],
		[11.8,  -8.5, -0.07, 6],
	]
	for t in tent_specs:
		_no_shadow(KIT.model(self, "props/market_tent_%d.glb" % t[3], Vector3(t[0], 0.06, t[1]), t[2], 0.96))

	# Side-edge tents & food trucks extending off-frame so edges feel genuinely rich
	_no_shadow(KIT.model(self, "props/food_truck_1.glb", Vector3(-15.5, 0.06, -9.8), 1.35, 0.92))
	_no_shadow(KIT.model(self, "props/food_truck_2.glb", Vector3(15.5, 0.06, -9.8), -1.35, 0.92))
	_no_shadow(KIT.model(self, "props/market_tent_7.glb", Vector3(-13.2, 0.0, -0.2), PI * 0.5, 0.95))
	_no_shadow(KIT.model(self, "props/market_tent_2.glb", Vector3(13.2, 0.0, -0.2), -PI * 0.5, 0.95))

	# Main Street lamp posts (LOD1 for lean draw calls) & central bench along the north curb
	for lx in [-13.4, -5.9, 5.9, 13.4]:
		_no_shadow(KIT.model(self, "props/lamp_post_main_st_lod1.glb", Vector3(lx, 0.06, -6.75), 0.0, 0.92))
	_no_shadow(KIT.model(self, "props/bench.glb", Vector3(0.0, 0.06, -7.25), 0.0, 0.95))
	_no_shadow(KIT.model(self, "vehicles/trolley_stop_lod1.glb", Vector3(-12.2, 0.06, 6.85), PI, 0.95))
	_no_shadow(KIT.model(self, "vehicles/trolley_stop_lod1.glb", Vector3(12.2, 0.06, 6.85), PI, 0.95))

	# Festive Saturday Market bunting strung between lamp posts
	KIT.bunting(self, Vector3(-13.4, 4.3, -6.75), Vector3(-5.9, 4.3, -6.75), [KIT.TEAM[0], KIT.PAPER, KIT.HONEY, KIT.RUST], 0.72)
	KIT.bunting(self, Vector3(-5.9, 4.3, -6.75), Vector3(5.9, 4.5, -6.75), [KIT.HONEY, KIT.RUST, KIT.MOSS, KIT.PAPER, KIT.TEAL], 0.92)
	KIT.bunting(self, Vector3(5.9, 4.3, -6.75), Vector3(13.4, 4.3, -6.75), [KIT.TEAM[1], KIT.PAPER, KIT.MOSS, KIT.RUST], 0.72)

	# Historic Greenville Main Street Storefronts (LOD1 keeps tris/draws super lean at 60fps!)
	var facades := [
		["buildings/storefront_brick_2f_lod1.glb",   -20.5, -18.8, 0.0],
		["buildings/storefront_painted_2f_lod1.glb", -12.2, -19.2, 0.0],
		["buildings/storefront_brick_2f_lod1.glb",    -4.0, -19.2, 0.0],
		["buildings/storefront_stone_2f_lod1.glb",     4.2, -19.2, 0.0],
		["buildings/storefront_brick_3f_lod1.glb",    12.4, -19.2, 0.0],
		["buildings/storefront_painted_2f_lod1.glb",  20.6, -19.2, 0.0],
		["buildings/storefront_brick_2f_lod1.glb",   -22.5, -8.5, PI * 0.5],
		["buildings/storefront_stone_2f_lod1.glb",    22.5, -8.5, -PI * 0.5],
	]
	for f in facades:
		_no_shadow(KIT.model(self, f[0], Vector3(f[1], 0.06, f[2]), f[3], 1.0))

	# Leafy Main Street trees framing the avenue (no empty gaps even from angled close-ups!)
	var tree_spots := [
		[-16.0, -13.2, 6.2, 0], [-9.8, -12.6, 5.4, 1], [-1.8, -12.2, 5.8, 2],
		[2.0, -12.4, 5.6, 3], [9.8, -12.6, 5.5, 0], [16.2, -13.2, 6.4, 2],
		[-17.2, -3.5, 5.8, 2], [17.2, -3.5, 5.8, 1],
		[-16.8, 3.8, 5.4, 1], [16.8, 3.8, 5.4, 3],
		[-14.2, 8.2, 4.8, 2], [14.2, 8.2, 4.8, 0],
	]
	for tr in tree_spots:
		KIT.tree(self, Vector3(tr[0], 0.06, tr[1]), tr[2], tr[3], tr[3] == 3)
	for bx in [-15.2, -7.8, 7.8, 15.2]:
		KIT.bush(self, Vector3(bx, 0.06, 7.6), 0.78, int(absf(bx)))
	# Low planters and benches along the south sidewalk (pulled slightly south so they frame the bottom cleanly)
	_no_shadow(KIT.model(self, "props/bench.glb", Vector3(-6.8, 0.06, 7.85), PI, 0.92))
	_no_shadow(KIT.model(self, "props/bench.glb", Vector3(6.8, 0.06, 7.85), PI, 0.92))
	_no_shadow(KIT.model(self, "props/sidewalk_planter.glb", Vector3(-2.4, 0.06, 7.95), 0.0, 0.78))
	_no_shadow(KIT.model(self, "props/sidewalk_planter.glb", Vector3(2.4, 0.06, 7.95), 0.0, 0.78))

	# Cheering Saturday Market shoppers standing cleanly on the sidewalk beside the tents (zero bench clipping!)
	crowd([Vector3(-9.8, 0.06, -7.25), Vector3(-2.4, 0.06, -7.45), Vector3(2.4, 0.06, -7.45), Vector3(9.8, 0.06, -7.25)], Vector3(0, 0, 2), false)

func _no_shadow(n: Node3D) -> Node3D:
	if n:
		for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return n

func _build_central_island():
	# Low warm cobblestone island median in the center of Main Street
	var pad := KIT.put(self, KIT.box(Vector3(ISLAND_R.x * 2.0, 0.14, ISLAND_R.y * 2.0), 0.05), Vector3(0, 0.07, -0.55), Color("d5c7ad"))
	pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var inner := KIT.put(self, KIT.box(Vector3(ISLAND_R.x * 1.84, 0.16, ISLAND_R.y * 1.84), 0.04), Vector3(0, 0.08, -0.55), Color("b79d7b"))
	inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Keep players walking around the crate tables cleanly (solid inner collider slightly smaller so pickup feels generous)
	KIT.solid(self, KIT.box_shape(Vector3(ISLAND_R.x * 1.45, 1.4, ISLAND_R.y * 1.55)), Vector3(0, 0.7, -0.55))

	# 6 wooden peach crates arranged in a tidy 2x3 market display
	var crate_mesh := _make_crate_mesh()
	var offsets := [
		Vector3(-0.56, 0.14, -1.75), Vector3(0.56, 0.14, -1.75),
		Vector3(-0.56, 0.14, -0.55), Vector3(0.56, 0.14, -0.55),
		Vector3(-0.56, 0.14,  0.65), Vector3(0.56, 0.14,  0.65),
	]
	for o in offsets:
		var c_node := KIT.own(self, "peach_crate", o, 0.0, 0.95)
		if c_node == null:
			KIT.put(self, crate_mesh, o + Vector3.UP * 0.28, KIT.paint())
		_crates.append(o + Vector3.UP * 0.68)

	# Cute little central wooden market umbrella/sign post in the very middle? Keep it clean so nothing blocks sightlines!

func _build_stalls():
	for team in 2:
		var sx := -1.0 if team == 0 else 1.0
		var tc: Color = KIT.TEAM[team]
		var root := Node3D.new()
		root.position = Vector3(sx * (STALL_X + 0.65), 0.0, STALL_Z)
		add_child(root)

		# Wooden market counter (front faces toward center of street)
		var counter_w := STALL_W
		var counter_d := 1.25
		var counter_h := 1.02
		KIT.block(self, Vector3(counter_d, counter_h, counter_w), Vector3(sx * (STALL_X + 0.65), 0.0, STALL_Z), Color("c48f58"))
		# Cream butcher-block countertop with rounded edge
		KIT.put(root, KIT.box(Vector3(counter_d + 0.16, 0.12, counter_w + 0.16), 0.04), Vector3(0, counter_h + 0.04, 0), KIT.PAPER)
		# Team-colored front apron panel on the counter
		KIT.put(root, KIT.box(Vector3(0.08, 0.64, counter_w - 0.35), 0.02), Vector3(-sx * (counter_d * 0.5 + 0.02), 0.50, 0), tc)
		# Corner wooden awning posts
		for sz in [-1.0, 1.0]:
			KIT.put(root, KIT.pillar(0.085, 2.85), Vector3(sx * 0.45, 0.0, sz * (counter_w * 0.46)), Color("7d5536"))
			KIT.put(root, KIT.pillar(0.075, 2.65), Vector3(-sx * 0.45, 0.0, sz * (counter_w * 0.46)), Color("7d5536"))

		# Striped team awning canopy (tilted slightly toward street, tall enough to never block view)
		var awning := _make_awning_mesh(counter_w + 0.45, 1.85, tc, KIT.PAPER)
		var aw_node := KIT.put(root, awning, Vector3(0.0, 2.75, 0.0), KIT.paint())
		aw_node.rotation.y = 0.0 if team == 0 else PI

		# Brass service bell sitting cleanly inside the front corner of the counter (clear of post!)
		var bell := Node3D.new()
		bell.position = Vector3(-sx * 0.42, counter_h + 0.11, counter_w * 0.34)
		root.add_child(bell)
		KIT.put(bell, KIT.pillar(0.15, 0.05), Vector3.ZERO, KIT.INK)
		KIT.put(bell, KIT.ball(0.12), Vector3(0, 0.07, 0), Color("f2c249"))
		KIT.put(bell, KIT.pillar(0.032, 0.06), Vector3(0, 0.17, 0), KIT.PAPER)

		# 3 Counter delivery trays where delivered items visibly sit!
		var counter_slots := []
		for i in 3:
			var cz := -1.25 + i * 1.25
			var tray := KIT.put(root, KIT.box(Vector3(0.78, 0.06, 0.88), 0.02), Vector3(-sx * 0.06, counter_h + 0.12, cz), Color("966537"))
			tray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var item_mount := Node3D.new()
			item_mount.position = Vector3(-sx * 0.06, counter_h + 0.36, cz)
			root.add_child(item_mount)
			counter_slots.append({"tray": tray, "mount": item_mount, "world": root.position + item_mount.position})

		# ---- Elevated 3D Order Board (tilted UP toward the 43° camera so 3D produce reads huge & clear!) ----
		var board_root := Node3D.new()
		board_root.position = Vector3(-sx * 0.20, 3.50, -0.05)
		board_root.rotation.y = 0.36 if team == 0 else -0.36
		board_root.rotation.x = -0.34
		root.add_child(board_root)

		# Warm wooden signboard backing + team header trim
		KIT.put(board_root, KIT.box(Vector3(3.06, 1.26, 0.18), 0.06), Vector3.ZERO, Color("5a3b27"))
		KIT.put(board_root, KIT.box(Vector3(2.88, 1.08, 0.12), 0.04), Vector3(0, 0, 0.06), Color("303a32"))
		KIT.put(board_root, KIT.box(Vector3(3.10, 0.22, 0.22), 0.05), Vector3(0, 0.64, 0.02), tc)

		# 3 visual 3D order slots on the signboard (pure 3D models, zero text, pulled well forward!)
		var board_slots := []
		for i in 3:
			var slot_root := Node3D.new()
			slot_root.position = Vector3(-0.92 + i * 0.92, -0.02, 0.15)
			board_root.add_child(slot_root)
			var disc := KIT.put(slot_root, KIT.pillar(0.41, 0.05, 0.41, 20), Vector3.ZERO, _mat_slot_open, Vector3(PI * 0.5, 0, 0))
			disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var holder := Node3D.new()
			holder.position = Vector3(0, 0, 0.40)
			slot_root.add_child(holder)
			# Golden checkmark star shown once that slot is filled
			var check := _make_check_mesh()
			var check_node := KIT.put(slot_root, check, Vector3(0, 0, 0.32), KIT.paint())
			check_node.visible = false
			board_slots.append({"root": slot_root, "disc": disc, "holder": holder, "check": check_node})

		# Happy Market Customer standing right beside the north corner of the counter (clearly visible!)
		var cust_pos := Vector3(sx * (STALL_X + 0.10), 0.0, STALL_Z - STALL_W * 0.5 - 0.88)
		var cust_data := _spawn_customer(cust_pos, -sx * 0.7, 6100 + team * 97)

		_stalls.append({
			"team": team,
			"sx": sx,
			"root": root,
			"counter_front_x": sx * (STALL_X - 0.1),
			"board_slots": board_slots,
			"counter_slots": counter_slots,
			"bell": bell,
			"bell_t": 0.0,
			"customer": cust_data[0],
			"customer_anim": cust_data[1],
			"customer_base": cust_pos,
			"customer_seed": 6100 + team * 97,
			"happy_t": 0.0,
			"order": [],
			"filled": [],
			"order_num": 0,
		})

func _spawn_customer(at: Vector3, face_x: float, seed_id: int) -> Array:
	var r: Node3D = PLAYER.wardrobe_rider(preload("res://games/crew.gd").chance(seed_id), true, false)
	r.position = at
	r.rotation.y = atan2(-face_x, -0.55)
	r.scale = Vector3.ONE * 1.18
	add_child(r)
	for m: MeshInstance3D in r.find_children("*", "MeshInstance3D", true, false):
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var an: AnimationPlayer = r.find_children("*", "AnimationPlayer", true, false)[0]
	for c in ["idle", "wave"]:
		if an.has_animation(c): an.get_animation(c).loop_mode = Animation.LOOP_LINEAR
	an.play("idle")
	return [r, an]

func _build_obstacles():
	# 1) Two symmetrical organic morning puddles in the market lanes (merged into 2 lean draw calls!)
	var water_mat := KIT.water(Vector2(0.08, 0.05), 0.25)
	_puddles = [Vector3(-4.1, 0.0, 1.75), Vector3(4.1, 0.0, -2.35)]
	var lobes := [[Vector3.ZERO, 0.96], [Vector3(0.55, 0, 0.28), 0.62], [Vector3(-0.52, 0, -0.22), 0.56]]
	var pud_st := SurfaceTool.new()
	var rim_st := SurfaceTool.new()
	pud_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	rim_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in _puddles:
		for l in lobes:
			_add_lump(rim_st, KIT.pillar(l[1] + 0.10, 0.014, l[1] + 0.10, 20), Transform3D(Basis(), p + l[0] + Vector3.UP * 0.004), Color("56646a"), Color("56646a"), 1.0)
			_add_lump(pud_st, KIT.pillar(l[1], 0.018, l[1], 20), Transform3D(Basis(), p + l[0] + Vector3.UP * 0.008), Color.WHITE, Color.WHITE, 1.0)
	KIT.put(self, rim_st.commit(), Vector3.ZERO, KIT.mat(Color("56646a", 0.48), 0.9)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	KIT.put(self, pud_st.commit(), Vector3.ZERO, water_mat).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# 2) Two charming Greenville sidewalk planters dividing the lanes cleanly (you run around or throw OVER!)
	_planters = [Vector3(-4.1, 0.0, -2.35), Vector3(4.1, 0.0, 1.75)]
	for p in _planters:
		var pl := KIT.model(self, "props/sidewalk_planter.glb", p, 0.0, 0.74)
		if pl == null:
			KIT.put(self, KIT.box(Vector3(1.55, 0.85, 0.92), 0.08), p + Vector3.UP * 0.42, Color("a56345"))
		KIT.solid(self, KIT.box_shape(Vector3(1.60, 1.8, 0.94)), p + Vector3.UP * 0.9)

	# 3) Friendly trotting market dog (Greenville's beloved Boykin/Corgi!)
	_dog = KIT.model(self, "wildlife/dog_corgi.glb", _dog_pos, 0.0, 1.45)
	if _dog == null:
		_dog = Node3D.new()
		KIT.put(_dog, KIT.box(Vector3(0.42, 0.42, 0.8), 0.14), Vector3(0, 0.32, 0), Color("d48844"))
		add_child(_dog)
	_dog.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON

	# 4) Charming wooden rolling produce cart shuttling cleanly along the street lanes
	_cart = Node3D.new()
	_cart.position = _cart_pos
	_cart.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	add_child(_cart)
	KIT.put(_cart, KIT.box(Vector3(1.05, 0.52, 1.55), 0.06), Vector3(0, 0.62, 0), Color("b87d48"))
	KIT.put(_cart, KIT.box(Vector3(0.92, 0.16, 1.42), 0.04), Vector3(0, 0.90, 0), Color("e6c88a"))
	# Decorative produce models piled cleanly inside the rolling cart
	var c_tom := _make_produce_visual("tomato", 0.72)
	c_tom.position = Vector3(-0.20, 1.08, -0.28)
	_cart.add_child(c_tom)
	var c_corn := _make_produce_visual("corn", 0.75)
	c_corn.position = Vector3(0.20, 1.12, 0.05)
	c_corn.rotation.z = -0.35
	_cart.add_child(c_corn)
	var c_mel := _make_produce_visual("melon", 0.64)
	c_mel.position = Vector3(-0.08, 1.10, 0.34)
	_cart.add_child(c_mel)
	# Handle bar
	KIT.put(_cart, KIT.pillar(0.04, 0.95), Vector3(-0.46, 0.72, -0.78), Color("6b4a33"), Vector3(0, 0, -PI * 0.5))
	# Spoked wheels
	for sx in [-0.58, 0.58]:
		for sz in [-0.46, 0.46]:
			var w := KIT.put(_cart, KIT.pillar(0.28, 0.10, 0.28, 16), Vector3(sx, 0.28, sz), Color("4a3525"), Vector3(0, 0, PI * 0.5))
			_cart_wheels.append(w)

func _build_delivery_bike():
	_bike = Node3D.new()
	_bike.position = _bike_pos
	_bike.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	add_child(_bike)
	var trishaw := KIT.model(_bike, "vehicles/trishaw.glb", Vector3.ZERO, 0.0, 1.05)
	if trishaw == null:
		KIT.put(_bike, KIT.box(Vector3(1.3, 0.9, 2.2), 0.12), Vector3(0, 0.55, 0), KIT.RUST)
	# Cheerful delivery cyclist sitting on the cargo bike
	var rider: Node3D = PLAYER.wardrobe_rider(preload("res://games/crew.gd").chance(7721), true, false)
	rider.position = Vector3(0, 0.28, -0.25)
	rider.rotation.y = PI
	_bike.add_child(rider)
	for m: MeshInstance3D in rider.find_children("*", "MeshInstance3D", true, false):
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var an: AnimationPlayer = rider.find_children("*", "AnimationPlayer", true, false)[0]
	if an.has_animation("pedal"):
		an.get_animation("pedal").loop_mode = Animation.LOOP_LINEAR
		an.play("pedal")
	elif an.has_animation("sit"):
		an.get_animation("sit").loop_mode = Animation.LOOP_LINEAR
		an.play("sit")
	# Colorful produce nestled cheerfully in the trishaw's passenger basket (no clipping!)
	var cargo_specs := [["peach", Vector3(-0.20, 0.66, -0.52), 0.72], ["tomato", Vector3(0.20, 0.66, -0.56), 0.70], ["corn", Vector3(0.0, 0.78, -0.44), 0.74]]
	for cs in cargo_specs:
		var pv := _make_produce_visual(cs[0], cs[2])
		pv.position = cs[1]
		_bike.add_child(pv)

func _build_event_props():
	# Greenville Trolley (waits off-screen until the 50s crossing!)
	_trolley = KIT.model(self, "vehicles/trolley.glb", Vector3(-30.0, 0.0, 3.9), PI * 0.5, 0.84)
	if _trolley == null:
		_trolley = Node3D.new()
		KIT.put(_trolley, KIT.box(Vector3(2.4, 2.6, 7.0), 0.16), Vector3(0, 1.4, 0), Color("b8382c"))
		_trolley.position = Vector3(-30.0, 0.0, 3.9)
		_trolley.rotation.y = PI * 0.5
		add_child(_trolley)
	_trolley.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	_trolley.visible = false

	# Flashing warning strip along the trolley lane
	_warn_trolley = KIT.put(self, KIT.flat(Vector2(22.0, 2.5)), Vector3(0, 0.025, 3.9), _mat_warn)
	_warn_trolley.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_warn_trolley.visible = false

	# Stroller Parade: 4 parents pushing strollers symmetrically down clear aisles (never clipping planters!)
	var parade_xs := [-5.7, -2.35, 2.35, 5.7]
	for i in parade_xs.size():
		var st_root := Node3D.new()
		st_root.position = Vector3(parade_xs[i], 0.0, -14.0)
		st_root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
		st_root.visible = false
		st_root.process_mode = Node.PROCESS_MODE_DISABLED
		add_child(st_root)
		var st_m := _no_shadow(KIT.model(st_root, "props/stroller_lod1.glb", Vector3(0, 0, 0.45), 0.0, 1.15))
		if st_m == null:
			KIT.put(st_root, KIT.box(Vector3(0.65, 0.9, 0.9), 0.1), Vector3(0, 0.5, 0.45), KIT.TEAL)
		var walker: Node3D = PLAYER.wardrobe_rider(preload("res://games/crew.gd").chance(8300 + i * 53), true, false)
		walker.position = Vector3(0, 0, -0.45)
		walker.rotation.y = PI
		walker.scale = Vector3.ONE * 1.12
		st_root.add_child(walker)
		for m: MeshInstance3D in walker.find_children("*", "MeshInstance3D", true, false):
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var an: AnimationPlayer = walker.find_children("*", "AnimationPlayer", true, false)[0]
		for c in ["walk", "idle"]:
			if an.has_animation(c): an.get_animation(c).loop_mode = Animation.LOOP_LINEAR
		if an.has_animation("walk"): an.play("walk")
		_strollers.append({"root": st_root, "x": parade_xs[i], "z": -14.0, "anim": an})

	for sx in [-5.7, -2.35, 2.35, 5.7]:
		var w := KIT.put(self, KIT.flat(Vector2(1.4, 12.0)), Vector3(sx, 0.025, 0.0), _mat_warn)
		w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		w.visible = false
		_warn_stroller.append(w)

func _setup_guests():
	guests([Vector3.ZERO])
	var team_spots := [
		Vector3(5.6, 0.02, -1.4), Vector3(5.6, 0.02, 0.6), Vector3(4.8, 0.02, -3.1),
		Vector3(4.8, 0.02, 2.3), Vector3(6.4, 0.02, -2.9), Vector3(6.4, 0.02, 2.1),
	]
	var count := [0, 0]
	for s in seats:
		var idx: int = count[s.team]
		count[s.team] += 1
		var base: Vector3 = team_spots[idx % team_spots.size()]
		var sx := -1.0 if s.team == 0 else 1.0
		av[s.id].place(Vector3(base.x * sx, 0.02, base.z), -PI * 0.5 if s.team == 0 else PI * 0.5)
		_carrying[s.id] = null
		_slip[s.id] = 0.0
		_bump_cd[s.id] = 0.0
		_throw_anim[s.id] = 0.0

func _populate_opening_market():
	# Show each team's opening 2-item 3D order board & stock the 6 central crates right during the 3-2-1 countdown!
	for team in 2:
		_new_order(team, true)
	var want := []
	for team in 2:
		for k in _stalls[team].order:
			want.append(k)
	for ci in _crates.size():
		var kind: String = want[ci] if ci < want.size() else KINDS[rng.randi() % KINDS.size()]
		_spawn_item_on_crate(kind, ci)

func start():
	pass

# ---- Orders & Scoring ----
func _new_order(team: int, first := false):
	var st: Dictionary = _stalls[team]
	st.order_num += 1
	# Mix of 2-item and 3-item orders; first order is a snappy 2-item warm-up
	var count := 2 if first else (3 if rng.randf() < 0.58 else 2)
	var order := []
	var pool := KINDS.duplicate()
	for i in count:
		# Don't ask for more than one heavy melon per order
		var k: String = pool[rng.randi() % pool.size()]
		if k == "melon" and "melon" in order:
			k = KINDS[rng.randi() % 3]
		order.append(k)
	st.order = order
	st.filled = []
	for i in count: st.filled.append(false)
	_refresh_stall_visuals(team)

func _refresh_stall_visuals(team: int):
	var st: Dictionary = _stalls[team]
	var n: int = st.order.size()
	# Center 2 or 3 slots cleanly on the order board
	var xs := [-0.54, 0.54] if n == 2 else [-0.92, 0.0, 0.92]
	for i in 3:
		var bslot: Dictionary = st.board_slots[i]
		var cslot: Dictionary = st.counter_slots[i]
		for c in bslot.holder.get_children(): c.queue_free()
		for c in cslot.mount.get_children(): c.queue_free()
		if i < n:
			bslot.root.visible = true
			bslot.root.position.x = xs[i]
			var k: String = st.order[i]
			var done: bool = st.filled[i]
			bslot.disc.material_override = _mat_slot_done if done else _mat_slot_open
			bslot.check.visible = done
			if not done:
				var m := _make_produce_visual(k, 1.24)
				if k == "carrot": m.rotation.z = 0.42
				bslot.holder.add_child(m)
			else:
				var cm := _make_produce_visual(k, 1.05)
				cslot.mount.add_child(cm)
		else:
			bslot.root.visible = false

func _team_wants(team: int, kind: String) -> int:
	var st: Dictionary = _stalls[team]
	# Exact match first
	for i in st.order.size():
		if not st.filled[i] and st.order[i] == kind:
			return i
	# Golden Peach is a wild delicacy: fits any open slot (or scores standalone even if all filled)!
	if kind == GOLD_PEACH:
		for i in st.order.size():
			if not st.filled[i]:
				return i
		return 0
	return -1

func _deliver_item(team: int, it: Dictionary, by_throw := false) -> bool:
	var slot_idx := _team_wants(team, it.kind)
	if slot_idx < 0:
		return false
	var st: Dictionary = _stalls[team]
	var pts: int = PROD[it.kind][4]
	var is_gold: bool = it.kind == GOLD_PEACH
	var is_melon: bool = it.kind == "melon"
	var at: Vector3 = st.counter_slots[mini(slot_idx, 2)].world + Vector3.UP * 0.7

	team_point(team, pts)
	st.bell_t = 0.55
	if slot_idx < st.filled.size():
		st.filled[slot_idx] = true

	var all_done := true
	for f in st.filled:
		if not f: all_done = false; break

	if all_done:
		var bonus := 2 if st.order.size() <= 2 else 4
		team_point(team, bonus)
		st.happy_t = 2.0
		st.customer_anim.play("wave", 0.15)
		sound("coin", at, 0.0, 1.25 if is_gold else 1.08)
		sound("yes", at, 0.0, 1.08)
		confetti(at + Vector3.UP * 0.8, 42, 3.2)
		pop("Order! +%d" % (pts + bonus), at + Vector3.UP * 0.95, KIT.GOLD, 82)
		cheer_crowd(1.8)
		shake(0.16)
	elif is_gold:
		sound("coin", at, 0.0, 1.25)
		sound("power", at, -3.0)
		burst(at, KIT.GOLD, 22, 6.5)
		pop("+3!", at + Vector3.UP * 0.5, KIT.GOLD, 84)
	elif is_melon:
		sound("coin", at, 0.0, 0.92)
		burst(at, Color("72c752"), 16, 5.5)
		pop("+2!", at + Vector3.UP * 0.45, Color("9ef07a"), 76)
	else:
		sound("coin", at, -2.0, 1.05)
		burst(at, KIT.TEAM[team].lightened(0.25), 12, 4.8)
		pop("Nice!" if by_throw else "+1", at + Vector3.UP * 0.4, KIT.TEAM[team].lightened(0.35), 64)

	_remove_item(it)
	_refresh_stall_visuals(team)

	if all_done:
		_new_order(team, false)
		_cycle_customer(team)
	return true

func _cycle_customer(team: int):
	var st: Dictionary = _stalls[team]
	st.customer_seed += 131
	if is_instance_valid(st.customer):
		st.customer.queue_free()
	var cust := _spawn_customer(st.customer_base, -st.sx, st.customer_seed)
	st.customer = cust[0]
	st.customer_anim = cust[1]
	st.customer_anim.play("wave", 0.1)

# ---- Produce Spawning & Items ----
func _spawn_item_on_crate(kind: String, crate_idx: int) -> Dictionary:
	var p: Vector3 = _crates[crate_idx]
	return _create_item(kind, p, Vector3.ZERO, ON_CRATE, crate_idx)

func _launch_delivery_item(kind: String, crate_idx: int):
	var from: Vector3 = _bike_pos + Vector3(0, 1.15, 0.0)
	var to: Vector3 = _crates[crate_idx]
	var flight := 0.72
	var v := (to - from) / flight
	v.y = (to.y - from.y + 0.5 * 20.0 * flight * flight) / flight
	var it := _create_item(kind, from, v, DELIVERY, crate_idx)
	sound("throw", from, -10.0, 1.2 if kind != GOLD_PEACH else 1.45)
	puff(from, 4)
	if kind == GOLD_PEACH:
		burst(from, KIT.GOLD, 12, 4.0)
	return it

func _create_item(kind: String, pos: Vector3, vel: Vector3, state: int, crate_idx := -1) -> Dictionary:
	var root := Node3D.new()
	root.position = pos
	root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	add_child(root)
	var vis := _make_produce_visual(kind, 1.0)
	root.add_child(vis)

	# Ground drop shadow disc (shows exact landing spot & height during arcs!)
	var sh := KIT.put(self, _shadow_mesh, Vector3(pos.x, 0.014, pos.z), _mat_shadow)
	sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Subtle glowing highlight ring under golden peaches or needed items
	var ring := KIT.put(self, _glow_ring_mesh, Vector3(pos.x, 0.03, pos.z), _mat_gold_ring)
	ring.scale = Vector3(1.0, 0.25, 1.0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.visible = (kind == GOLD_PEACH)

	var it := {
		"id": _next_item_id,
		"kind": kind,
		"state": state,
		"pos": pos,
		"vel": vel,
		"rot": rng.randf() * TAU,
		"node": root,
		"vis": vis,
		"shadow": sh,
		"ring": ring,
		"holder": -1,
		"thrower": -1,
		"throw_team": -1,
		"crate_idx": crate_idx,
		"age": 0.0,
		"no_catch_t": 0.0,
	}
	_next_item_id += 1
	_items.append(it)
	return it

func _remove_item(it: Dictionary):
	if it.holder >= 0 and _carrying.get(it.holder) == it:
		_carrying[it.holder] = null
		if av.has(it.holder): av[it.holder].let_go()
	if is_instance_valid(it.node): it.node.queue_free()
	if is_instance_valid(it.shadow): it.shadow.queue_free()
	if is_instance_valid(it.ring): it.ring.queue_free()
	_items.erase(it)

func _crate_occupied(ci: int) -> bool:
	for it in _items:
		if it.crate_idx == ci and (it.state == ON_CRATE or it.state == DELIVERY):
			return true
	return false

func _pick_smart_kind() -> String:
	# Always guarantee any unfilled order item with 0 loose/crate copies spawns immediately!
	var needed := []
	var missing := []
	for team in 2:
		var st: Dictionary = _stalls[team]
		for i in st.order.size():
			if not st.filled[i]:
				var k: String = st.order[i]
				needed.append(k)
				if _count_available_kind(k) == 0 and k not in missing:
					missing.append(k)
	if not missing.is_empty():
		return missing[rng.randi() % missing.size()]
	if not needed.is_empty() and rng.randf() < 0.75:
		needed.sort_custom(func(a, b): return _count_available_kind(a) < _count_available_kind(b))
		return needed[0] if rng.randf() < 0.75 else needed[rng.randi() % needed.size()]
	return KINDS[rng.randi() % KINDS.size()]

func _count_available_kind(kind: String) -> int:
	var n := 0
	for it in _items:
		if it.kind == kind and it.state != CARRIED: n += 1
	return n

func _count_kind(kind: String) -> int:
	var n := 0
	for it in _items:
		if it.kind == kind: n += 1
	return n

# ---- Controls: Stick = Run, A = Pick up / Put down, X = Throw ----
func steer(s, a, dt: float):
	var dir := world_dir(s.move)
	_slip[s.id] = maxf(0.0, _slip.get(s.id, 0.0) - dt)
	_bump_cd[s.id] = maxf(0.0, _bump_cd.get(s.id, 0.0) - dt)
	_throw_anim[s.id] = maxf(0.0, _throw_anim.get(s.id, 0.0) - dt)

	var held = _carrying.get(s.id, null)
	if held != null and held not in _items:
		_carrying[s.id] = null
		held = null

	# Movement feel: snappy, heavy melon noticeably slower!
	var base_pace := 7.3
	if held != null:
		base_pace = 4.65 if PROD[held.kind][3] else 6.45
	if _slip[s.id] > 0.0:
		a.grip = 0.16
		a.pace = base_pace * 0.78
	else:
		a.grip = 1.0
		a.pace = base_pace

	if a.able():
		if s.hit("a"):
			if held == null:
				if not _try_pick_up(s, a):
					a.jump()
			else:
				_try_put_down(s, a, held)
		elif s.hit("x"):
			if held != null:
				_throw_item(s, a, held, dir)

	# Keep arms wrapping around carried produce (wider grip for melons)
	held = _carrying.get(s.id, null)
	if held != null:
		if PROD[held.kind][3]:
			a.reach("hand_l", Vector3(0.35, 1.12, -0.48))
			a.reach("hand_r", Vector3(-0.35, 1.12, -0.48))
		else:
			a.carry(true, 1.12)
	elif _throw_anim[s.id] > 0.0:
		a.reach("hand_l", Vector3(0.32, 1.55, -0.58))
		a.reach("hand_r", Vector3(-0.32, 1.55, -0.58))
	else:
		a.let_go()

	a.walk(dir, dt)

func _try_pick_up(s, a) -> bool:
	var best = null
	var best_d := 1.85
	var ap: Vector3 = a.global_position
	for it in _items:
		if it.state != ON_CRATE and it.state != LOOSE and not (it.state == THROWN and it.no_catch_t <= 0.0):
			continue
		var d := Vector2(it.pos.x - ap.x, it.pos.z - ap.z).length()
		if d < best_d and it.pos.y < 2.2:
			best_d = d
			best = it
	if best == null:
		return false
	best.state = CARRIED
	best.holder = s.id
	best.crate_idx = -1
	best.vel = Vector3.ZERO
	_carrying[s.id] = best
	sound("pick", ap, -4.0, 0.85 if PROD[best.kind][3] else 1.08)
	puff(best.pos, 4)
	s.rumble(0.18, 0.25 if PROD[best.kind][3] else 0.1, 0.08)
	return true

func _try_put_down(s, a, it: Dictionary):
	var st: Dictionary = _stalls[s.team]
	var ap: Vector3 = a.global_position
	var near_own_stall := absf(ap.x - st.counter_front_x) < 2.35 and absf(ap.z - STALL_Z) < STALL_W * 0.62
	if near_own_stall:
		if _deliver_item(s.team, it, false):
			s.rumble(0.25, 0.45, 0.14)
			return
		# Not wanted on the current order board: gentle comical bounce + sound
		sound("no", ap, -4.0)
		pop("Not on board!", ap + Vector3.UP * 2.2, KIT.RUST, 52)
	# Put down cleanly on the street in front of the guest
	_drop_item(s.id, it, a.forward() * 1.4 + Vector3.UP * 1.2)
	sound("drop", ap, -6.0)
	puff(it.pos, 3)

func _throw_item(s, a, it: Dictionary, move_dir: Vector3):
	var aim: Vector3 = move_dir.normalized() if move_dir.length() > 0.25 else a.forward()
	var ap: Vector3 = a.global_position
	var is_heavy: bool = PROD[it.kind][3]
	var speed := 7.2 if is_heavy else 10.6
	var up_v := 6.8 if is_heavy else 8.8

	# Helpful soft aim-assist toward a teammate ahead OR your own stall counter when facing that way!
	var st: Dictionary = _stalls[s.team]
	var to_stall := Vector3(st.counter_front_x, 0, STALL_Z) - Vector3(ap.x, 0, ap.z)
	var assisted := false
	# 1) Check teammate in front within 9 m who isn't carrying
	var best_mate = null
	var best_dot := 0.68
	for q in seats:
		if q == s or q.team != s.team or _carrying.get(q.id) != null or av[q.id].out:
			continue
		var dm: Vector3 = av[q.id].global_position - ap
		dm.y = 0
		if dm.length() > 1.8 and dm.length() < 9.5:
			var dot := aim.dot(dm.normalized())
			if dot > best_dot:
				best_dot = dot
				best_mate = q
	if best_mate != null:
		var dm: Vector3 = av[best_mate.id].global_position - ap
		dm.y = 0
		aim = aim.slerp(dm.normalized(), 0.65).normalized()
		speed = clampf(dm.length() * 1.25, 5.5, 11.2 if not is_heavy else 7.8)
		assisted = true
	elif to_stall.length() < 9.5 and aim.dot(to_stall.normalized()) > 0.65 and _team_wants(s.team, it.kind) >= 0:
		# Aim right onto the open counter slot in a satisfying high arc!
		var slot_idx := _team_wants(s.team, it.kind)
		var target: Vector3 = st.counter_slots[mini(slot_idx, 2)].world
		var flat := Vector3(target.x - ap.x, 0, target.z - ap.z)
		aim = aim.slerp(flat.normalized(), 0.72).normalized()
		var dist := maxf(0.0, flat.length() - 0.55) # starts in front of the guest
		var flight := clampf(dist / (7.5 if is_heavy else 10.5), 0.42, 0.85)
		speed = dist / flight
		up_v = (target.y - (ap.y + 1.45) + 0.5 * 20.0 * flight * flight) / flight
		assisted = true

	_carrying[s.id] = null
	it.holder = -1
	it.state = THROWN
	it.thrower = s.id
	it.throw_team = s.team
	it.no_catch_t = 0.20
	it.pos = ap + Vector3.UP * 1.45 + aim * 0.55
	it.vel = aim * speed + Vector3.UP * up_v
	_throw_anim[s.id] = 0.24
	sound("throw", ap, -3.0, 0.82 if is_heavy else (1.12 if assisted else 1.0))
	puff(it.pos, 4)
	s.rumble(0.15, 0.30, 0.10)

func _drop_item(seat_id: int, it: Dictionary, impulse: Vector3):
	_carrying[seat_id] = null
	it.holder = -1
	it.state = LOOSE
	it.thrower = -1
	it.throw_team = -1
	it.crate_idx = -1
	it.vel = impulse

# ---- Main 60Hz Rules Tick ----
func tick(dt: float):
	# Last 30s climax: Golden Peaches worth 3!
	if not _golden_on and clock <= 30.0:
		_golden_on = true
		_gold_cd = 0.4
		banner("Golden Peaches! ×3", KIT.GOLD, 1.5)
		sound("power")
		sound("last", null, -4.0)
		cheer_crowd(2.4)

	_tick_delivery(dt)
	_tick_obstacles(dt)
	_tick_events(dt)
	_tick_bumps(dt)
	_tick_items(dt)

func _tick_delivery(dt: float):
	# Delivery cargo bike cruises gracefully along the north market lane
	_bike_t += dt
	var speed := 2.9 if _golden_on else 2.2
	_bike_pos.x += _bike_dir * speed * dt
	if _bike_pos.x > 4.8: _bike_dir = -1.0
	elif _bike_pos.x < -4.8: _bike_dir = 1.0

	# Count active loose/crate items so the street stays lively but uncluttered
	var free_items := 0
	for it in _items:
		if it.state == ON_CRATE or it.state == LOOSE or it.state == DELIVERY:
			free_items += 1

	_spawn_cd -= dt
	if _golden_on:
		_gold_cd -= dt
		if _gold_cd <= 0.0:
			var free_c := _find_empty_crate()
			if free_c < 0:
				free_c = _recycle_oldest_crate()
			if free_c >= 0 and _count_kind(GOLD_PEACH) < 2:
				_launch_delivery_item(GOLD_PEACH, free_c)
				_gold_cd = rng.randf_range(3.2, 4.2)
			else:
				_gold_cd = 0.85

	if _spawn_cd <= 0.0:
		var free_c := _find_empty_crate()
		# Prevent crate deadlock: if all 6 crates are full, recycle the oldest unwanted crate item!
		if free_c < 0:
			free_c = _recycle_stale_crate()
		if free_c >= 0 and free_items < 14:
			var kind := _pick_smart_kind()
			_launch_delivery_item(kind, free_c)
			var crowd_k := clampf(4.0 / maxf(4.0, float(seats.size())), 0.48, 1.0)
			_spawn_cd = (rng.randf_range(1.05, 1.60) if _golden_on else rng.randf_range(1.4, 2.05)) * crowd_k
		else:
			_spawn_cd = 0.45

func _recycle_oldest_crate() -> int:
	var best = null
	for it in _items:
		if it.state != ON_CRATE or it.kind == GOLD_PEACH: continue
		if best == null or it.age > best.age:
			best = it
	if best == null: return -1
	var ci: int = best.crate_idx
	puff(best.pos, 3)
	_remove_item(best)
	return ci

func _recycle_stale_crate() -> int:
	var best = null
	for it in _items:
		if it.state != ON_CRATE or it.kind == GOLD_PEACH: continue
		var wanted := _team_wants(0, it.kind) >= 0 or _team_wants(1, it.kind) >= 0
		if not wanted and it.age > 6.0:
			if best == null or it.age > best.age:
				best = it
	if best == null:
		return -1
	var ci: int = best.crate_idx
	puff(best.pos, 3)
	_remove_item(best)
	return ci

func _find_empty_crate() -> int:
	var open := []
	for ci in _crates.size():
		if not _crate_occupied(ci):
			open.append(ci)
	if open.is_empty(): return -1
	return open[rng.randi() % open.size()]

func _tick_obstacles(dt: float):
	# 1) Puddles: splash + slip!
	for s in seats:
		var a = av[s.id]
		if a.out or not a.grounded(): continue
		for p in _puddles:
			if Vector2(a.global_position.x - p.x, a.global_position.z - p.z).length() < 1.15:
				if _slip[s.id] <= 0.15:
					sound("splash", a.global_position, -7.0)
					splash(a.global_position + Vector3.UP * 0.1, 8)
				_slip[s.id] = 0.62

	# 2) Friendly trotting market dog: figure-8 across the street
	_dog_t += dt * 0.62
	var prev_dog := _dog_pos
	_dog_pos = Vector3(sin(_dog_t) * 6.2, 0.0, 2.55 + sin(_dog_t * 2.0) * 1.45)
	var dv := _dog_pos - prev_dog
	if dv.length() > 0.001:
		_dog_yaw = atan2(dv.x, dv.z)
	_dog_hop = maxf(0.0, _dog_hop - dt * 3.0)
	for s in seats:
		var a = av[s.id]
		if a.out or a.safe > 0.0: continue
		var d: Vector3 = a.global_position - _dog_pos
		d.y = 0
		if d.length() < 0.92:
			_dog_hop = 1.0
			var away := (d.normalized() if d.length() > 0.05 else Vector3.RIGHT)
			if a.bonk(away * 4.5, 3.6, 0.55):
				sound("squeak", _dog_pos, -4.0, 1.15)
				pop("Woof!", _dog_pos + Vector3.UP * 1.35, KIT.HONEY, 54)
				burst(a.global_position + Vector3.UP * 0.9, KIT.PAPER, 8, 4.0)
				_spill_carried(s.id, away * 3.0 + Vector3.UP * 4.0)

	# 3) Rolling produce cart: shuttles north-south along a lane, switches sides gently
	_cart_t += dt
	_cart_pos.z += _cart_dir * 2.65 * dt
	if _cart_pos.z > 4.6:
		_cart_dir = -1.0
	elif _cart_pos.z < -4.4:
		_cart_dir = 1.0
		_cart_lane = -_cart_lane
	_cart_pos.x = move_toward(_cart_pos.x, _cart_lane * 2.75, dt * 3.0)
	for s in seats:
		var a = av[s.id]
		if a.out or a.safe > 0.0: continue
		var d: Vector3 = a.global_position - _cart_pos
		d.y = 0
		if absf(d.x) < 0.95 and absf(d.z) < 1.18:
			var push_dir := Vector3(signf(d.x) if absf(d.x) > 0.1 else 1.0, 0, _cart_dir * 0.5).normalized()
			if a.bonk(push_dir * 5.8, 3.8, 0.65):
				sound("bump", _cart_pos, -4.0)
				burst(a.global_position + Vector3.UP * 0.9, KIT.HONEY, 10, 4.5)
				_spill_carried(s.id, push_dir * 3.4 + Vector3.UP * 4.4)

func _tick_events(dt: float):
	if _event_phase == 0:
		if time >= _next_event_t and clock > 7.0:
			_next_event_t += 25.0
			_event_count += 1
			_event_kind = 1 if _event_count % 2 == 1 else 2   # 25s Strollers, 50s Trolley, 75s Strollers!
			_event_phase = 1
			_event_timer = 2.3
			if _event_kind == 1:
				banner("Stroller parade!", KIT.TEAL.lightened(0.25), 1.5)
				sound("squeak", null, -2.0, 1.0)
			else:
				banner("Trolley coming!", KIT.RUST.lightened(0.2), 1.5)
				sound("clang", null, -2.0, 1.15)
			sound("tick", null, -4.0)
	elif _event_phase == 1:
		_event_timer -= dt
		if _event_timer <= 0.0:
			_event_phase = 2
			# Cleanly hide opposite event props first
			_trolley.visible = false
			for st in _strollers:
				st.root.visible = false
				st.root.process_mode = Node.PROCESS_MODE_DISABLED
			if _event_kind == 1:
				for st in _strollers:
					st.z = -7.0
					st.root.position.z = st.z
					st.root.visible = true
					st.root.process_mode = Node.PROCESS_MODE_INHERIT
			else:
				_trolley_x = -17.5
				_trolley.position.x = _trolley_x
				_trolley.visible = true
				sound("clang", Vector3(-10, 1, 3.9), -1.0, 1.05)
	elif _event_phase == 2:
		if _event_kind == 1:
			# Stroller parade marches briskly north-to-south down clear lanes symmetrically!
			var done := true
			for st in _strollers:
				st.z += 4.65 * dt
				if st.z < 9.5: done = false
				# Sweep loose goods along in front of the strollers!
				for it in _items.duplicate():
					if it.state == LOOSE and absf(it.pos.x - st.x) < 1.35 and absf(it.pos.z - st.z) < 1.35:
						it.vel = Vector3(rng.randf_range(-1.2, 1.2), 3.6, 7.2)
						if st.z > HALF.y - 0.5:
							puff(it.pos, 5)
							_remove_item(it)
				# Comical nudge to guests standing in the parade's path
				for s in seats:
					var a = av[s.id]
					if a.out or a.safe > 0.0: continue
					if absf(a.global_position.x - st.x) < 0.90 and absf(a.global_position.z - st.z) < 1.02:
						var away := Vector3(signf(a.global_position.x - st.x) if absf(a.global_position.x - st.x) > 0.1 else 1.0, 0, 0.5).normalized()
						if a.bonk(away * 5.2, 3.6, 0.55):
							sound("squeak", a.global_position, -4.0)
							_spill_carried(s.id, away * 3.0 + Vector3.UP * 4.2)
			if done:
				for st in _strollers:
					st.root.visible = false
					st.root.process_mode = Node.PROCESS_MODE_DISABLED
				_event_phase = 0
				_event_kind = 0
		else:
			# Greenville Trolley rolls along the Main Street rails (z = 3.9) from left to right!
			_trolley_x += 10.6 * dt
			if int(_trolley_x * 0.5) != int((_trolley_x - 10.6 * dt) * 0.5) and absf(_trolley_x) < 12.0:
				sound("clang", Vector3(_trolley_x, 1.5, 3.9), -7.0, 1.15)
			# Sweeps all loose goods near the track away in a breezy swirl!
			for it in _items.duplicate():
				if it.state == LOOSE and absf(it.pos.x - _trolley_x) < 4.5 and absf(it.pos.z - 3.9) < 2.2:
					it.vel = Vector3(11.0, 4.2, rng.randf_range(-1.5, 1.5))
					if it.pos.x > HALF.x - 1.0:
						puff(it.pos, 5)
						_remove_item(it)
			for s in seats:
				var a = av[s.id]
				if a.out or a.safe > 0.0: continue
				if absf(a.global_position.x - _trolley_x) < 4.2 and absf(a.global_position.z - 3.9) < 1.7:
					var push_z := -1.0 if a.global_position.z < 3.9 else 1.0
					if a.bonk(Vector3(3.5, 0, push_z * 7.5), 4.8, 0.75):
						sound("bonk", a.global_position, -2.0)
						shake(0.18)
						_spill_carried(s.id, Vector3(4.0, 4.8, push_z * 3.2))
			if _trolley_x > 20.0:
				_trolley.visible = false
				_event_phase = 0
				_event_kind = 0

func _tick_bumps(dt: float):
	# Running into a rival who carries makes them drop their produce!
	for s in seats:
		var a = av[s.id]
		if a.out or not a.able() or _bump_cd[s.id] > 0.0: continue
		var spd := Vector2(a.velocity.x, a.velocity.z).length()
		if spd < 3.4: continue
		for q in rivals(s):
			var qa = av[q.id]
			if qa.safe > 0.0 or _carrying.get(q.id) == null: continue
			var d: Vector3 = qa.global_position - a.global_position
			d.y = 0
			if d.length() < 1.18:
				var push: Vector3 = d.normalized() if d.length() > 0.05 else a.forward()
				if qa.bonk(push * 5.8, 3.8, 0.55):
					_bump_cd[s.id] = 0.75
					sound("bonk", qa.global_position, -2.0)
					burst(qa.global_position + Vector3.UP * 1.1, KIT.PAPER, 10, 4.6)
					pop("Bump!", qa.global_position + Vector3.UP * 2.1, KIT.RUST, 58)
					s.rumble(0.22, 0.38, 0.12)
					_spill_carried(q.id, push * 2.8 + Vector3.UP * 4.5)

func _spill_carried(seat_id: int, impulse: Vector3):
	var it = _carrying.get(seat_id, null)
	if it == null: return
	_drop_item(seat_id, it, impulse)
	sound("drop", it.pos, -5.0, 1.15)

func _tick_items(dt: float):
	for it in _items.duplicate():
		it.age += dt
		if it.no_catch_t > 0.0: it.no_catch_t -= dt

		if it.state == CARRIED:
			var a = av.get(it.holder)
			if a == null or a.out:
				_drop_item(it.holder, it, Vector3.UP * 2.0)
				continue
			it.pos = a.global_position + Vector3.UP * 1.38 + a.forward() * (0.62 if PROD[it.kind][3] else 0.54)
			continue

		if it.state == ON_CRATE:
			# Gentle idle bob handled in frame(); despawn very old unwanted items only if crates are full
			continue

		# Physics for DELIVERY, THROWN, and LOOSE items
		var r: float = PROD[it.kind][2]
		it.vel.y -= 20.0 * dt
		it.pos += it.vel * dt
		it.rot += Vector2(it.vel.x, it.vel.z).length() * dt * 1.8

		# Delivery landing on its target crate
		if it.state == DELIVERY:
			var target: Vector3 = _crates[it.crate_idx]
			if it.vel.y <= 0.0 and it.pos.y <= target.y + 0.05:
				it.pos = target
				it.vel = Vector3.ZERO
				it.state = ON_CRATE
				sound("drop", it.pos, -12.0, 1.15)
				puff(it.pos, 3)
			continue

		# Partner catch & counter shot while THROWN!
		if it.state == THROWN:
			# 1) Check landing / flying straight onto the throwing team's stall counter!
			if it.throw_team >= 0:
				var st: Dictionary = _stalls[it.throw_team]
				# Check the same plane as the wall below, even on short, slow throws.
				var in_x: bool = it.pos.x * st.sx >= ITEM_LIMIT_X
				if in_x and absf(it.pos.z - STALL_Z) < STALL_W * 0.54 and it.pos.y > 0.45 and it.pos.y < 2.6:
					if _deliver_item(it.throw_team, it, true):
						continue
					# Bounce off counter if not on board
					it.vel.x = -it.vel.x * 0.45
					it.vel.y = maxf(it.vel.y, 2.5)
					it.state = LOOSE
					sound("thud", it.pos, -6.0)
			# 2) Automatic partner catch when thrown to a teammate!
			if it.state == THROWN and it.no_catch_t <= 0.0 and it.throw_team >= 0:
				var caught := false
				for q in seats:
					if q.id == it.thrower or q.team != it.throw_team or _carrying.get(q.id) != null: continue
					var qa = av[q.id]
					if not qa.able(): continue
					var d := Vector2(it.pos.x - qa.global_position.x, it.pos.z - qa.global_position.z).length()
					if d < 1.35 and it.pos.y > 0.25 and it.pos.y < 2.35:
						it.state = CARRIED
						it.holder = q.id
						it.vel = Vector3.ZERO
						_carrying[q.id] = it
						sound("pick", qa.global_position, -2.0, 1.25)
						burst(it.pos, KIT.TEAM[q.team].lightened(0.3), 8, 3.8)
						pop("Catch!", qa.global_position + Vector3.UP * 2.2, KIT.TEAM[q.team].lightened(0.35), 54)
						q.rumble(0.2, 0.25, 0.08)
						caught = true
						break
				if caught: continue

		# Ground bounce & rolling friction
		if it.pos.y < r:
			it.pos.y = r
			if it.vel.y < -2.4:
				it.vel.y *= -0.38
				it.vel.x *= 0.65
				it.vel.z *= 0.65
				sound("thud", it.pos, clampf(-16.0 - it.vel.y, -15.0, -5.0), 1.1)
			else:
				it.vel.y = 0.0
				it.state = LOOSE
		if it.pos.y <= r + 0.02:
			var drag := maxf(0.0, 1.0 - 5.5 * dt)
			it.vel.x *= drag
			it.vel.z *= drag

		# Keep loose items inside playable street (unless swept away by crossing event)
		if _event_phase != 2:
			if absf(it.pos.x) > ITEM_LIMIT_X:
				it.pos.x = signf(it.pos.x) * ITEM_LIMIT_X
				if it.vel.x * it.pos.x > 0: it.vel.x *= -0.45
			if absf(it.pos.z) > HALF.y - 0.5:
				it.pos.z = signf(it.pos.z) * (HALF.y - 0.5)
				it.vel.z *= -0.45
		elif absf(it.pos.x) > HALF.x + 2.5 or absf(it.pos.z) > HALF.y + 2.5:
			_remove_item(it)
			continue

		# Clean up stale loose floor items after 24 s so street never gets messy
		if it.state == LOOSE and it.age > 24.0:
			puff(it.pos, 3)
			_remove_item(it)

# ---- Looks & Animation (every rendered frame) ----
func frame(dt: float):
	var t := Time.get_ticks_msec() * 0.001

	# Delivery bike smooth cruising & slight cheerful lean
	if is_instance_valid(_bike):
		_bike.position = _bike_pos
		_bike.rotation.y = lerp_angle(_bike.rotation.y, PI * 0.5 if _bike_dir > 0.0 else -PI * 0.5, 1.0 - exp(-10.0 * dt))
		_bike.position.y = absf(sin(t * 7.5)) * 0.04

	# Friendly dog trotting bob
	if is_instance_valid(_dog):
		_dog.position = _dog_pos + Vector3.UP * (absf(sin(t * 11.0)) * 0.08 + sin(_dog_hop * PI) * 0.42)
		_dog.rotation.y = lerp_angle(_dog.rotation.y, _dog_yaw, 1.0 - exp(-12.0 * dt))

	# Rolling cart movement & wheel spin
	if is_instance_valid(_cart):
		_cart.position = _cart_pos
		for w in _cart_wheels:
			w.rotation.x += _cart_dir * dt * 6.5

	# Trolley & Stroller parade visuals + flashing lane warnings
	if is_instance_valid(_trolley):
		_trolley.position.x = _trolley_x
		_trolley.position.y = absf(sin(t * 12.0)) * 0.03
	for st in _strollers:
		st.root.position.z = st.z
	var flash := _event_phase == 1 and fmod(t, 0.34) < 0.19
	_warn_trolley.visible = flash and _event_kind == 2
	for w in _warn_stroller:
		w.visible = flash and _event_kind == 1

	# Order board 3D produce gently rotating + happy customers jumping + counter bell wobble
	for st in _stalls:
		if st.bell_t > 0.0:
			st.bell_t = maxf(0.0, st.bell_t - dt)
			st.bell.scale = Vector3(1.0 + sin(st.bell_t * 35.0) * 0.16, 1.0 - sin(st.bell_t * 35.0) * 0.12, 1.0 + sin(st.bell_t * 35.0) * 0.16)
		else:
			st.bell.scale = Vector3.ONE
		if st.happy_t > 0.0:
			st.happy_t = maxf(0.0, st.happy_t - dt)
			if is_instance_valid(st.customer):
				st.customer.position.y = absf(sin(st.happy_t * 10.0)) * 0.32
				if st.happy_t <= 0.0:
					st.customer.position.y = 0.0
					st.customer_anim.play("idle", 0.25)
		for bslot in st.board_slots:
			bslot.holder.rotation.y = t * 1.4
			bslot.holder.position.y = sin(t * 3.0 + bslot.root.position.x) * 0.04

	# Produce item visuals: exact hand placement when carried, tumbling flight arcs, crisp shadow & pulsing gold ring
	var remote_holders := {}
	for it in _items:
		if not is_instance_valid(it.node): continue
		if it.state == CARRIED:
			remote_holders[it.holder] = PROD[it.kind][3]
			var a = av.get(it.holder)
			if a and is_instance_valid(a.body):
				var local_off := Vector3(0.0, 1.15, -0.52) if PROD[it.kind][3] else Vector3(0.0, 1.14, -0.45)
				it.node.global_position = a.body.global_transform * local_off
				it.node.rotation = Vector3(0.0, a.facing, 0.0)
			it.shadow.visible = false
			it.ring.visible = false
		else:
			var bob := sin(t * 3.8 + float(it.id)) * 0.045 if it.state == ON_CRATE else 0.0
			it.node.position = it.pos + Vector3.UP * bob
			var pitch_rot: float = float(it.rot) * 0.9 if (it.state == THROWN or it.state == DELIVERY) else 0.0
			var lay_rot := 0.92 if (it.state == LOOSE and (it.kind == "carrot" or it.kind == "corn")) else 0.0
			it.node.rotation = Vector3(pitch_rot, it.rot + (t * 1.2 if it.state == ON_CRATE else 0.0), lay_rot)
			it.shadow.visible = true
			var sh_s := clampf(1.15 - it.pos.y * 0.18, 0.45, 1.15) * (1.35 if PROD[it.kind][3] else 1.0)
			it.shadow.position = Vector3(it.pos.x, 0.015, it.pos.z)
			it.shadow.scale = Vector3(sh_s, 1.0, sh_s)
			if it.kind == GOLD_PEACH:
				it.ring.visible = true
				it.ring.position = Vector3(it.pos.x, 0.03 if it.state != ON_CRATE else it.pos.y - 0.14, it.pos.z)
				var pulse := 0.88 + sin(t * 7.0) * 0.12
				it.ring.scale = Vector3(pulse, 0.25, pulse)
			else:
				it.ring.visible = false
	if remote:
		for sid in av:
			if remote_holders.has(sid):
				if remote_holders[sid]:
					av[sid].reach("hand_l", Vector3(0.35, 1.12, -0.48))
					av[sid].reach("hand_r", Vector3(-0.35, 1.12, -0.48))
				else:
					av[sid].carry(true, 1.12)
			else:
				av[sid].let_go()

func focus() -> Array:
	var out := super()
	# Keep both stalls AND their elevated 3D order boards cleanly inside the viewport at all times!
	out.append(Vector3(-9.3, 2.6, -0.5))
	out.append(Vector3(9.3, 2.6, -0.5))
	return out

# ---- CPU AI (3 skill levels, coordinated, never stuck, fun to watch even with all CPUs!) ----
func think(s, a, dt: float):
	var m: Dictionary = _mind.get_or_add(s.id, {"t": 0.0, "to": a.global_position, "want_throw": false, "target_id": -1, "err": Vector3.ZERO, "last_pos": a.global_position, "stuck_t": 0.0, "sidestep": Vector3.ZERO, "side_t": 0.0})
	m.t -= dt
	m.side_t = maxf(0.0, m.side_t - dt)
	var here: Vector3 = a.global_position
	var held = _carrying.get(s.id, null)
	if held != null and held not in _items:
		held = null
	var st: Dictionary = _stalls[s.team]
	var stall_spot := Vector3(st.counter_front_x - st.sx * 0.95, 0.0, STALL_Z + clampf(here.z - STALL_Z, -1.65, 1.65))
	var btn := []

	# Anti-stuck detector: if blocked by an idle teammate, planter, or island edge, smoothly sidestep or throw!
	m.stuck_t += dt
	if m.stuck_t >= 0.85:
		if here.distance_to(m.last_pos) < 0.38 and here.distance_to(m.to) > 0.8:
			var perp := Vector3(-(m.to.z - here.z), 0.0, m.to.x - here.x)
			perp = perp.normalized() if perp.length() > 0.05 else Vector3(0.0, 0.0, 1.0)
			if rng.randf() < 0.5: perp = -perp
			m.sidestep = perp
			m.side_t = 0.65
			if held != null and _team_wants(s.team, held.kind) >= 0:
				m.want_throw = true
		m.last_pos = here
		m.stuck_t = 0.0

	if m.t <= 0.0:
		m.t = [0.34, 0.20, 0.12][s.level] * rng.randf_range(0.8, 1.25)
		m.err = Vector3(rng.randfn(0.0, 1.0), 0.0, rng.randfn(0.0, 1.0)) * [0.95, 0.45, 0.16][s.level]
		m.want_throw = false
		m.target_id = -1

		if held != null:
			if _team_wants(s.team, held.kind) >= 0:
				m.to = stall_spot
				# Fair & Sharp CPUs love throwing onto the counter (and any CPU throws if a teammate is standing on the mat!)
				var dist_stall := Vector2(here.x - st.counter_front_x, here.z - STALL_Z).length()
				if s.level >= 1 and dist_stall > 3.4 and dist_stall < (5.8 if PROD[held.kind][3] else 7.6):
					if rng.randf() < [0.0, 0.38, 0.65][s.level]:
						m.want_throw = true
			else:
				m.to = here
		else:
			# Pick best available produce needed by team (or Golden Peach!)
			var claimed := {}
			for q in seats:
				if q != s and q.team == s.team and _mind.has(q.id):
					claimed[_mind[q.id].get("target_id", -1)] = true
			var best_it = null
			var best_score := -999.0
			for it in _items:
				if it.state != ON_CRATE and it.state != LOOSE: continue
				if _team_wants(s.team, it.kind) < 0: continue
				var d := Vector2(it.pos.x - here.x, it.pos.z - here.z).length()
				var sc := 20.0 - d
				if it.kind == GOLD_PEACH: sc += 14.0
				elif it.kind == "melon": sc += 3.0
				if claimed.has(it.id): sc -= 8.0
				if sc > best_score:
					best_score = sc
					best_it = it
			if best_it != null:
				m.target_id = best_it.id
				m.to = _approach_point(best_it, here)
			else:
				# Opportunistically bump a rival carrying something, or wait near the central island!
				var target_rival = null
				var best_rd := 6.5 if s.level >= 1 else 3.5
				for q in rivals(s):
					if _carrying.get(q.id) != null:
						var rd: float = av[q.id].global_position.distance_to(here)
						if rd < best_rd:
							best_rd = rd
							target_rival = q
				if target_rival != null:
					m.to = av[target_rival.id].global_position
				else:
					m.to = Vector3(-st.sx * 2.35, 0.0, rng.randf_range(-2.0, 1.2))

	# Track target item cleanly (standing outside the central crate table when targeting a crate!)
	if held == null and m.target_id >= 0:
		for it in _items:
			if it.id == m.target_id and (it.state == ON_CRATE or it.state == LOOSE):
				m.to = _approach_point(it, here)
				break

	var go: Vector3 = (m.to + m.err * 0.30) - here
	go.y = 0.0

	# Actions: deliver / drop / throw / pick up (pulsed cleanly with `not s.held(...)`)
	if held != null:
		if _team_wants(s.team, held.kind) < 0:
			if not s.held("a"): btn.append("a")
		else:
			var dist_stall := absf(here.x - st.counter_front_x)
			if dist_stall < 2.25 and absf(here.z - STALL_Z) < STALL_W * 0.56:
				if not s.held("a"): btn.append("a")
			elif m.want_throw and dist_stall < 7.4 and absf(here.z - STALL_Z) < 2.6:
				go = Vector3(st.counter_front_x - here.x, 0.0, STALL_Z - here.z)
				if not s.held("x"): btn.append("x")
				m.want_throw = false
	else:
		for it in _items:
			if it.state != ON_CRATE and it.state != LOOSE: continue
			if _team_wants(s.team, it.kind) < 0: continue
			if Vector2(it.pos.x - here.x, it.pos.z - here.z).length() < 1.65:
				if not s.held("a"): btn.append("a")
				break

	# Smooth obstacle avoidance (planters, central island, teammates blocking mat, dog, cart, active crossings)
	var steer_v := go.normalized() if go.length() > 0.35 else go
	if m.side_t > 0.0:
		steer_v = (steer_v * 0.35 + m.sidestep * 0.85).normalized()
	for pl in _planters:
		var dp: Vector3 = here - pl
		dp.y = 0.0
		if dp.length() < 1.85 and dp.length() > 0.05:
			steer_v += dp.normalized() * (1.85 - dp.length()) * 1.65
	# Smoothly steer around the solid central island table whenever crossing past it
	var di := Vector3(here.x, 0.0, here.z + 0.55)
	if absf(di.x) < ISLAND_R.x + 0.65 and absf(di.z) < ISLAND_R.y + 0.55:
		if held != null or absf(m.to.z - here.z) > 1.35:
			var out_x: float = signf(di.x) if absf(di.x) > 0.15 else -float(st.sx)
			steer_v += Vector3(out_x * 1.5, 0.0, signf(di.z) * 0.4)
	# Sidestep teammates standing in the way (especially idle human players on the stall mat!)
	for q in seats:
		if q == s or q.team != s.team or av[q.id].out: continue
		var dq: Vector3 = here - av[q.id].global_position
		dq.y = 0.0
		if dq.length() < 1.28 and dq.length() > 0.05:
			steer_v += dq.normalized() * (1.28 - dq.length()) * 1.8
	# Dodge active trolley/stroller aisles during crossing or warning
	if _event_phase > 0 and s.level >= 1:
		if _event_kind == 2 and absf(here.z - 3.9) < 2.1:
			steer_v += Vector3(0, 0, -1.8)
		elif _event_kind == 1:
			for sx in [-5.7, -2.35, 2.35, 5.7]:
				if absf(here.x - sx) < 1.25:
					steer_v += Vector3(signf(here.x - sx) if absf(here.x - sx) > 0.08 else 1.0, 0, 0) * 1.5
	# Dodge dog & cart
	for hz in [_dog_pos, _cart_pos]:
		var dh: Vector3 = here - hz
		dh.y = 0.0
		if dh.length() < 1.85 and dh.length() > 0.05:
			steer_v += dh.normalized() * (1.85 - dh.length()) * 1.25

	if steer_v.length() > 1.0: steer_v = steer_v.normalized()
	s.put(stick_to(Vector3.ZERO, steer_v), btn)

func _approach_point(it: Dictionary, here: Vector3) -> Vector3:
	if it.state == ON_CRATE:
		var side := -1.0 if it.pos.x < 0.0 else 1.0
		return Vector3(side * (ISLAND_R.x + 0.50), 0.0, it.pos.z)
	return Vector3(it.pos.x, 0.0, it.pos.z)

# ---- Online State Sync ----
func save_state() -> Dictionary:
	var its := []
	for it in _items:
		its.append([it.id, it.kind, it.state, it.pos, it.rot, it.holder])
	var ords := []
	for st in _stalls:
		ords.append([st.order, st.filled])
	return {
		"its": its,
		"ords": ords,
		"ts": team_score,
		"bk": [_bike_pos, _bike_dir],
		"dg": [_dog_pos, _dog_yaw, _dog_hop],
		"ct": _cart_pos,
		"ev": [_event_kind, _event_phase, _trolley_x, _strollers.map(func(x): return x.z)],
	}

func load_state(d: Dictionary):
	team_score = d.ts
	_bike_pos = d.bk[0]; _bike_dir = d.bk[1]
	_dog_pos = d.dg[0]; _dog_yaw = d.dg[1]; _dog_hop = d.dg[2]
	_cart_pos = d.ct
	_event_kind = d.ev[0]; _event_phase = d.ev[1]; _trolley_x = d.ev[2]
	_trolley.visible = (_event_phase == 2 and _event_kind == 2)
	for i in mini(_strollers.size(), d.ev[3].size()):
		_strollers[i].z = d.ev[3][i]
		var show_st: bool = (_event_phase == 2 and _event_kind == 1)
		_strollers[i].root.visible = show_st
		_strollers[i].root.process_mode = Node.PROCESS_MODE_INHERIT if show_st else Node.PROCESS_MODE_DISABLED
	for team in 2:
		if _stalls[team].order != d.ords[team][0] or _stalls[team].filled != d.ords[team][1]:
			_stalls[team].order = d.ords[team][0]
			_stalls[team].filled = d.ords[team][1]
			_refresh_stall_visuals(team)
	var seen := {}
	for row in d.its:
		var id: int = row[0]
		seen[id] = true
		var found = null
		for it in _items:
			if it.id == id: found = it; break
		if found == null:
			found = _create_item(row[1], row[3], Vector3.ZERO, row[2])
			found.id = id
		found.state = row[2]
		found.pos = row[3]
		found.rot = row[4]
		found.holder = row[5]
	for it in _items.duplicate():
		if not seen.has(it.id):
			_remove_item(it)

# ---- Hand-crafted Warm Toy-like Meshes & Produce Fallbacks ----
func _make_produce_visual(kind: String, scale_k := 1.0) -> Node3D:
	var meta: Array = PROD[kind]
	var art_name: String = meta[0]
	var tint := KIT.GOLD if kind == GOLD_PEACH else Color.WHITE
	var n := KIT.own(null, art_name, Vector3.ZERO, 0.0, meta[5] * scale_k, tint)
	if n != null:
		if kind == GOLD_PEACH:
			for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
				m.material_override = _mat_gold_peach
		return n
	var mi := KIT.put(null, _prod_meshes[kind], Vector3.ZERO, KIT.paint())
	mi.scale = Vector3.ONE * (meta[5] * scale_k)
	if kind == GOLD_PEACH:
		mi.set_instance_shader_parameter("glow", 1.2)
	return mi

func _build_produce_meshes():
	_prod_meshes["peach"] = _mesh_peach(Color("d95036"), Color("f79b52"), false)
	_prod_meshes["gold_peach"] = _mesh_peach(Color("f0a510"), Color("fff275"), true)
	_prod_meshes["tomato"] = _mesh_tomato()
	_prod_meshes["corn"] = _mesh_corn()
	_prod_meshes["melon"] = _mesh_melon()
	_prod_meshes["carrot"] = _mesh_carrot()
	_prod_meshes["bread"] = _mesh_bread()

func _add_lump(st: SurfaceTool, m: Mesh, t: Transform3D, low: Color, high: Color, alpha := 1.0):
	var a := m.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var b := m.get_aabb()
	var span := maxf(0.001, b.size.y)
	for i in a[Mesh.ARRAY_INDEX]:
		var c := low.lerp(high, clampf((v[i].y - b.position.y) / span, 0.0, 1.0))
		c.a = alpha
		st.set_color(c)
		st.set_normal((t.basis.inverse().transposed() * n[i]).normalized())
		st.add_vertex(t * v[i])

func _mesh_peach(low: Color, high: Color, glowing: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var a := 0.25 if glowing else 1.0
	# Plump dual-cheek peach silhouette
	_add_lump(st, KIT.ball(0.28), Transform3D(Basis().scaled(Vector3(0.95, 0.98, 0.95)), Vector3(-0.07, 0.0, 0.0)), low, high, a)
	_add_lump(st, KIT.ball(0.28), Transform3D(Basis().scaled(Vector3(0.95, 0.98, 0.95)), Vector3(0.07, 0.0, 0.0)), low, high, a)
	# Stem & crisp green leaf
	_add_lump(st, KIT.pillar(0.03, 0.14, 0.02, 8), Transform3D(Basis(), Vector3(0, 0.24, 0)), Color("6d472b"), Color("875c3a"), 1.0)
	_add_lump(st, KIT.ball(0.14), Transform3D(Basis.from_euler(Vector3(0.3, 0.2, -0.55)).scaled(Vector3(1.15, 0.28, 0.6)), Vector3(0.15, 0.28, 0.02)), Color("4d8e3b"), Color("72b850"), 1.0)
	return st.commit()

func _mesh_tomato() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_lump(st, KIT.ball(0.31), Transform3D(Basis().scaled(Vector3(1.08, 0.84, 1.08)), Vector3.ZERO), Color("a82418"), Color("e6422c"), 0.5)
	# Star-shaped green calyx on top
	for i in 5:
		var ang := TAU * i / 5.0
		_add_lump(st, KIT.ball(0.11), Transform3D(Basis.from_euler(Vector3(0.0, ang, -0.25)).scaled(Vector3(1.2, 0.22, 0.35)), Vector3(cos(ang) * 0.1, 0.24, sin(ang) * 0.1)), Color("3f7a32"), Color("64a644"), 1.0)
	_add_lump(st, KIT.pillar(0.028, 0.10, 0.02, 8), Transform3D(Basis(), Vector3(0, 0.23, 0)), Color("3f7a32"), Color("58963c"), 1.0)
	return st.commit()

func _mesh_corn() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tilt := Basis.from_euler(Vector3(0.12, 0.0, -0.28))
	# Rich golden sweet corn cob (clearly visible above lower peeled husks!)
	_add_lump(st, KIT.pillar(0.16, 0.64, 0.10, 14), Transform3D(tilt, Vector3(0, -0.26, 0)), Color("d48e12"), Color("ffd83b"), 0.5)
	_add_lump(st, KIT.ball(0.105), Transform3D(tilt, tilt * Vector3(0, 0.36, 0)), Color("ebb120"), Color("ffe25c"), 0.5)
	# Two peeled leafy green husks framing the lower half
	for s in [-1.0, 1.0]:
		var hb := tilt * Basis.from_euler(Vector3(0.0, 0.0, s * 0.50))
		_add_lump(st, KIT.ball(0.19), Transform3D(hb.scaled(Vector3(0.42, 1.15, 0.50)), Vector3(s * 0.15, -0.18, 0.03)), Color("427f32"), Color("74b046"), 1.0)
	return st.commit()

func _mesh_melon() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Big heavy striped watermelon with OUTWARD-facing triangles!
	const U := 24
	const V := 14
	var rx := 0.45
	var ry := 0.35
	var rz := 0.37
	var pt := func(i: int, j: int) -> Vector3:
		var a := TAU * i / U
		var b := PI * j / V
		return Vector3(sin(b) * cos(a) * rx, cos(b) * ry, sin(b) * sin(a) * rz)
	for j in V:
		for i in U:
			var col := Color("1e5420") if (i % 3 == 0) else Color("66a844")
			col.a = 0.5
			for q in [[i, j], [i + 1, j + 1], [i + 1, j], [i, j], [i, j + 1], [i + 1, j + 1]]:
				var p: Vector3 = pt.call(q[0], q[1])
				st.set_color(col)
				st.set_normal(Vector3(p.x / (rx * rx), p.y / (ry * ry), p.z / (rz * rz)).normalized())
				st.add_vertex(p)
	_add_lump(st, KIT.pillar(0.038, 0.13, 0.025, 8), Transform3D(Basis.from_euler(Vector3(0, 0, -0.45)), Vector3(0.42, 0.06, 0)), Color("5c3e20"), Color("7d5934"), 1.0)
	return st.commit()

func _mesh_carrot() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tilt := Basis.from_euler(Vector3(0.18, 0.0, 0.50))
	# Tapered chunky carrot body
	_add_lump(st, KIT.pillar(0.05, 0.64, 0.18, 14), Transform3D(tilt, Vector3(0.08, -0.24, 0)), Color("c4470e"), Color("f57d1f"), 1.0)
	# Leafy feathery green top
	for i in 3:
		var lb := tilt * Basis.from_euler(Vector3((i - 1) * 0.35, i * 1.1, (i - 1) * 0.25))
		_add_lump(st, KIT.ball(0.14), Transform3D(lb.scaled(Vector3(0.42, 1.25, 0.42)), tilt * Vector3(0, 0.44, 0) + Vector3(0.08, -0.24, 0)), Color("38782e"), Color("64b342"), 1.0)
	return st.commit()

func _mesh_bread() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Warm rustic bakery loaf with lighter flour-dusted scored crust
	_add_lump(st, KIT.ball(0.32), Transform3D(Basis().scaled(Vector3(1.32, 0.72, 0.88)), Vector3(0, -0.02, 0)), Color("8f4d1a"), Color("d68c3e"), 1.0)
	for sx in [-0.15, 0.0, 0.15]:
		_add_lump(st, KIT.box(Vector3(0.06, 0.05, 0.36), 0.015), Transform3D(Basis.from_euler(Vector3(0, 0.38, 0)), Vector3(sx, 0.18, 0)), Color("f5deb0"), Color("fff0cf"), 1.0)
	return st.commit()

func _make_crate_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Warm cedar slatted wooden peach crate (darker so bright produce pops clearly!)
	_add_lump(st, KIT.box(Vector3(0.94, 0.54, 0.94), 0.03), Transform3D(), Color("84562e"), Color("a47240"), 1.0)
	for sy in [-0.16, 0.0, 0.16]:
		_add_lump(st, KIT.box(Vector3(0.98, 0.10, 0.98), 0.015), Transform3D(Basis(), Vector3(0, sy, 0)), Color("9c6a3a"), Color("ba8750"), 1.0)
	_add_lump(st, KIT.box(Vector3(0.84, 0.06, 0.84), 0.01), Transform3D(Basis(), Vector3(0, 0.26, 0)), Color("5e3c1e"), Color("6e4928"), 1.0)
	return st.commit()

func _make_awning_mesh(width: float, depth: float, c_team: Color, c_cream: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const STRIPES := 7
	var sw := width / STRIPES
	var slope := Basis.from_euler(Vector3(0.0, 0.0, -0.22))
	for i in STRIPES:
		var z := -width * 0.5 + (i + 0.5) * sw
		var col := c_team if i % 2 == 0 else c_cream
		_add_lump(st, KIT.box(Vector3(depth, 0.11, sw + 0.01), 0.025), Transform3D(slope, Vector3(0, 0.05, z)), col.darkened(0.08), col.lightened(0.08), 1.0)
		# Cute scalloped front valance flap
		_add_lump(st, KIT.box(Vector3(0.10, 0.30, sw * 0.92), 0.03), Transform3D(Basis(), Vector3(depth * 0.48, -0.24, z)), col.darkened(0.12), col, 1.0)
	return st.commit()

func _make_check_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_lump(st, KIT.box(Vector3(0.16, 0.34, 0.10), 0.03), Transform3D(Basis.from_euler(Vector3(0, 0, 0.72)), Vector3(-0.12, -0.06, 0)), KIT.GOLD, KIT.PAPER, 0.25)
	_add_lump(st, KIT.box(Vector3(0.16, 0.58, 0.10), 0.03), Transform3D(Basis.from_euler(Vector3(0, 0, -0.68)), Vector3(0.12, 0.05, 0)), KIT.GOLD, KIT.PAPER, 0.25)
	return st.commit()
