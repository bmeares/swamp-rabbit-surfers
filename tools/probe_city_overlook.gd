# Read-only source/height classification for the City OSM overlook ribbon.
extends SceneTree

const ROAD_INDEX := 2719
const CAP_POINT := Vector2(-20.00678,82.94396)

func _initialize() -> void:
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	var road: Dictionary = data.roads[ROAD_INDEX]
	var points := PackedVector2Array()
	for q in road.pts:
		points.append(Vector2(q[0],q[1]))
	var sites := []
	for p in [CAP_POINT,Vector2(-20.0,84.0),Vector2(-21.1314,82.8686),Vector2(-20.0,81.4171)]:
		var local: Vector3 = world.falls.affine_inverse()*Vector3(p.x,0.0,p.y)
		sites.append({"xz":p,"falls_local_xz":Vector2(local.x,local.z),
			"inside_falls":world._in_falls(p),"dem_y":world.terrain.height(p.x,p.y),
			"falls_y":world.falls_y(p),"street_over_falls":world._street_over_falls(p)})
	var segments := []
	for i in points.size()-1:
		var mid := (points[i]+points[i+1])*0.5
		segments.append({"index":i,"mid":mid,"inside_falls":world._in_falls(mid),
			"falls_y":world.falls_y(mid),"dem_y":world.terrain.height(mid.x,mid.y),
			"street_over_falls":world._street_over_falls(mid)})
	var result := {"road_index":ROAD_INDEX,"road_name":road.name,"road_class":road["class"],
		"point_count":points.size(),"points":points,"sites":sites,"segments":segments,
		"city_overlook_replaced":int(world.road_stats.get("city_overlook_replaced",0)),
		"builder_sha256":FileAccess.get_sha256("res://world/world_builder.gd"),
		"plan_sha256":FileAccess.get_sha256("res://data/falls_district.json")}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--report="):
			var f := FileAccess.open(arg.trim_prefix("--report="),FileAccess.WRITE)
			if f: f.store_string(JSON.stringify(result,"\t"))
	print("CITY_OVERLOOK "+JSON.stringify(result))
	quit()
