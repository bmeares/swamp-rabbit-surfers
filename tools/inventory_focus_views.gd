# Diagnostic: inventory placed XZ positions around accepted boundary stills.
# Run once with the corrected focus and once in an isolated old-focus checkout.
extends SceneTree

const FOCUS = preload("res://world/focus.gd")
const VIEWS := {
	"ring32_west_city": Vector2(-2958.0, -342.0),
	"ring32_west_mcdowell": Vector2(-2952.0, -680.0),
	"ring32_north_tr": Vector2(-5200.0, -15370.0),
	"ring32_south": Vector2(-1028.0, 3814.0),
	"cue32": Vector2(-4750.505, -11417.82),
}
const FAR_M := 300.0
const NEAR_M := 60.0

func _append(rows: Array, category: String, id: String, p: Vector2, center: Vector2) -> void:
	var d := p.distance_to(center)
	if d <= FAR_M:
		rows.append({"category": category, "id": id, "x": p.x, "z": p.y,
			"distance_m": d, "near_field": d <= NEAR_M})

func _initialize() -> void:
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			output = arg.trim_prefix("--out=")
	if output.is_empty():
		push_error("INVENTORY_FOCUS_VIEWS requires --out=PATH")
		quit(2)
		return
	load("res://world/env.gd").save_quality("Low")
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	var deadline := Time.get_ticks_msec() + 180000
	while (main.menus == null or main.menus.title_ui == null) and Time.get_ticks_msec() < deadline:
		await process_frame
	if main.menus == null or main.menus.title_ui == null:
		push_error("INVENTORY_FOCUS_VIEWS title timeout")
		quit(1)
		return
	var world: Node = main.get_node("World")
	var content: Node = main.content
	var vista: Node = world.terrain.find_child("NorthVista", true, false)
	if content == null or vista == null:
		push_error("INVENTORY_FOCUS_VIEWS content or NorthVista unavailable")
		quit(1)
		return
	var views := {}
	for view_id in VIEWS:
		var center: Vector2 = VIEWS[view_id]
		var rows := []
		for id in world.nature:
			for transform: Transform3D in world.nature[id]:
				_append(rows, "scatter", str(id), Vector2(transform.origin.x, transform.origin.z), center)
		# Forest is generated lazily per streamed tile. Read its deterministic
		# placement data for every tile near the camera without changing the scene.
		var forest: Dictionary = world.forest_data(center, FAR_M)
		for id in forest:
			for transform: Transform3D in forest[id]:
				_append(rows, "forest", str(id), Vector2(transform.origin.x, transform.origin.z), center)
		for id in content.npcs:
			var node: Node3D = content.npcs[id]
			_append(rows, "npc", str(id), Vector2(node.global_position.x, node.global_position.z), center)
		for sector in vista._ring_points:
			for kind in 3:
				for point: Vector3 in vista._ring_points[sector][kind]:
					_append(rows, "vista", str(kind), Vector2(point.x, point.z), center)
		views[view_id] = {"camera_xz": [center.x, center.y], "instances": rows}
	var result := {"schema": 1, "far_m": FAR_M, "near_m": NEAR_M,
		"source_focus_sha256": "provided by external source manifest", "views": views,
		"focus_membership_control": {
			"inside_a": FOCUS.contains(Vector2(-3729.0, -8097.0)),
			"inside_b": FOCUS.contains(Vector2(5675.0, -1427.0)),
			"outside_c": FOCUS.contains(Vector2(-5238.0, -10895.0)),
		}}
	var file := FileAccess.open(output, FileAccess.WRITE)
	if file == null:
		push_error("INVENTORY_FOCUS_VIEWS cannot write " + output)
		quit(1)
		return
	file.store_string(JSON.stringify(result) + "\n")
	file.close()
	for view_id in views:
		print("FOCUS_VIEW_INVENTORY %s instances=%d" % [view_id, views[view_id].instances.size()])
	print("FOCUS_VIEW_INVENTORY report=", output)
	quit(0)
