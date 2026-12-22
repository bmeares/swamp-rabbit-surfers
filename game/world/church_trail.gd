extends RefCounted
## The four-board railing, trail lamps and slow zone at the crossing.
const RAIL := preload("res://world/market/greenway_rail.res")
const BANK := preload("res://world/market/bank_rail.res")
const LAMP := preload("res://world/market/greenway_lamp.res")
const SIGN := preload("res://world/market/slow_zone.res")
const U := Vector3.UP
const SOUTH := [Vector2(204.5,340.66),Vector2(210.3,341.8),Vector2(233.,348.9),Vector2(236.7,351.7)]

static func build(places: Node):
	var trail := Curve2D.new()
	for q in SOUTH: trail.add_point(q)
	var len := trail.get_baked_length()
	var rails := StaticBody3D.new()
	rails.name = "ChurchStreetPassage"
	places.add_child(rails)
	for side: float in [-1.,1.]:
		var frames: Array[Transform3D] = []
		var bank := side>0.
		var prev := Vector3.ZERO
		var start := 0. if side<0 else 4.
		var count := ceili((len-start)/2.1)
		for i in count+1:
			var at := lerpf(start,len,float(i)/count)
			if side>0.: at = len+start-at
			var q := trail.sample_baked(at)
			var axis := trail.sample_baked(maxf(0.,at-.8)).direction_to(trail.sample_baked(minf(len,at+.8)))
			var rim := q+Vector2(-axis.y,axis.x)*(2.29 if bank else 2.43)*side
			var base_y: float = places.city.ground(q,true).y
			if bank:
				# The survey rises steeply on this side. Keep the posts out
				# of the hillside and let the masonry step down to the path.
				var edge: float = places.city.ground(rim,true).y
				var plinth := .427*smoothstep(4.,12.,at)*(1.-smoothstep(24.,len,at))
				base_y += clampf(edge-base_y-.13,plinth,1.3)
			var pos := Vector3(rim.x,base_y,rim.y)
			if i>0:
				var d := pos-prev
				var z := d.cross(U).normalized()
				# Let the beams follow the grade while keeping the posts plumb.
				frames.append(Transform3D(Basis(d*.5,U,z),(pos+prev)*.5))
				var shape := CollisionShape3D.new()
				var box := BoxShape3D.new()
				box.size = Vector3(d.length()+.025,2.91 if bank else 1.29,.267)
				shape.shape = box
				shape.transform = Transform3D(Basis(d.normalized(),z.cross(d.normalized()),z),(pos+prev)*.5+U*(-.25 if bank else .56)+z*.033)
				rails.add_child(shape)
			prev = pos
		var rail := MultiMesh.new()
		rail.transform_format = MultiMesh.TRANSFORM_3D
		rail.mesh = BANK if bank else RAIL
		rail.instance_count = frames.size()
		for i in frames.size(): rail.set_instance_transform(i,frames[i])
		var mesh := MultiMeshInstance3D.new()
		mesh.name = "MasonryAndTimber" if bank else "BlackTimber"
		mesh.multimesh = rail
		mesh.visibility_range_end = 100.
		places.add_child(mesh)
	for i in 4:
		var at := 5.32+6.22*i
		var q := trail.sample_baked(at)
		var axis := trail.sample_baked(at-.4).direction_to(trail.sample_baked(at+.4))
		var outside := axis.orthogonal()
		var p := q+outside*2.596
		var lamp = places._at("ChurchLantern",LAMP,p,0.,true,90.)
		lamp.position.y = places.city.ground(q,true).y
		if i in [1,2]:
			var light := OmniLight3D.new()
			light.position = Vector3(-outside.x*.45,2.405,-outside.y*.45)
			light.light_color = Color("ffbf73")
			light.omni_range = 5.6
			light.light_energy = 2.28
			light.distance_fade_enabled = true
			light.distance_fade_begin = 23.
			light.distance_fade_length = 9.
			lamp.add_child(light)
	var heading: Vector2 = SOUTH[0].direction_to(SOUTH[1])
	var post: Vector2 = SOUTH[0]-heading.orthogonal()*2.84+heading*1.54
	var sign = places._at("SlowZone",SIGN,post,atan2(-heading.x,-heading.y),true,56.)
	sign.position.y = places.city.ground(SOUTH[0]+heading*1.54,true).y
	places._solid(sign,U*1.2,Vector3(.109,2.44,.108))
	places._letter(sign,"Slow Zone",Vector3(0,2.236,.128),.164,true)
	places._letter(sign,"Ahead",Vector3(0,2.037,.128),.168,true)
