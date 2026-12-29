extends RefCounted
## Builds authentic citywide Greenlink bus stops from res://data/content/greenlink_stops.json
## and greenlink_stop_kit.gd.
##
## Preserves all existing content.gd & check_lunch_stops.gd contracts:
##   - Root node named "BusStop_<route_id>_<stop_idx>" at main.ground(at)
##   - Child 0: primary post/sign MeshInstance3D
##   - Child 1 & 2: front & back route-number Label3D (text = "\n".join(routes))
##   - Additional detail (route color bar, ADA Stop ID & street plaque, pole bin,
##     basic landing pad, verified Modern Shelter / Classic Bench / SolStop) attaches
##     from child index 3 onward and is synced by apply_quality().

const KIT = preload("res://content/greenlink_stop_kit.gd")
const FONTS = preload("res://ui/ui_fonts.gd")
const DATA_PATH := "res://data/content/greenlink_stops.json"

static var _data: Dictionary = {}

static func data() -> Dictionary:
	if _data.is_empty() and FileAccess.file_exists(DATA_PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
		if parsed is Dictionary:
			_data = parsed
	return _data

static func stop_meta(route_id: String, stop_idx: int) -> Dictionary:
	var key := "%s_%d" % [route_id, stop_idx]
	return data().get("stops", {}).get(key, {})

static func route_color_hex(route_id: String) -> String:
	var rc: Dictionary = data().get("route_colors", {})
	return str(rc.get(route_id, "#4fa32d"))

static func build_stop(main: Node, route_id: String, stop_idx: int, at: Vector3,
		toward_road: Vector2, routes: Array) -> Node3D:
	var k := KIT.kit()
	var meta := stop_meta(route_id, stop_idx)
	var tier: String = str(meta.get("tier", "trolley" if "910" in routes else "basic"))
	var is_trolley := tier == "trolley"

	var sign := Node3D.new()
	sign.name = "BusStop_%s_%d" % [route_id, stop_idx]
	sign.position = at
	sign.basis = Basis.looking_at(Vector3(toward_road.x, 0.0, toward_road.y), Vector3.UP)
	sign.set_meta("greenlink_tier", tier)
	sign.set_meta("greenlink_stop_id", str(meta.get("id", "")))

	# Child 0: Primary post + two-sided sign plate
	var pole := MeshInstance3D.new()
	pole.name = "Post"
	pole.mesh = k.trolley_post if is_trolley else k.post
	sign.add_child(pole)

	# Children 1 & 2: Two-sided route numbers (exact check_lunch_stops.gd contract!)
	var route_text := "\n".join(routes)
	var bold_font := FONTS.bold()
	var route_y := 2.26 if is_trolley else 2.248
	var route_z := 0.026 if is_trolley else 0.025
	for face: float in [-1.0, 1.0]:
		var words := Label3D.new()
		words.name = "Routes_%s" % ("Front" if face > 0.0 else "Back")
		words.text = route_text
		words.font = bold_font
		words.font_size = 64
		words.pixel_size = (0.00285 if is_trolley else 0.00295) / maxf(float(routes.size()), 1.0)
		words.outline_size = 0
		words.modulate = Color("174c3e") if is_trolley else Color("242346")
		words.position = Vector3(0.0, route_y, face * route_z)
		if face < 0.0:
			words.rotation.y = PI
		sign.add_child(words)

	# Child 3+: Route color accent bar (distinguishes routes by official Greenlink colors)
	if not is_trolley:
		var cols: Array = []
		for rid in routes:
			cols.append(route_color_hex(str(rid)))
		var bar := MeshInstance3D.new()
		bar.name = "RouteColors"
		bar.mesh = KIT.route_bar_mesh(cols)
		bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sign.add_child(bar)

		# Supplemental ADA eye-level Stop ID & intersection plaque labels
		var stop_id: String = str(meta.get("id", ""))
		var stop_name: String = str(meta.get("name", ""))
		if not stop_id.is_empty():
			for face: float in [-1.0, 1.0]:
				var id_lbl := Label3D.new()
				id_lbl.name = "StopId_%s" % ("F" if face > 0.0 else "B")
				id_lbl.text = "STOP %s" % stop_id
				id_lbl.font = bold_font
				id_lbl.font_size = 42
				id_lbl.pixel_size = 0.00145
				id_lbl.outline_size = 0
				id_lbl.modulate = Color("f2f4ef")
				id_lbl.position = Vector3(0.0, 1.782, face * 0.019)
				if face < 0.0:
					id_lbl.rotation.y = PI
				id_lbl.set_meta("detail_label", true)
				sign.add_child(id_lbl)

				if not stop_name.is_empty():
					var name_lbl := Label3D.new()
					name_lbl.name = "StopName_%s" % ("F" if face > 0.0 else "B")
					name_lbl.text = stop_name
					name_lbl.font = bold_font
					name_lbl.font_size = 34
					name_lbl.pixel_size = 0.00092
					name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
					name_lbl.width = 320.0
					name_lbl.outline_size = 0
					name_lbl.modulate = Color("242346")
					name_lbl.position = Vector3(0.0, 1.635, face * 0.019)
					if face < 0.0:
						name_lbl.rotation.y = PI
					name_lbl.set_meta("detail_label", true)
					sign.add_child(name_lbl)

	# Optional pole-mounted 10-gal trash bin (SolStop & OSM bin=yes stops)
	if meta.get("bin", false):
		var bin10 := MeshInstance3D.new()
		bin10.name = "PoleBin"
		bin10.mesh = k.bin_10
		sign.add_child(bin10)

	# Optional Basic stop ADA concrete curb landing pad (unpaved verges only)
	if tier == "basic" and meta.get("pad", false):
		var pad := MeshInstance3D.new()
		pad.name = "LandingPad"
		pad.mesh = k.pad
		pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sign.add_child(pad)

	# Verified Modern Shelter, Classic Bench, or SolStop Solar Bench at audited unobstructed slot
	var slot = meta.get("slot", null)
	if slot is Array and slot.size() == 2 and tier in ["shelter", "bench", "solstop"]:
		var dx := float(slot[0])
		var dz := float(slot[1])
		var local_xz := Vector3(dx, 0.0, dz)
		var world_p := sign.position + sign.basis * local_xz
		var gy := at.y
		if main != null and main.has_method("ground"):
			var g: Vector3 = main.ground(Vector2(world_p.x, world_p.z))
			if is_finite(g.y):
				gy = g.y
		var furn := Node3D.new()
		furn.name = "Furniture_%s" % tier
		furn.position = Vector3(dx, gy - at.y, dz)
		furn.set_meta("shelter_group", true)
		sign.add_child(furn)

		if tier == "shelter":
			var body := MeshInstance3D.new()
			body.name = "ShelterFrame"
			body.mesh = k.shelter_opaque
			furn.add_child(body)
			var glass := MeshInstance3D.new()
			glass.name = "ShelterGlass"
			glass.mesh = k.shelter_glass
			glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			furn.add_child(glass)
			var bin30 := MeshInstance3D.new()
			bin30.name = "TrashCan"
			bin30.mesh = k.bin_30
			bin30.position = Vector3(1.56, 0.0, 0.18)
			furn.add_child(bin30)
			# Compact collision only on back wall + bench core (front & wheelchair bay stay open)
			_add_collider(furn, Vector3(0.0, 1.15, 0.56), Vector3(2.82, 2.25, 0.22))
			_add_collider(furn, Vector3(0.68, 0.28, 0.30), Vector3(1.22, 0.52, 0.42))
			_add_collider(furn, Vector3(-1.42, 1.12, -0.08), Vector3(0.14, 1.90, 0.98))
		elif tier == "bench":
			var bench := MeshInstance3D.new()
			bench.name = "ClassicBench"
			bench.mesh = k.bench
			furn.add_child(bench)
			var bin30 := MeshInstance3D.new()
			bin30.name = "TrashCan"
			bin30.mesh = k.bin_30
			bin30.position = Vector3(1.24, 0.0, 0.04)
			furn.add_child(bin30)
			_add_collider(furn, Vector3(0.0, 0.44, 0.03), Vector3(1.82, 0.86, 0.56))
		elif tier == "solstop":
			var sol := MeshInstance3D.new()
			sol.name = "SolStop"
			sol.mesh = k.solstop
			furn.add_child(sol)
			_add_collider(furn, Vector3(0.0, 0.48, 0.0), Vector3(1.28, 0.92, 0.48))

	return sign

static func _add_collider(parent: Node3D, center: Vector3, size: Vector3) -> void:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.position = center
	sb.add_child(cs)
	parent.add_child(sb)

static func apply_quality(stop_signs: Array[Node3D], tier: String) -> Dictionary:
	var parts_range := 75.0 if tier == "Basic" else 120.0 if tier == "Low" else 0.0
	var furn_range := 120.0 if tier == "Basic" else 180.0 if tier == "Low" else 0.0
	var text_range := 16.0 if tier == "Basic" else 24.0 if tier == "Low" else 0.0
	var detail_text_range := 12.0 if tier == "Basic" else 18.0 if tier == "Low" else 34.0
	for sign in stop_signs:
		if not is_instance_valid(sign):
			continue
		_sync_node(sign, parts_range, furn_range, text_range, detail_text_range, false)
	return {"parts_range": parts_range, "text_range": text_range, "furn_range": furn_range}

static func _sync_node(node: Node, parts_range: float, furn_range: float,
		text_range: float, detail_text_range: float, in_furn: bool) -> void:
	for part in node.get_children():
		var furn_here := in_furn or bool(part.get_meta("shelter_group", false))
		if part is Label3D:
			part.visibility_range_end = detail_text_range if part.get_meta("detail_label", false) else text_range
		elif part is GeometryInstance3D:
			part.visibility_range_end = furn_range if furn_here else parts_range
		if part.get_child_count() > 0:
			_sync_node(part, parts_range, furn_range, text_range, detail_text_range, furn_here)
