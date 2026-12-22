extends SceneTree
var failures:=0
func _initialize(): call_deferred("run")
func check(ok: bool,text: String):
	print("POINSETT_LOD ","PASS " if ok else "FAIL ",text)
	if not ok: failures+=1
func masses(host: Node) -> Array:
	return host.find_children("buildings_dt_*","MeshInstance3D",true,false)
func run():
	check_streaming(true)
	check_streaming(false)
	print("POINSETT_LOD DONE failures=",failures); quit(1 if failures else 0)
func check_streaming(prepared:bool):
	var w=load("res://world/world_builder.gd").new(); w._dt_load()
	if not prepared:
		w._dt_prepared.clear()
		w._dt_prepared_loaded=true
	var b={}; var key:=Vector2i.ZERO
	for k in w.dt_tiles:
		for row in w.dt_tiles[k].b:
			if row.slug=="dt_p0088_m0416": b=row; key=k
	w.dt_tiles[key].b=[b]
	var source=load(b.path).instantiate()
	var collisions: int=source.find_children("*","CollisionObject3D",true,false).size()
	source.free()
	var mesh: Mesh=null
	for detailed in [false,true]:
		w.detail_bubble_active=detailed
		var host:=Node3D.new()
		w._dt_add(key,host,0)
		var rows:=masses(host)
		check(rows.size()==1,"one massing owner with detail bubble "+str(detailed))
		if rows.size()==1:
			check(rows[0].visibility_range_begin==0 and rows[0].visibility_range_end==w._dt_far_range(),"original massing spans every near distance")
			if mesh==null: mesh=rows[0].mesh
			else: check(rows[0].mesh==mesh,"detail bubble retains the same original roof mesh")
		check(host.find_children("*","CollisionObject3D",true,false).size()==collisions,"original near collision hull remains unchanged")
		check(host.find_children("hero_facade_*","Node3D",true,false).size()==2,"hotel and adjacent block facades remain")
		if detailed:
			var detail: Node=w._dt_detail(key,host)
			check(masses(detail).is_empty() and masses(host).size()==1,"detail bubble cannot duplicate or replace hotel roof")
		host.free()
	var paths: Array=w._dt_far_paths(key)
	check(b.path in paths and not b.lod1 in paths,"threaded far prefetch requests original massing")
	var scenes: Dictionary={}
	# Keep the original prefetch keys, but resolve the same cooked scenes as
	# WorldBuilder._dt_far() does. Also exercise a build without that cache.
	for path in paths: scenes[path]=w._dt_scene(path)
	var far:=Node3D.new(); w._dt_far_add(key,far,0,scenes)
	var far_rows:=masses(far)
	check(far_rows.size()==1 and far_rows[0].mesh==mesh,"far streaming uses the same roof mesh as near")
	check(far.find_children("hero_facade_*","Node3D",true,false).size()==2,"far view retains both authored facades")
	check(far.find_children("*","CollisionObject3D",true,false).is_empty(),"far visual does not add collision hulls")
	far.free(); w.free()
