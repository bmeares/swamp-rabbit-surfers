extends RefCounted
## Static mesh batches for the Swamp Rabbit Café, plus a short join to the
## existing trail and seats shared with the city's other meeting places.
const PLAN = preload("res://world/mill_village.gd")
const FONT = preload("res://ui/ui_fonts.gd")
const TREES = preload("res://world/canopy.gd")

static func _nameplate(host, words: String, p: Vector3, yaw: float, height: float, lower := false):
	var l := Label3D.new()
	l.font = FONT.heading() if lower else FONT.bold()
	l.pixel_size = height/84.
	l.font_size = 84
	l.text = words
	l.modulate = Color("fff0d5")
	l.outline_size = 0
	l.double_sided = false
	l.position = p
	l.rotation.y = yaw
	l.visibility_range_end = clampf(height*156.,32.,162.)
	host.add_child(l)

static func _join_trail(site: Node3D,city):
	var v := SurfaceTool.new()
	v.begin(Mesh.PRIMITIVE_TRIANGLES)
	var last := PackedVector3Array()
	for i in 9:
		var f := i*.125
		var points := PackedVector3Array()
		for j in 7:
			var t := j/6.
			var z := lerpf(-5.85,-1.99,t)+f*f*lerpf(-.82,1.1,t)
			var q:=Vector2(lerpf(55.6,57.17+(z+5.)*.448,f),z)
			var raw := PLAN.foot(q,.073)
			var world := PLAN.world(q)
			var y:float=city.ground(world,true).y-PLAN.BASE.y
			raw.y=lerpf(raw.y,y+.056,smoothstep(0.,1.,f))
			points.append(raw)
			if i*j==0: continue
			for vertex in [last[j-1],points[j-1],raw,last[j-1],raw,last[j]]:
				v.set_normal(Vector3.UP)
				v.set_color(Color("c5af94").srgb_to_linear())
				v.set_uv(Vector2(5.,0.))
				v.add_vertex(vertex)
		last=points
	# The apron opens gently at each street. Sample the physical height map
	# so the outside edge stays with the road as it descends toward the river.
	for drive: Array in PLAN.ENTRIES:
		var start:Vector2=drive[0]
		var via:Vector2=drive[1]
		var end:Vector2=drive[2]
		var count:=ceili(start.distance_to(end)/.9)
		var width:float=drive[3]
		for i in count+1:
			var f:=float(i)/count
			var center:=start.lerp(via,f).lerp(via.lerp(end,f),f)
			var side:=Vector2.RIGHT.rotated(drive[4]*smoothstep(.24,1.,f))
			side *= width + 2.68*pow(smoothstep(.72,1.,f),2.)
			var strip:=PackedVector3Array()
			for j in 13:
				var q:=center+side*(j/6.-1.)*signf(start.y*-1.)
				var raw:=PLAN.foot(q,.052)
				var y:float=city.ground(PLAN.world(q),true,false).y-PLAN.BASE.y
				raw.y=lerpf(raw.y,y+.067,smoothstep(0.,.16,f))
				strip.append(raw)
				if i*j==0: continue
				for vertex in [last[j-1],strip[j-1],raw,last[j-1],raw,last[j]]:
					v.set_normal(Vector3.UP)
					v.set_color(Color("807d76").srgb_to_linear())
					v.set_uv(Vector2(1.,0.))
					v.add_vertex(vertex)
			last=strip
	v.index()
	var join:=MeshInstance3D.new()
	join.mesh=v.commit()
	join.mesh.surface_set_material(0,preload("res://world/market/mill_ground.res").surface_get_material(0))
	join.visibility_range_end=194.
	join.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	site.add_child(join)

static func build(parent):
	var site := Node3D.new()
	site.name="CafeYard"
	parent.add_child(site)
	site.transform=PLAN.frame()
	for entry in [["mill_yard",409.],["mill_east",282.],["mill_ground",246.],
			["mill_play",141.],["mill_picnic",145.],["mill_borders",113.],["mill_cycles",93.],["mill_post",157.]]:
		var model:=MeshInstance3D.new()
		model.name=entry[0]
		model.mesh=load("res://world/market/%s.res"%entry[0])
		model.visibility_range_end=entry[1]
		model.visibility_range_end_margin=6.
		if model.name=="mill_ground": model.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		site.add_child(model)
	_join_trail(site,parent.city)
	# December 2026: boards, door and window on the coffee bar's bare walls, a garden bed on the lawn (assets-src/december24/unity/cafe.py)
	var corner_scene: PackedScene = load("res://assets/v3/unity/cafe_corner.glb") as PackedScene if ResourceLoader.exists("res://assets/v3/unity/cafe_corner.glb") else null
	if corner_scene != null:
		var corner: Node3D = corner_scene.instantiate()
		corner.name="CafeCorner"
		preload("res://world/unity_grounds.gd")._show(corner,64.,190.)
		var walls := corner.get_node_or_null("bar_walls") as GeometryInstance3D
		if walls: walls.visibility_range_end=210.
		site.add_child(corner)
	_nameplate(site,"SWAMP  RABBIT",Vector3(5.177,4.331,-20.61),PI*.5,.823)
	_nameplate(site,"BAKERY",Vector3(2.053,4.875,18.23),PI*.5,.867)
	_nameplate(site,"Coffee Bar",PLAN.foot(Vector2(39.86,30.39),3.093),PI-.044,.459,true)
	_nameplate(site,"ON THE TRAIL",PLAN.foot(PLAN.POST,2.335)+Vector3.BACK.rotated(Vector3.UP,.364)*.168,.364,.209)
	for p:Vector2 in PLAN.SEATS:
		for side:float in [-.458,.458]:
			var pos:=PLAN.foot(p+Vector2(side,0.),.586)
			parent.seats.append([site.transform*pos,PLAN.YAW,"Café on the trail"])
	for i in PLAN.SHADE.size():
		var kind:PackedScene=[parent.MAPLE,parent.DOGWOOD,parent.DOGWOOD][i%3]   # (a limbed crepe myrtle is a stump with one brown clump in winter)
		var tree:=kind.instantiate() as Node3D
		var paint := TREES.material(kind.resource_path,TREES.season)
		var h := TREES.limbed_height(kind.resource_path.get_file().get_basename())
		tree.scale *= ([11.2,6.4,7.6][i%3]+i*.169)/maxf(1.,h)
		tree.position=PLAN.foot(PLAN.SHADE[i],-.087)
		tree.rotation.y=2.376*i
		for part in tree.find_children("*","MeshInstance3D",true,false):
			part.material_override=paint
			part.visibility_range_end=211.
		site.add_child(tree)
