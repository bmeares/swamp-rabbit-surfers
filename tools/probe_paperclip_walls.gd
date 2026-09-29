# Focused retained-wall collider contact at one interior point of each generated span.
extends SceneTree

func _initialize() -> void:
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			output = arg.trim_prefix("--out=")
	var pc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/railbed.json")).paperclip
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	for i in 3:
		await physics_frame
	var result := []
	for span: Dictionary in pc.wall_spans:
		var rows: Array = span.samples
		var i := int(rows.size()/2) - 1
		var a: Array = rows[i]
		var b: Array = rows[i+1]
		var q := (Vector2(float(a[0]),float(a[1]))+Vector2(float(b[0]),float(b[1])))*0.5
		var d := (Vector2(float(b[0]),float(b[1]))-Vector2(float(a[0]),float(a[1]))).normalized().orthogonal()
		var y := (float(a[2])+float(a[3])+float(b[2])+float(b[3]))*0.25+0.1
		var owner := "none"
		for sign in [-1.0,1.0]:
			var start := Vector3(q.x+d.x*sign*0.3,y,q.y+d.y*sign*0.3)
			var end := Vector3(q.x-d.x*sign*0.3,y,q.y-d.y*sign*0.3)
			var hit := root.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(start,end))
			if not hit.is_empty():
				owner = str(hit.collider.name)
				if owner == "paperclip_wall_collision":
					break
		result.append({"side":span.side,"mode":span.mode,"xz":[q.x,q.y],"y":y,"first_hit":owner,
			"height_m": (float(a[2])-float(a[3])+float(b[2])-float(b[3]))*0.5})
	var report := {"spans":result,"pass":result.all(func(row): return row.first_hit == "paperclip_wall_collision"),
		"wall_faces":world.stats.get("paperclip",{}).get("wall_faces",0)}
	if not output.is_empty():
		var file := FileAccess.open(output,FileAccess.WRITE)
		file.store_string(JSON.stringify(report)+"\n")
		file.close()
	print("PAPERCLIP_WALLS ",report)
	quit(int(not report.pass))
