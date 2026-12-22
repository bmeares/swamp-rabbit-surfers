extends SceneTree
## Cook small plantings in the same local frame as the Falls. Rebuild with
## godot --headless --path game -s ../tools/bake_river_garden.gd -- --write
const Flowers = preload("res://../tools/reedy_plants.gd")
const GARDEN := "res://world/market/reedy_garden.res"
var plants := Flowers.new(4153,false)
var heights: Dictionary
var banks: Dictionary

func _initialize():
	var core := preload("res://assets/v3/falls_core.glb").instantiate()
	var terrain: MeshInstance3D = core.find_child("falls_park_terrain",true,false)
	var water: MeshInstance3D = core.find_child("water",true,false)
	for p: Vector3 in terrain.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		heights[Vector2i(roundi(p.x),roundi(p.z))] = p.y
	for p: Vector3 in water.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var row := roundi(p.z*4.)
		var span: Vector2 = banks.get(row,Vector2(p.x,p.x))
		banks[row] = Vector2(minf(span.x,p.x),maxf(span.y,p.x))
	assert(heights.size()==125*81 and banks.size()==321)
	# Drift in loose groups along the actual shoreline, with breaks around
	# both ends of the stepping stones and the paths below Liberty Bridge.
	for side in [-1,1]:
		for i in 107:
			var row := i*3-159
			if row>=-24 and row<=0: continue
			var z := row*.25
			var span:Vector2 = banks[row]
			var coast := span.x if side<0 else span.y
			var offset := plants.rng.randf_range(.38,1.68)
			var x:float = coast+side*offset
			var p := Vector3(x,height(x,z),z)
			var rise := absf(height(x+.52,z)-height(x-.52,z))
			if rise>.86 or minf(absf(z-4.),absf(z-18.))<1.2: continue
			var r := plants.rng.randf_range(.36,.84)
			if z>2.:
				if offset<.76 or i%3==2: continue
				r*=.77
			var hue := plants.rng.randi_range(0,4)
			plants.meadow(p,r,6,0 if i%4 else 3,hue)
		# Hydrangeas above the waterline on the sloping lawns.
		for i in 24:
			var row := -152+i*5
			var z := row*.25
			var span:Vector2 = banks[row]
			var x:float = (span.x if side<0 else span.y)+side*plants.rng.randf_range(2.,5.)
			if absf(z+19.)<3. or absf(z+8.)<2.: continue
			plants.meadow(Vector3(x,height(x,z),z),1.12,11,8,[0,4,3,1][i/3%4])
	core.free()
	var bouquet := plants.finish()
	print("RIVER GARDEN ",plants.count," triangles, ",bouquet.get_surface_count()," surface")
	if plants.count>=24000 or bouquet.get_surface_count()!=1:
		quit(1)
		return
	if "--write" in OS.get_cmdline_user_args():
		var result := ResourceSaver.save(bouquet,GARDEN,ResourceSaver.FLAG_COMPRESS)
		if result!=OK:
			quit(result)
			return
	quit()

func height(x:float,z:float)->float:
	var v:=Vector2i(floori(x),floori(z))
	var a := lerpf(heights[v],heights[v+Vector2i.RIGHT],x-v.x)
	var b := lerpf(heights[v+Vector2i.DOWN],heights[v+Vector2i.ONE],x-v.x)
	return lerpf(a,b,z-v.y)
