extends "res://../tools/bake_welborn.gd"
## Hand-set trail approaches, bound to the graded raster instead of a flat
## slab. This tooling is offline. The runtime loads one modest shared mesh.
## godot --headless --path game -s ../tools/bake_welborn_paths.gd -- --write
var city
var trail := PackedVector2Array()
var points := {}
const STONE := Color("cdad82")
const HEM := Color("a97951")
const APRON := Color("cfb690")
const IVORY := Color("e6caa1")

func _initialize(): _run.call_deferred()

func _run():
	city = load("res://world/world_builder.gd").new()
	city.world_json = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	load("res://world/deck_clean.gd").clean(city.world_json)
	city.terrain = load("res://world/terrain.gd").new(true)
	city.prepare_ground_raster(false)
	for i in [24,11]:
		for v in city.world_json.trail[i]:
			var delta := Vector2(v[0],v[1])-SITE.ORIGIN
			var local := Vector2(delta.dot(SITE.ALONG),delta.dot(SITE.OUT))
			if local.x > -127. and local.x < 285.: trail.append(local)
	material.shader = load(DEST+"commons.gdshader")
	rng.seed = 29601
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for area in SITE.APRONS:
		patch(area[0],area[1],area[2],area[3],false)
		for path in area[4]:
			patch(path[0]-path[1],minf(area[1],path[0]+path[1]),area[3],0.,true)
	surface.index()
	var mesh := surface.commit()
	mesh.surface_set_material(0,material)
	print("COMMONS paths ",mesh.surface_get_array_index_len(0)/3," triangles ",mesh.get_aabb())
	if "--write" in OS.get_cmdline_user_args():
		valid = ResourceSaver.save(mesh,SITE.DIR+"paths.res",ResourceSaver.FLAG_COMPRESS)==OK
	city.terrain.free()
	city.free()
	quit(0 if valid else 1)

func _trail_z(x:float) -> float:
	for i in trail.size()-1:
		var a:=trail[i]
		var b:=trail[i+1]
		if x>=minf(a.x,b.x) and x<=maxf(a.x,b.x) and absf(a.x-b.x)>.01:
			return lerpf(a.y,b.y,inverse_lerp(a.x,b.x,x))
	push_error("Missing SRT at ",x)
	valid=false
	return 15.

func at(x:float,z:float) -> Vector3:
	var key:=Vector2(x,z)
	if not points.has(key):
		var q:=SITE.to_map(x,z)
		var y: float = city.terrain.height(q.x,q.y)
		# The trail has a 20 cm visual lift. Meet it with a shallow bevel.
		y+=.062+.109*smoothstep(-2.85,-1.88,z-_trail_z(x))
		points[key]=Vector3(x,y,z)
	return points[key]

func patch(a:float,b:float,start:float,end:float,link:bool):
	var n:=ceili((b-a)/.726)
	var rows:=ceili(((_trail_z((a+b)*.5)-1.81) if link else end)-start)*2
	rows = maxi(rows,3)
	var prev:=PackedVector3Array()
	for i in n+1:
		var x:=lerpf(a,b,float(i)/n)
		var finish:=_trail_z(x)-1.61 if link else end
		var col:=PackedVector3Array()
		for j in rows+1:
			col.append(at(x,lerpf(start,finish,float(j)/rows)))
			if j==0 or i==0: continue
			var normal: Vector3 = (col[j]-col[j-1]).cross(col[j-1]-prev[j-1]).normalized()
			var rim:=link and (i==1 or i==n)
			var tint:=HEM if rim else (IVORY if link else (APRON if a>0. else STONE))
			tone(tint,0.,6. if link or rim else 7.)
			quad(prev[j-1],col[j-1],col[j],prev[j],normal)
		prev=col
