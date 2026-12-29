extends SceneTree
# Fast surface topology/data regression without a world boot or GPU.
class FlatTerrain extends Node3D:
	var origin := Vector2.ZERO
	var px := 4.0
	var bump := 0.0
	func vertex(x: float,z: float) -> float: return bump if is_equal_approx(x,4.0) and is_equal_approx(z,4.0) else 0.0
	func height(x: float, z: float) -> float:
		var bx := floorf(x/px)*px
		var bz := floorf(z/px)*px
		var fx := (x-bx)/px
		var fz := (z-bz)/px
		var h0 := vertex(bx,bz)
		var h1 := vertex(bx+px,bz)
		var h2 := vertex(bx,bz+px)
		var h3 := vertex(bx+px,bz+px)
		return h0+(h1-h0)*fx+(h3-h1)*fz if fx>=fz else h0+(h3-h2)*fx+(h2-h0)*fz
	func s_main_bridge_grade(_p: Vector2) -> Vector2: return Vector2.ZERO

var failed := false
func check(ok: bool, message: String):
	print("SURFACE %s %s" % ["PASS" if ok else "FAIL",message])
	failed = failed or not ok

func _initialize():
	var w = load("res://world/world_builder.gd").new()
	var flat := FlatTerrain.new()
	w.terrain = flat
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var clip := PackedVector2Array([Vector2(4,1),Vector2(6,1),Vector2(6,3),Vector2(4,3)])
	var a := [Vector2(0,0),0.0,0.0,2.0,10.0]
	var b := [Vector2(10,0),10.0,0.0,2.0,10.0]
	var c := [Vector2(0,10),0.0,1.0,2.0,10.0]
	w._surface_clip_tri(st,a,b,c,0.025,[clip])
	var arrays := st.commit_to_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var area := 0.0
	var valid_uv := true
	var up := true
	for i in range(0,vertices.size(),3):
		var cross_y := (vertices[i+1]-vertices[i]).cross(vertices[i+2]-vertices[i]).y
		# Godot's clockwise front winding faces up despite mathematical cross -Y.
		up = up and cross_y < 0.0
		area += absf(cross_y)*0.5
	for i in vertices.size():
		valid_uv = valid_uv and absf(uv[i].x-vertices[i].x)<0.0001 and absf(uv[i].y-vertices[i].z*0.1)<0.0001
	check(absf(area-46.0)<0.001,"rendered triangle preserves 4 m2 interior hole: area %.4f" % area)
	check(valid_uv and up,"clipped vertices preserve continuous lane UVs and front winding")
	for bump: float in [0.01,0.08]:
		flat.bump=bump
		var fit := SurfaceTool.new()
		fit.begin(Mesh.PRIMITIVE_TRIANGLES)
		w._surface_clip_tri(fit,a,b,c,w.PARKING_LIFT,[],true)
		var fa := fit.commit_to_arrays()
		var fv: PackedVector3Array = fa[Mesh.ARRAY_VERTEX]
		var worst := 0.0
		for j in range(0,fv.size(),3):
			for weights in [Vector3(0.333333,0.333333,0.333334),Vector3(0.5,0.5,0),Vector3(0,0.5,0.5),Vector3(0.5,0,0.5)]:
				var p: Vector3=fv[j]*weights.x+fv[j+1]*weights.y+fv[j+2]*weights.z
				worst=maxf(worst,absf(p.y-w.PARKING_LIFT-flat.height(p.x,p.z)))
		check(worst<=w.PARKING_PLANAR_ERROR+0.00001,"parking planarity max height error %.6f <= 0.018m (%.2fm saddle, %d triangles)" % [worst,bump,fv.size()/3])
		check((fv.size()==3)==(bump<=w.PARKING_PLANAR_ERROR),"only bounded near-planar parking collapses to one triangle")
	flat.bump=0.0
	w._parking_surfaces()
	# A ray grazes a distant lot vertex at this porch flag. The closest
	# projected edge of the surveyed lot is over 16 m away.
	check(not w._on_parking(Vector2(981.27478, 949.62146)), "Grass at a porch was marked as parking")
	var holes := 0
	for h in w._parking_holes.values(): holes += h.size()
	check(w.road_stats.parking_surfaces>800 and holes>100,"real county lot pavement: %d lots, %d islands" % [w.road_stats.parking_surfaces,holes])
	# A synthetic island entirely inside a tile must remain vegetation rather than asphalt.
	var ring := PackedVector2Array([Vector2(0,0),Vector2(10,0),Vector2(10,10),Vector2(0,10)])
	w._parking_grid = {Vector2i.ZERO:[ring]}
	w._parking_holes = {hash(ring):[clip]}
	check(w._on_parking(Vector2(1,1)) and not w._on_parking(Vector2(5,2)),"planting/walking mask preserves interior landscape island")
	var edge_tree: Vector2 = w._parking_tree_spot(Vector2(5,3.2))
	check(edge_tree!=Vector2.INF and not w._on_parking(edge_tree) and w._parking_tree_spot(Vector2(8,5))==Vector2.INF,"mapped/aerial trunks near islands move clear; trunks deep in asphalt are rejected")
	w.free()
	flat.free()
	quit(1 if failed else 0)
