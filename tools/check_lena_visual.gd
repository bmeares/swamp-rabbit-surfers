# Lena's source wardrobe at KGMU: explicit role variants from the shared NPC kit.
# Run: godot --headless --path game -s ../tools/check_lena_visual.gd
extends SceneTree

const CONTENT = preload("res://content/content.gd")

func _initialize():
	var rows: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/npcs.json")).npcs
	var matches: Array = rows.filter(func(n): return n.id == "lena_sorensen")
	var valid := matches.size() == 1
	if valid:
		var data: Dictionary = matches[0]
		var body: Node3D = CONTENT.npc_body(data)
		root.add_child(body)
		var chosen := []
		for part in ["outfit_", "face_", "hair_"]:
			var visible_parts: Array = body.find_children(part+"*", "MeshInstance3D", true, false).filter(func(n): return n.visible)
			chosen.append(visible_parts.map(func(n): return str(n.name)))
		valid = chosen == [["outfit_uniform"],["face_glasses"],["hair_bob"]]
		print("LENA_VISUAL wardrobe=%s" % [chosen])
		body.queue_free()
	print("LENA_VISUAL %s" % ("PASS" if valid else "FAIL"))
	quit(int(not valid))
