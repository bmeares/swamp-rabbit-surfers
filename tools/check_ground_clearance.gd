extends SceneTree
# Ground/pavement regressions: no world boot, GPU or user save required.
class RidgeTerrain extends Node3D:
	var origin := Vector2.ZERO
	var px := 4.0
	func knot(x: float,z: float) -> float:
		return 0.08 if is_equal_approx(x,4.0) and is_zero_approx(z) else 0.0
	func height(x: float,z: float) -> float:
		var base := Vector2(floorf(x/px)*px,floorf(z/px)*px)
		var f := (Vector2(x,z)-base)/px
		var nw := knot(base.x,base.y)
		var ne := knot(base.x+px,base.y)
		var sw := knot(base.x,base.y+px)
		var se := knot(base.x+px,base.y+px)
		return nw*(1.0-f.x)+ne*(f.x-f.y)+se*f.y if f.x>=f.y else nw*(1.0-f.y)+sw*(f.y-f.x)+se*f.x
	func s_main_bridge_grade(_p: Vector2) -> Vector2: return Vector2.ZERO

var failed := false
func check(ok: bool,message: String):
	print("GROUND_CLEARANCE %s %s" % ["PASS" if ok else "FAIL",message])
	failed = failed or not ok

func _initialize():
	var w = load("res://world/world_builder.gd").new()
	var ridge := RidgeTerrain.new()
	w.terrain=ridge
	var records := [[Vector2(0,0),0.0,0.0,2.0,16.0],[Vector2(16,0),16.0,0.0,2.0,16.0],[Vector2(0,16),0.0,1.0,2.0,16.0]]
	# The former midpoint/centroid shortcut saw zero error at all four probes.
	check([Vector2(8,0),Vector2(8,8),Vector2(0,8),Vector2.ONE*16.0/3.0].all(func(p): return is_zero_approx(ridge.height(p.x,p.y))),"fixture ridge is hidden from the old four terrain probes")
	for exact: bool in [false,true]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		w._tri_terrain_grid(st,records[0],records[1],records[2],w.Y.roads,false,exact)
		var arrays := st.commit_to_arrays()
		var vertices: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		var uvs: PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
		var minimum := INF
		var area := 0.0
		var continuous := true
		for i in range(0,vertices.size(),3):
			area+=absf((vertices[i+1]-vertices[i]).cross(vertices[i+2]-vertices[i]).y)*0.5
			# Dense barycentric samples cover triangle interiors, not just
			# the same probes used by the surface fitting implementation.
			for j in 13:
				for k in range(13-j):
					var p: Vector3=vertices[i]+(vertices[i+1]-vertices[i])*float(j)/12.0+(vertices[i+2]-vertices[i])*float(k)/12.0
					minimum=minf(minimum,p.y-ridge.height(p.x,p.z))
		for i in vertices.size():
			continuous=continuous and uvs[i].distance_to(Vector2(vertices[i].x,vertices[i].z/16.0))<0.0001
		check(minimum>=w.Y.roads-0.00001,"pavement clears hidden terrain ridge: exact=%s minimum=%.6fm triangles=%d" % [exact,minimum,vertices.size()/3])
		check(absf(area-128.0)<0.001 and continuous,"road coverage and continuous painted-line UVs survive terrain fitting")
	# Exact fitting must still collapse an actually flat patch. Otherwise the
	# correctness repair would inflate every flat street and sidewalk mesh.
	for exact: bool in [false,true]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var flat_records := records.duplicate(true)
		for record: Array in flat_records: record[0]+=Vector2(32,32)
		w._tri_terrain_grid(st,flat_records[0],flat_records[1],flat_records[2],w.Y.roads,false,exact)
		var arrays := st.commit_to_arrays()
		check(arrays[Mesh.ARRAY_VERTEX].size()==3,"flat pavement remains one triangle: exact=%s" % exact)
	ridge.free()
	var terrain=load("res://world/terrain.gd").new()
	w.terrain=terrain
	w._lm_pad_grade()
	var lm: Dictionary={}
	for row: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://data/landmarks.json")):
		if row.id=="hampton_station": lm=row; break
	var xf: Transform3D=w._lm_xf(lm)
	var minimum := INF
	for x in range(-58,53,2):
		for z in range(-82,83,2):
			if x < -46 and z < -70: continue
			var p: Vector3=xf*Vector3(x,0,z)
			minimum=minf(minimum,p.y-terrain.height(p.x,p.z))
	check(minimum>=w.LM_GROUND_CLEARANCE-0.00001,"entire rotated Hampton plaza, including pad edges, clears grass: minimum=%.6fm" % minimum)
	check(is_zero_approx(w._lm_ground_lift("liberty_bridge")) and is_zero_approx(w._lm_ground_lift("unknown_landmark")),"bridges and landmarks without authored flat floors keep their placement")
	check(is_equal_approx(w._lm_ground_lift("peace_center"),w.LM_GROUND_CLEARANCE),"zero-height authored plazas share the same render/collision clearance")
	w.free()
	terrain.free()
	quit(1 if failed else 0)
