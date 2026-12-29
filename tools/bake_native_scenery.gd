# Export Godot's actual kit placements, collision bounds and filtered city inventory.
extends RefCounted
static func bake(world: Node, output_path := "res://../web3/public/data/native_scenery.json"):
	var items := []
	var city := []
	var barriers := []
	var landmarks := {}
	for body in world.find_children("*bridge_edge_guardrails*", "StaticBody3D", true, false):
		for shape in body.get_children():
			if not shape is CollisionShape3D or not shape.shape is BoxShape3D: continue
			var xf: Transform3D = shape.global_transform
			var half: Vector3 = shape.shape.size*.5
			var pts := []
			for corner in [Vector3(-half.x,0,-half.z),Vector3(half.x,0,-half.z),Vector3(half.x,0,half.z),Vector3(-half.x,0,half.z)]:
				var q: Vector3 = xf*corner
				pts.append([q.x,q.z])
			barriers.append({"pts":pts,"bottom":xf.origin.y-half.y,"top":xf.origin.y+half.y})
	for id in world.landmarks:
		var xf: Transform3D = world.landmarks[id].transform
		landmarks[id]=[xf.basis.x.x,xf.basis.x.y,xf.basis.x.z,0,xf.basis.y.x,xf.basis.y.y,xf.basis.y.z,0,xf.basis.z.x,xf.basis.z.y,xf.basis.z.z,0,xf.origin.x,xf.origin.y,xf.origin.z,1]
	for id: String in world.kits:
		for xf: Transform3D in world.kits[id]:
			if xf.origin.x < -2304 or xf.origin.x > 1536 or xf.origin.z < -2304 or xf.origin.z > 1024: continue
			var boxes := []
			for entry: Array in world._kit_boxes.get(id, []):
				var shape: BoxShape3D = entry[0]
				var bx: Transform3D = xf * entry[1]
				var half := shape.size * 0.5
				var ring := []
				for corner in [Vector3(-half.x,0,-half.z),Vector3(half.x,0,-half.z),Vector3(half.x,0,half.z),Vector3(-half.x,0,half.z)]:
					var q: Vector3 = bx * corner
					ring.append([q.x,q.z])
				boxes.append({"pts":ring,"bottom":bx.origin.y-half.y,"top":bx.origin.y+half.y})
			items.append({"id":id,"source":world._bld(id).trim_prefix("res://assets/"),"matrix":[xf.basis.x.x,xf.basis.x.y,xf.basis.x.z,0,xf.basis.y.x,xf.basis.y.y,xf.basis.y.z,0,xf.basis.z.x,xf.basis.z.y,xf.basis.z.z,0,xf.origin.x,xf.origin.y,xf.origin.z,1],"boxes":boxes})
	# Keep the original JSON precision and audit fields in the export.
	# Only paths can be overridden by the December catalog at runtime.
	var catalog := {}
	if FileAccess.file_exists(world.DT_CAT):
		for entry in JSON.parse_string(FileAccess.get_file_as_string(world.DT_CAT)).buildings:
			catalog[entry.slug] = entry
	for b: Dictionary in world.dt_list:
		if world.dt_skip.has(b.slug): continue
		var p: Array = b.position
		if p[0] < -2304 or p[0] > 1536 or p[2] < -2304 or p[2] > 1024: continue
		var entry: Dictionary = catalog.get(b.slug, b)
		entry.path = b.path
		entry.lod1 = b.lod1
		city.append(entry)
	var path: String = output_path
	FileAccess.open(path, FileAccess.WRITE).store_string(JSON.stringify({"barriers":barriers,"kits":items,"city":city,"landmarks":landmarks}))
	print("NATIVE SCENERY kits=",items.size()," city=",city.size())
