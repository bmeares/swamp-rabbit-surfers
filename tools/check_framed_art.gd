extends SceneTree
# Inspect generated home art geometry without a world boot or user saves.
const KIT := preload("res://home/decor_kit.gd")
var failed := false
func check(ok: bool,message: String):
	print("FRAMED_ART %s %s" % ["PASS" if ok else "FAIL",message])
	failed=failed or not ok

func front_faces(n: Node3D) -> Array:
	var result := []
	var mesh: Mesh=n.get_node("Mesh").mesh
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
		var colors: PackedColorArray=arrays[Mesh.ARRAY_COLOR]
		var indices: PackedInt32Array=arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
		if indices.is_empty():
			for i in vertices.size(): indices.append(i)
		for j in range(0,indices.size(),3):
			var a: int=indices[j]
			var b: int=indices[j+1]
			var c: int=indices[j+2]
			if normals[a].z<0.99: continue
			var poly := PackedVector2Array([Vector2(vertices[a].x,vertices[a].y),Vector2(vertices[b].x,vertices[b].y),Vector2(vertices[c].x,vertices[c].y)])
			result.append({"poly":poly,"z":vertices[a].z,"color":colors[a]})
	return result

func area(poly: PackedVector2Array) -> float:
	var value := 0.0
	for i in poly.size(): value+=poly[i].cross(poly[(i+1)%poly.size()])
	return absf(value)*0.5

func _initialize():
	var catalog: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://home/decor.json"))
	var items: Array=[]
	for item: Dictionary in catalog.items:
		if item.id in ["falls_print","map_print","landscape"]: items.append(item)
	items.append({"id":"keepsake_wall","w":2,"d":1,"h":0.6})
	for item: Dictionary in items:
		var node: Node3D=KIT.build(item)
		var fronts := front_faces(node)
		var overlap := 0.0
		for i in fronts.size():
			for j in range(i+1,fronts.size()):
				var a: Dictionary=fronts[i]
				var b: Dictionary=fronts[j]
				if absf(a.z-b.z)>0.00001 or a.color.is_equal_approx(b.color): continue
				for polygon: PackedVector2Array in Geometry2D.intersect_polygons(a.poly,b.poly): overlap+=area(polygon)
		check(overlap<0.000001,"%s has no differently colored coplanar front faces (overlap %.6f m2)" % [item.id,overlap])
		if item.id=="falls_print":
			var cream_front := -INF
			var backing_front := -INF
			for face: Dictionary in fronts:
				var color: Color=face.color
				var rgb := Vector3(color.r,color.g,color.b)
				var cream := Color("f4efe3")*Color(0.96,0.96,0.96,1)
				var backing := Color("3a2c22")*Color(0.96,0.96,0.96,1)
				if rgb.distance_to(Vector3(cream.r,cream.g,cream.b))<0.01: cream_front=maxf(cream_front,face.z)
				if rgb.distance_to(Vector3(backing.r,backing.g,backing.b))<0.01: backing_front=maxf(backing_front,face.z)
			var picture: MeshInstance3D=node.get_node("Picture")
			check(cream_front-backing_front>=0.00399 and picture.position.z-cream_front>=0.00399,
				"Falls print layers have 4 mm clearance: backing %.4f, mat %.4f, image %.4f" % [backing_front,cream_front,picture.position.z])
		node.free()
	check(items.size()==4,"all shared framed-art recipes checked")
	quit(1 if failed else 0)
