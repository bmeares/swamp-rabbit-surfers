extends SceneTree
# Two mapped strips must retain both outside edges and exactly one surface
# in their shared part, even when their tiles stream in the opposite order.
const FIXTURE := preload("res://../tools/check_surface_layers.gd")
var failures := 0

func _initialize():
	for kind in ["sidewalk", "roads_pedestrian", "roads_trunk", "crosswalk"]:
		for reverse in [false,true]:
			check_strips(kind,reverse)
	quit(int(failures > 0))

func check_strips(kind: String, reverse: bool):
	var w = load("res://world/world_builder.gd").new()
	var terrain := FIXTURE.FlatTerrain.new()
	w.terrain = terrain
	var first := PackedVector2Array([Vector2(90,-350),Vector2(110,-350)])
	var second := PackedVector2Array([Vector2(115,-349),Vector2(95,-349)])
	w._index_main_paving(first[0], first[1])
	var up: float = w.Y.sidewalk
	if kind == "roads_pedestrian": up = w.Y.roads - w.PED_RIBBON_DROP
	if kind == "roads_trunk": up = w.Y.roads
	if kind == "crosswalk": up = w.Y.roads + w.CROSSWALK_ROAD_LIFT
	w._ribbons(kind,[first,second],2.0,up,Color.WHITE)
	var order := PackedInt32Array([1,0,0,0]) if reverse else PackedInt32Array([0,0,1,0])
	var pending: Array = w._ribbon_emit(0, order)
	while not pending.is_empty():
		pending = pending[0].call()
	var faces := []
	for entry: Array in w.sts.values():
		var arrays: Array = entry[0].commit_to_arrays()
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i in range(0,verts.size(),3):
			var tri := PackedVector2Array()
			for j in 3:
				tri.append(Vector2(verts[i+j].x,verts[i+j].z))
			faces.append(tri)
	var bad := 0
	var samples := [95.19,98.37,102.11,107.43,109.58]
	if kind != "crosswalk":
		# Both exposed cap edges and the parts meeting the other strip.
		samples.append_array([94.79,110.23])
	for x in samples:
		for y in [-350.84,-350.18,-349.77,-349.31,-348.37,-348.09]:
			var p := Vector2(x,y)
			var count := 0
			for tri in faces:
				if Geometry2D.point_is_inside_triangle(p,tri[0],tri[1],tri[2]): count += 1
			if count != 1:
				print("PAVING ",kind," at ",p," expected one face, got ",count)
				bad += 1
	print("PAVING ",kind," reverse=",reverse," missing or doubled=",bad)
	failures += bad
	w.free()
	terrain.free()
