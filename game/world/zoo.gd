# Greenville Zoo: compact terrain-following grounds and the verified 2026 collection.
# The whole scene is built only while a player is near Cleveland Park so the
# downtown frame and startup budgets do not pay for its habitats.
extends Node3D

const CONTENT = preload("res://content/content.gd")
const DATA_PATH := "res://data/content/zoo.json"
const PATHS_PATH := "res://data/zoo_paths.json"
const RESIDENTS := "res://assets/v3/zoo/%s.glb"
# The skins face -Z. A three-quarter view lets the visitor see both
# the face and the profile, particularly the two long tails and S-neck.
const PORTRAIT_YAW := {
	"giant_anteater": -0.98, "american_alligator": -1.31, "aldabra_tortoise": 1.27,
	"chilean_flamingo": -0.95, "lion": -0.32, "gibbon": 0.0,
	"amur_leopard": PI*0.5, "masai_giraffe": -1.34, "orangutan": -0.2, "red_panda": 0.75
}
# Lying, sitting or chewing at the deck: these move in their clip only and stay where they were put.
const AT_REST := ["amur_leopard","masai_giraffe","orangutan","red_panda","lion"]
const GATE := Vector2(1176.1, -20.6)  # b40 ROBUST: = landmarks.json greenville_zoo_gate (the gate model; was 1.3 m east)
const BUILD_RADIUS := 480.0
const UNLOAD_RADIUS := 620.0
const HABITATS := {
	"south_america": {"name":"SOUTH AMERICA", "at":Vector2(1105,-110), "size":Vector2(20,20)},
	"primates": {"name":"PRIMATES", "at":Vector2(1105,-140), "size":Vector2(22,24)},
	"ektopia": {"name":"EKTOPIA", "at":Vector2(1148,-177), "size":Vector2(20,16)},
	"africa": {"name":"AFRICA", "at":Vector2(1310,-200), "size":Vector2(52,38)},
	"asia": {"name":"ASIA", "at":Vector2(1367,-245), "size":Vector2(28,24)},
	"lagoon": {"name":"LAGOON", "at":Vector2(1190,-210), "size":Vector2(20,12)}
}
# The three Asian yards climb a slope: their residents rest close behind the glass at its foot. The giraffe
# stands at the east rail of the feeding deck, in profile for everybody down on the path.
const ANIMAL_PLACES := {
	"masai_giraffe":Vector2(1314.75,-192.6), "lion":Vector2(1320,-213),
	"amur_leopard":Vector2(1359.6,-234.7), "orangutan":Vector2(1377.4,-235.4),
	"red_panda":Vector2(1369.4,-234.6), "giant_anteater":Vector2(1105,-110),
	"american_alligator":Vector2(1148,-177), "aldabra_tortoise":Vector2(1153,-180),
	"chilean_flamingo":Vector2(1190,-210), "gibbon":Vector2(1105,-140)
}
# The posts of the viewing front along z = -233. None stands before an animal.
const ASIA_POSTS := [1355.5,1357.3,1362.2,1365.0,1367.1,1372.0,1374.0,1375.1,1379.6]

var main: Node
var _built := false
var _check_t := 0.0
var _phase := 0.0
var _sandbar_y: float
var _ektopia_bed: float
var _perch_y := {} # species_id -> top of the rock the animal rests on
var _beam: Vector3
var animals: Dictionary = {} # species_id -> Node3D; WP13 uses zoo_animal metadata
var _mats: Dictionary = {}

func _ready():
	name = "GreenvilleZoo"
	set_process(true)

func _process(dt: float):
	var _pt := Time.get_ticks_usec()
	_process_body(dt)
	PerfTelemetry.add(&"zoo", Time.get_ticks_usec() - _pt)

func _process_body(dt: float):
	_check_t -= dt
	if _check_t <= 0.0:
		_check_t = 1.0
		var nearest := INF
		if main and main.players:
			for p in main.players.get_children():
				nearest = minf(nearest,Vector2(p.global_position.x,p.global_position.z).distance_to(GATE))
		if not _built and nearest < BUILD_RADIUS:
			build(false)
		elif _built and nearest > UNLOAD_RADIUS:
			clear()
	if not _built: return
	_phase += dt
	for id in animals:
		if id in AT_REST: continue
		var a: Node3D = animals[id]
		var t: float = _phase + float(a.get_meta("phase"))
		var base: Vector3 = a.get_meta("home")
		# The others take a short, contained walk without leaving their habitat.
		var stride := 0.3 if id in ["american_alligator","aldabra_tortoise"] else 0.9
		a.position.x = base.x + sin(t*0.32)*stride
		a.position.z = base.z + cos(t*0.32)*stride*0.65
		# The habitats slope toward Cleveland Park. Resample beneath each
		# short walk so paws and hooves keep their ground contact.
		var underfoot: Vector3 = main.ground(Vector2(a.position.x,a.position.z),false,false)
		a.position.y = underfoot.y
		# Keep faces toward the public path on each exhibit's south edge.
		a.rotation.y = PI + sin(t*0.21)*0.45
		_pose_exhibit(id,a)

# Ektopia is level across a slope. Its floor and sandbar stay put while
# the journal roots follow their original terrain-relative walk.
func _pose_exhibit(id: String, a: Node3D):
	match id:
		"american_alligator":
			a.get_node("AnimalMesh").position.y = _sandbar_y - a.position.y
		"aldabra_tortoise":
			a.get_node("AnimalMesh").position.y = _ektopia_bed - a.position.y
		"amur_leopard", "orangutan":
			a.get_node("AnimalMesh").position.y = _perch_y[id] - a.position.y
		"gibbon":
			_suspend_bar(a)
		"giant_anteater", "lion":
			# Tip only the art to the grade under the paws, never the marker.
			var model: Node3D = a.get_node("AnimalMesh")
			var up: Vector3 = a.basis.inverse() * a.get_meta("ground_normal")
			model.basis = Basis(Quaternion(Vector3.UP,up)) * Basis(Vector3.UP,PORTRAIT_YAW[id])

func _timber(parent: Node3D, label: String, radius: float, material: Material) -> MeshInstance3D:
	var rod := CylinderMesh.new()
	rod.radial_segments = 12
	rod.rings = 1
	rod.top_radius = radius
	rod.bottom_radius = radius
	rod.height = 1.0
	var piece := MeshInstance3D.new()
	piece.mesh = rod
	piece.name = label
	piece.material_override = material
	parent.add_child(piece)
	return piece

func _span(piece: Node3D, a: Vector3, b: Vector3):
	var delta := b - a
	piece.transform = Transform3D(Basis(Quaternion(Vector3.UP,delta.normalized())).scaled_local(
		Vector3(1,delta.length(),1)), (a+b)*0.5)

func _suspend_bar(ape: Node3D):
	for side in [-1,1]:
		var rope: Node3D = ape.get_node("Rope%d" % side)
		var anchor: Vector3 = _beam - Vector3.RIGHT * side * 1.25
		_span(rope,Vector3(side*0.83,3.12,0),ape.transform.affine_inverse()*anchor)

func _map(q: Vector2) -> Vector2:
	# Site features and OSM footways share the game's projected metre grid.
	return q

func _point(q: Vector2, lift := 0.0) -> Vector3:
	var xz := _map(q)
	return main.ground(xz,false,false) + Vector3.UP*lift

func _mat(key: String, color: Color) -> StandardMaterial3D:
	if _mats.has(key): return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.94
	_mats[key] = m
	return m

func _box(parent: Node3D, label: String, pos: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.name = label
	var mesh := BoxMesh.new()
	mesh.size = size
	n.mesh = mesh
	n.position = pos
	n.material_override = material
	parent.add_child(n)
	return n

func _solid_box(parent: Node3D, label: String, pos: Vector3, size: Vector3, material: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = label
	body.position = pos
	parent.add_child(body)
	_box(body,"Visible",Vector3.ZERO,size,material)
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	return body

func _orb(parent: Node3D, label: String, pos: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.name = label
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 10
	mesh.rings = 5
	n.mesh = mesh
	n.position = pos
	n.scale = size
	n.material_override = material
	parent.add_child(n)
	return n

func _habitat_floor(parent: Node3D, id: String, center: Vector2, size: Vector2, lift := 0.18):
	# Drape the exhibit substrate over the same terrain sampled by the animals.
	# Paths remain visible above it, while the yards stop reading as mown lawn.
	var palettes := {
		"africa":[Color("#A98D62"),Color("#B59B70"),Color("#9D805A")],
		"asia":[Color("#775A43"),Color("#856A4D"),Color("#6E5947")],
		"asia_leopard":[Color("#7D7466"),Color("#918573"),Color("#726B60")],
		"asia_panda":[Color("#765A47"),Color("#8D6D50"),Color("#5F513F")],
		"asia_orangutan":[Color("#705547"),Color("#876B54"),Color("#625242")],
		"primates":[Color("#846F53"),Color("#90785B"),Color("#77654F")],
		"lagoon":[Color("#827F65"),Color("#969071"),Color("#7E866A")],
		"ektopia":[Color("#A99D81"),Color("#B6AA8D"),Color("#9E9479")],
		"south_america":[Color("#8E7854"),Color("#9A835D"),Color("#867454")]
	}
	var colors: Array = palettes.get(id,palettes.africa)
	var cells_x := maxi(2,int(ceil(size.x/1.2)))
	var cells_z := maxi(2,int(ceil(size.y/1.2)))
	var soil_noise := FastNoiseLite.new()
	soil_noise.seed = 7401
	soil_noise.frequency = 0.11
	var grit_noise := FastNoiseLite.new()
	grit_noise.seed = 28211
	grit_noise.frequency = 0.57
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ix in cells_x:
		for iz in cells_z:
			var x0 := center.x-size.x*0.5+size.x*ix/cells_x
			var x1 := center.x-size.x*0.5+size.x*(ix+1)/cells_x
			var z0 := center.y-size.y*0.5+size.y*iz/cells_z
			var z1 := center.y-size.y*0.5+size.y*(iz+1)/cells_z
			var a := _point(Vector2(x0,z0),lift)
			var b := _point(Vector2(x1,z0),lift)
			var c := _point(Vector2(x0,z1),lift)
			var d := _point(Vector2(x1,z1),lift)
			for v in [a,b,c,b,d,c]:
				var tone: float = clampf(soil_noise.get_noise_2d(v.x,v.z)*0.5+grit_noise.get_noise_2d(v.x,v.z)*0.32+0.5,0.0,1.0)
				var ink: Color = colors[0].lerp(colors[1],tone)
				st.set_color(ink)
				st.set_normal(Vector3.UP)
				st.add_vertex(v)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#968875")
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	var mesh := st.commit()
	var surface := MeshInstance3D.new()
	surface.name = "HabitatSubstrate_%s" % id
	surface.mesh = mesh
	surface.material_override = mat
	parent.add_child(surface)

func _fence_piece(parts: Array, at: Vector3, size: Vector3, yaw := 0.0):
	# Scale the box in its local axes before rotating. Global-axis scaling
	# swung long perimeter rails across the raised giraffe viewing deck.
	parts.append(Transform3D(Basis(Vector3.UP,yaw) * Basis.from_scale(size),at))

# A rail or a wire from one post to the next, up or down the slope.
func _fence_rail(parts: Array, a: Vector3, b: Vector3, wide := 0.11, high := 0.12):
	var along := b-a
	parts.append(Transform3D(Basis.looking_at(along) * Basis.from_scale(Vector3(wide,high,along.length())),(a+b)*0.5))

func _box_field(parent: Node3D, label: String, parts: Array, material: Material) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = BoxMesh.new()
	mm.instance_count = parts.size()
	for i in parts.size(): mm.set_instance_transform(i,parts[i])
	var instance := MultiMeshInstance3D.new()
	instance.name = label
	instance.multimesh = mm
	instance.material_override = material
	parent.add_child(instance)
	return instance

func _finish_fence(parent: Node3D, id: String, parts: Array):
	if parts.is_empty(): return
	var fence := _box_field(parent,"HabitatFence_%s" % id,parts,_mat("habitat_fence",Color("#42554A")))
	if id == "lagoon": fence.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# Clear panes run down the slope between slim posts, so that no rail and no floating edge crosses an
# animal. The two dividers behind them follow the same ground.
func _asia_front(parent: Node3D, parts: Array):
	var body := StaticBody3D.new()
	body.name = "AsiaViewingGlass"
	parent.add_child(body)
	var panes := []
	var west := Vector3.ZERO
	for i in ASIA_POSTS.size():
		var foot := _point(Vector2(ASIA_POSTS[i],-233))
		_fence_piece(parts,foot+Vector3.UP*1.15,Vector3(0.09,2.5,0.09))
		if i: # the pane between this post and the one west of it
			var along := foot-west
			var middle := (foot+west)*0.5+Vector3.UP*1.05
			panes.append(Transform3D(Basis(along,Vector3.UP*2.6,Vector3.BACK*0.04),middle))
			var shape := BoxShape3D.new()
			shape.size = Vector3(along.length(),2.6,0.1)
			var collider := CollisionShape3D.new()
			collider.shape = shape
			collider.transform = Transform3D(Basis(Vector3.BACK,atan2(along.y,along.x)),middle)
			body.add_child(collider)
		west = foot
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.74,0.9,0.86,0.055)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.08
	var clear := _box_field(body,"Panes",panes,glass)
	clear.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for divider_x in [1365.0,1374.0]:
		var divider := _solid_box(parent,"AsiaHabitatDivider_%d" % int(divider_x),
			_point(Vector2(divider_x,-245.0),1.55),Vector3(0.16,3.1,23.4),_mat("rail",Color("#5B6655")))
		divider.get_node("Visible").visible = false
		var last := Vector3.ZERO
		for i in 9:
			var site := _point(Vector2(divider_x,-257.0+3.0*i))
			_fence_piece(parts,site+Vector3.UP*1.3,Vector3(0.12,2.8,0.12))
			if i:
				for height in [0.5,1.1,1.75,2.45]:
					_fence_rail(parts,last+Vector3.UP*height,site+Vector3.UP*height,0.045,0.045)
			last = site

# A natural rock shelf grown out of the slope: level on top for a resting animal, its layered sides down
# to the ground. `lip` is the middle of the top's south edge.
func _rock_shelf(parent: Node3D, label: String, lip: Vector3, width: float, depth: float):
	var grain := FastNoiseLite.new()
	grain.seed = 411
	grain.frequency = 0.62
	var middle := lip-Vector3(0,0,depth*0.5)
	var sides := 40 if width > 2.0 else 22
	var rings := []
	# How far from the middle, how far down, how light: a worn edge, two seams between the layers, a wider foot.
	for row in [[0.0,0.0,1.0],[0.55,0.0,1.0],[0.93,0.0,1.0],[0.99,0.04,0.95],[1.0,0.12,0.7],[0.99,0.3,0.45],
		[0.95,0.34,0.05],[0.955,0.39,0.1],[1.0,0.43,0.7],[0.985,0.62,0.45],[0.945,0.66,0.05],[0.955,0.71,0.1],
		[1.0,0.75,0.6],[1.02,0.9,0.35],[1.09,1.0,0.2]]:
		var down: float = row[1]
		var ring := []
		for i in sides:
			var turn := TAU*i/sides
			var out := Vector2(cos(turn),sin(turn))
			var reach: float = row[0]/pow(pow(absf(out.x),3.4)+pow(absf(out.y),3.4),1.0/3.4)
			var p := middle+Vector3(out.x*width,0,out.y*depth)*0.5*reach
			var bump := grain.get_noise_3d(p.x*1.6,p.z*1.6,snappedf(down,0.36)*9.0)
			p += Vector3(out.x,0,out.y)*bump*0.12*float(row[0])
			var foot := minf(_point(Vector2(p.x,p.z)).y,lip.y-0.12)
			var tilt := grain.get_noise_2d(p.x*0.8+9.0,p.z*0.8)*0.5*down*(1.0-down)
			p.y = lerpf(lip.y,foot,clampf(down+tilt,0.0,1.0))
			var ink := Color("#5E5448").lerp(Color("#B9AB90"),clampf(float(row[2])+bump*0.5,0.0,1.0))
			var moss := clampf(grain.get_noise_2d(p.x*1.9+40.0,p.z*1.9)*2.8-0.3,0.0,0.75)*(1.0-down)*float(row[2])
			ring.append([p,ink.lerp(Color("#7F8C4C"),moss)])
		rings.append(ring)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in rings.size()-1:
		for i in sides:
			var j := (i+1)%sides
			var corners := [rings[r][i],rings[r+1][i],rings[r+1][j]]
			if r: corners += [rings[r][i],rings[r+1][j],rings[r][j]]
			for corner in corners:
				st.set_color(corner[1])
				st.add_vertex(corner[0])
	st.generate_normals()
	var rock := MeshInstance3D.new()
	rock.name = label
	rock.mesh = st.commit()
	var stone := _mat("shelf_stone",Color.WHITE)
	stone.vertex_color_use_as_albedo = true
	stone.vertex_color_is_srgb = true
	rock.material_override = stone
	parent.add_child(rock)

# A low slanted board in front of a viewing place: it is read from the path and hides no animal.
func _lectern(parent: Node3D, words: String, foot: Vector3):
	var post := _box(parent,"LecternPost",foot+Vector3.UP*0.36,Vector3(0.14,0.76,0.14),_mat("wood",Color("#71543C")))
	var board := _box(parent,"LecternBoard",foot+Vector3.UP*0.78,
		Vector3(words.length()*0.13+0.4,0.42,0.06),_mat("sign",Color("#213E39")))
	board.rotation.x = -0.9
	for part in [post,board]: part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var text := Label3D.new()
	text.name = "ZooSign"
	text.text = words
	text.font_size = 52
	text.pixel_size = 0.0045
	text.modulate = Color("#F7E9C4")
	text.outline_modulate = Color("#172927")
	text.outline_size = 8
	text.transform = Transform3D(board.basis,board.position+board.basis*Vector3(0,0,0.045))
	parent.add_child(text)

func _lagoon_surface(parent: Node3D, center: Vector2, size: Vector2):
	# Two terrain-following rings make a planted shore and a clear water edge.
	# Small radius changes avoid the look of a flat blue oval and grey discs.
	var water := SurfaceTool.new()
	var shore := SurfaceTool.new()
	water.begin(Mesh.PRIMITIVE_TRIANGLES)
	shore.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 40:
		var a0 := TAU*float(i)/40.0
		var a1 := TAU*float(i+1)/40.0
		var r0 := 1.0+0.055*sin(a0*5.0)+0.035*cos(a0*9.0)
		var r1 := 1.0+0.055*sin(a1*5.0)+0.035*cos(a1*9.0)
		var p0 := center+Vector2(cos(a0)*size.x*0.35*r0,sin(a0)*size.y*0.33*r0)
		var p1 := center+Vector2(cos(a1)*size.x*0.35*r1,sin(a1)*size.y*0.33*r1)
		var s0 := center+Vector2(cos(a0)*size.x*0.43*r0,sin(a0)*size.y*0.44*r0)
		var s1 := center+Vector2(cos(a1)*size.x*0.43*r1,sin(a1)*size.y*0.44*r1)
		for ring in 4:
			var inner := float(ring)/4.0
			var outer := float(ring+1)/4.0
			var q00 := center.lerp(p0,inner)
			var q01 := center.lerp(p1,inner)
			var q10 := center.lerp(p0,outer)
			var q11 := center.lerp(p1,outer)
			for v in [_point(q00,0.34),_point(q10,0.34),_point(q11,0.34),
				_point(q00,0.34),_point(q11,0.34),_point(q01,0.34)]:
				var frac := Vector2(v.x,v.z).distance_to(center)/maxf(1.0,size.x*0.35)
				water.set_color(Color("#337C88").lerp(Color("#6AADB0"),clampf(frac,0.0,1.0)))
				water.set_normal(Vector3.UP)
				water.add_vertex(v)
		for v in [_point(p0,0.32),_point(s0,0.29),_point(s1,0.29),
			_point(p0,0.32),_point(s1,0.29),_point(p1,0.32)]:
			shore.set_color(Color("#A49A75") if Vector2(v.x,v.z).distance_to(center) > size.x*0.36 else Color("#7C967B"))
			shore.set_normal(Vector3.UP)
			shore.add_vertex(v)
	for row in [["LagoonWater",water],["LagoonShore",shore]]:
		var n := MeshInstance3D.new()
		n.name = row[0]
		n.mesh = row[1].commit()
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.roughness = 0.38 if row[0] == "LagoonWater" else 0.96
		n.material_override = mat
		parent.add_child(n)

func _sign(parent: Node3D, words: String, at: Vector3, width := 5.0):
	var post_xs := [-width*0.42,width*0.42] if width >= 7.5 else [0.0]
	for x in post_xs:
		var post := _box(parent,"SignPost",at+Vector3(x,1.0,0),Vector3(0.16,2.0,0.16),_mat("wood",Color("#71543C")))
		post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var face := _box(parent,"SignBoard",at+Vector3(0,2.05,0),Vector3(width,0.8,0.14),_mat("sign",Color("#213E39")))
	face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var text := Label3D.new()
	text.name = "ZooSign"
	text.text = words
	text.font_size = 52
	text.pixel_size = 0.009
	text.modulate = Color("#F7E9C4")
	text.outline_modulate = Color("#172927")
	text.outline_size = 8
	# The face looks toward the entrance side (+Z). Keep lettering in front
	# of the board so the visitor does not see a blank backing panel.
	text.position = at+Vector3(0,1.83,0.10)
	parent.add_child(text)

func _habitat_tree(parent: Node3D, q: Vector2, height: float, spread: float):
	# A few authored crowns screen the residential edge without a global forest
	# or a dense node pool. Keep the trunk grounded on the sloping parcel.
	var at := _point(q)
	_box(parent,"HabitatTreeTrunk",at+Vector3.UP*height*0.32,
		Vector3(0.43,height*0.64,0.43),_mat("habitat_bark",Color("#765B42")))
	_orb(parent,"HabitatTreeCrown",at+Vector3.UP*height*0.80,
		Vector3(spread,height*0.66,spread*0.88),_mat("habitat_leaf",Color("#3E654A")))
	_orb(parent,"HabitatTreeTop",at+Vector3.UP*height*1.10,
		Vector3(spread*0.72,height*0.48,spread*0.68),_mat("habitat_leaf_light",Color("#628457")))

func _wooded_boundary():
	# Authored canopy follows the irregular City zoo parcel, framing the loop
	# as Cleveland Park woods while keeping the entrance lawn and paths open.
	var woods := Node3D.new()
	woods.name = "WoodedBoundary"
	add_child(woods)
	for row in [
		[Vector2(1110,-60),11.0,8.0],[Vector2(1120,-60),13.0,10.0],
		[Vector2(1150,-45),12.0,8.5],[Vector2(1195,-60),13.0,9.5],
		[Vector2(1097,-100),14.0,10.0],[Vector2(1097,-130),12.0,9.0],
		[Vector2(1110,-170),13.0,9.0],[Vector2(1120,-120),12.0,8.0],
		[Vector2(1170,-130),13.0,10.0],[Vector2(1230,-125),12.0,8.5],
		[Vector2(1240,-170),14.0,10.0],[Vector2(1275,-185),12.0,8.0],
		[Vector2(1290,-220),13.0,9.0],[Vector2(1320,-225),14.0,10.0],
		[Vector2(1340,-245),12.0,8.0],[Vector2(1370,-265),13.0,9.0],
		[Vector2(1345,-210),13.0,9.0]]:
		_habitat_tree(woods,row[0],row[1],row[2])
		_orb(woods,"ParkUnderstory",_point(row[0])+Vector3.UP*0.8,
			Vector3(row[2]*0.6,1.6,row[2]*0.55),_mat("park_understory",Color("#3D6747")))

# The ticket house, entrance sign and turnstiles belong to the landmark.
# The mapped footway ends on the paved plaza. Its last bend is below the
# retaining wall, so bridge that grade with a matching walkable apron.
func _entrance_ramp(gate: Node3D, foot: Vector2):
	var skirts := preload("res://world/landmark_skirts.gd")
	var pad: Dictionary = skirts.SPECS.greenville_zoo_gate
	var xf := gate.global_transform
	var toe := xf.affine_inverse() * _point(foot, 0.11)
	var landing := Vector3(0, pad.y + 0.008, pad.rect[1] - skirts.WALL_T)
	var end := Vector3(0, landing.y, pad.rect[1] + 0.48)
	var base := minf(toe.y, landing.y) - 0.25
	var body := StaticBody3D.new()
	body.name = "ZooEntranceApproach"
	body.transform = xf
	add_child(body)
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pave := Color("#dabe93")
	var trim := Color("#ab6042")
	var stone := Color("#ae9376")
	var quad := func(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color):
		mesh.set_color(color)
		for v in [a,b,c,b,d,c]:
			mesh.add_vertex(v)
	var spans := [toe, landing, end]
	for i in 2:
		var a: Vector3 = spans[i]
		var b: Vector3 = spans[i+1]
		var left := Vector3.LEFT * 2.35
		var right := -left
		var hull := PackedVector3Array()
		for p: Vector3 in [a+left,a+right,b+left,b+right]:
			hull.append(p)
			hull.append(Vector3(p.x, base, p.z))
		var shape := ConvexPolygonShape3D.new()
		shape.points = hull
		var collider := CollisionShape3D.new()
		collider.shape = shape
		body.add_child(collider)
		quad.call(hull[1],hull[0],hull[5],hull[4],stone)
		quad.call(hull[2],hull[3],hull[6],hull[7],stone)
		if i == 0:
			quad.call(hull[1],hull[3],hull[0],hull[2],stone)
		var inner := Vector3.RIGHT * 2.1
		quad.call(a+left,a-inner,b+left,b-inner,trim)
		quad.call(a+inner,a+right,b+inner,b+right,trim)
		quad.call(a-inner,a+inner,b-inner,b+inner,pave)
	mesh.generate_normals()
	var apron := MeshInstance3D.new()
	apron.name = "Paving"
	apron.mesh = mesh.commit()
	var material := _mat("entrance_paving",Color.WHITE)
	material.vertex_color_use_as_albedo = true
	apron.material_override = material
	body.add_child(apron)

# Run the long edge parallel to the gate, clear of its retaining walls and ramp.
# The ground can fall half a meter within a bed. Bury the rim and root each
# shrub at its own spot instead of balancing an ellipsoid on the center point.
func _entry_bed(gate: Node3D, center: Vector2):
	var xf := gate.global_transform
	var ground := func(offset: Vector2, lift: float) -> Vector3:
		var q := center + offset
		var p := xf * Vector3(q.x, 0, q.y)
		return _point(Vector2(p.x, p.z), lift)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var crown: Vector3 = ground.call(Vector2.ZERO, .32)
	var inner := PackedVector3Array()
	var rim := PackedVector3Array()
	for i in 16:
		var offset := Vector2.from_angle(TAU * i / 16.) * Vector2(3.5, 1.5)
		inner.append(ground.call(offset * .72, .22))
		rim.append(ground.call(offset, -.12))
	for i in 16:
		for v in [crown, inner[i-1], inner[i], inner[i-1], rim[i-1], rim[i], inner[i-1], rim[i], inner[i]]:
			st.add_vertex(v)
	st.generate_normals()
	var bed := MeshInstance3D.new()
	bed.name = "EntryPlantedBed"
	bed.mesh = st.commit()
	bed.material_override = _mat("entry_mulch",Color("#715A45"))
	add_child(bed)
	for dx in [-2.0,0.0,2.0]:
		_orb(self,"EntryShrub",ground.call(Vector2(dx,0),.74),Vector3(1.2,1.3,1.1),
			_mat("entry_shrub",Color("#4D774E")))

func _path(points: Array, width: float, label: String, edge := false):
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	for i in points.size()-1:
		var a: Vector2 = points[i]
		var b: Vector2 = points[i+1]
		var step_count := maxi(1,int(ceil(a.distance_to(b)/3.0)))
		for j in step_count:
			var q0 := a.lerp(b,float(j)/step_count)
			var q1 := a.lerp(b,float(j+1)/step_count)
			var w0 := _map(q0)
			var w1 := _map(q1)
			var side := (w1-w0).normalized().orthogonal()*width*0.5
			var lift := 0.085 if edge else 0.11
			var p0: Vector3 = main.ground(w0-side,false,false)+Vector3.UP*lift
			var p1: Vector3 = main.ground(w0+side,false,false)+Vector3.UP*lift
			var p2: Vector3 = main.ground(w1-side,false,false)+Vector3.UP*lift
			var p3: Vector3 = main.ground(w1+side,false,false)+Vector3.UP*lift
			for p in [p0,p1,p2,p1,p3,p2]:
				verts.append(p)
				normals.append(Vector3.UP)
				uvs.append(Vector2(p.x/3.0,p.z/3.0))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var n := MeshInstance3D.new()
	n.name = label
	n.mesh = mesh
	n.material_override = _mat("path_edge",Color("#766A54")) if edge else _mat("path",Color("#C6AD83"))
	add_child(n)

# Folded blades in two rings, with taller new growth at the centre. In the open yards they are deep green.
func _plant(parent: Node3D, at: Vector3, height: float, deep := false):
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 13:
		var angle := 2.4*i
		var out := Vector3(cos(angle),0,sin(angle))
		var width := out.cross(Vector3.UP)*0.098
		var reach := 0.48 if i < 8 else 0.23
		var bend := out*reach*0.5+Vector3.UP*(0.52 if i < 8 else 0.69)
		var tip := out*reach+Vector3.UP*((0.64 if i < 8 else 1.12)+0.12*sin(i*7.0))
		var seam := bend-out*0.055
		for side in [-1,1]:
			var edge: Vector3 = bend+width*side
			for v in [Vector3.ZERO,edge,seam,seam,edge,tip]:
				var color := Color("#245c46").lerp(Color("#bddc68"),clampf(v.y,0,1))
				st.set_color(color.lightened(0.09) if side > 0 else color)
				st.set_normal((Vector3.UP-out*0.32).normalized())
				st.add_vertex(v)
	var leaves := MeshInstance3D.new()
	leaves.name = "HabitatPlant"
	leaves.position = at
	leaves.scale = Vector3.ONE*height
	leaves.mesh = st.commit()
	var leaf := _mat("leaf_deep" if deep else "leaf",Color.WHITE)
	leaf.vertex_color_use_as_albedo = true
	leaf.vertex_color_is_srgb = deep
	leaf.cull_mode = BaseMaterial3D.CULL_DISABLED
	leaves.material_override = leaf
	parent.add_child(leaves)

func _habitat(id: String, info: Dictionary):
	var q: Vector2 = info.at
	var size: Vector2 = info.size
	var pad := Node3D.new()
	pad.name = "Habitat_%s" % id
	pad.set_meta("area",id)
	add_child(pad)
	_habitat_floor(pad,id,q,size)
	var corners := [q+Vector2(-size.x*0.5,-size.y*0.5),q+Vector2(size.x*0.5,-size.y*0.5),
		q+Vector2(size.x*0.5,size.y*0.5),q+Vector2(-size.x*0.5,size.y*0.5)]
	var rail := _mat("rail",Color("#5B6655"))
	var fence_parts := []
	var barrier_index := 0
	for i in 4:
		var a: Vector3 = _point(corners[i],0)
		var b: Vector3 = _point(corners[(i+1)%4],0)
		var spans: Array = [[a,b]]
		if id == "africa" and i == 2:
			# The feeding deck crosses the south perimeter here. Leave a
			# walkable 16 m opening instead of drawing rails through visitors.
			spans = [[a,_point(Vector2(1313,-181))],
				[_point(Vector2(1297,-181)),b]]
		elif id == "asia" and i == 2:
			# Clear viewing glass keeps the enclosure closed while the red panda,
			# leopard and orangutan remain visible from the public path.
			spans = [[a,_point(Vector2(ASIA_POSTS[-1],-233))],
				[_point(Vector2(ASIA_POSTS[0],-233)),b]]
		for span in spans:
			var start: Vector3 = span[0]
			var end: Vector3 = span[1]
			var d: Vector3 = end-start
			var span_length := Vector2(d.x,d.z).length()
			if span_length < 0.5: continue
			var yaw := atan2(d.x,d.z)
			if id != "lagoon":
				# The posts stand on the ground and the rails follow them over the slope.
				var sections := maxi(1,int(ceil(span_length/3.2)))
				var last := Vector3.ZERO
				for j in sections+1:
					var along := start.lerp(end,float(j)/sections)
					var site := _point(Vector2(along.x,along.z))
					_fence_piece(fence_parts,site+Vector3.UP*1.08,Vector3(0.17,2.16,0.17),yaw)
					if j:
						for rail_height in ([0.45,1.3,2.1] if id in ["africa","asia","primates"] else [0.55,1.35]):
							_fence_rail(fence_parts,last+Vector3.UP*rail_height,site+Vector3.UP*rail_height)
					last = site
			# Perimeter collision keeps the player on the visitor side of each yard.
			var wall := _solid_box(pad,"HabitatBarrier_%d" % barrier_index,(start+end)*0.5+Vector3.UP*1.05,
				Vector3(0.2,2.1,span_length),rail)
			barrier_index += 1
			wall.rotation.y = yaw
			wall.get_node("Visible").visible = false
	if id == "lagoon":
		# Short bollards follow the planted bank. Long straight rails projected
		# across the pool from the visitor camera despite sitting outside it.
		for j in 28:
			var angle := TAU*float(j)/28.0
			var post_q := q+Vector2(cos(angle)*size.x*0.46,sin(angle)*size.y*0.46)
			_fence_piece(fence_parts,_point(post_q)+Vector3.UP*0.52,Vector3(0.18,1.04,0.18))
	if id == "asia": _asia_front(pad,fence_parts)
	_finish_fence(pad,id,fence_parts)
	if id not in ["lagoon","ektopia"]:
		for offset in [Vector2(-0.28,-0.25),Vector2(0.27,0.22),Vector2(-0.22,0.24)]:
			var rock_at := _point(q+Vector2(offset.x*size.x,offset.y*size.y))
			_orb(pad,"HabitatNaturalRock",rock_at+Vector3.UP*0.47,
				Vector3(1.4+absf(offset.x),0.9,1.1+absf(offset.y)),
				_mat("yard_rock",Color("#8E897A")))
		var middle := q+Vector2(size.x*0.18,-size.y*0.27)
		var log := _timber(pad,"HabitatFallenLog",0.14 if id == "africa" else 0.26,
			_mat("fallen_log",Color("#715942")))
		var offset := Vector2(0.96,-0.27)*minf(2.4,size.x*0.14)
		var height := 0.24 if id == "africa" else 0.37
		_span(log,_point(middle-offset,height),_point(middle+offset,height))
		var trough := _point(q+Vector2(-size.x*0.23,size.y*0.13))
		_solid_box(pad,"HabitatWaterTrough",trough+Vector3.UP*0.29,
			Vector3(2.4,0.55,1.25),_mat("trough_stone",Color("#716F67")))
		_box(pad,"HabitatTroughWater",trough+Vector3.UP*0.59,
			Vector3(2.08,0.05,0.95),_mat("trough_water",Color("#5B9BA0")))
	if id == "africa":
		for x in [1297.0,1313.0]:
			_box(pad,"DeckGatePost",_point(Vector2(x,-181))+Vector3.UP*0.7,Vector3(0.18,1.4,0.18),rail)
	if id not in ["africa","ektopia","asia"]: # these three have their name on the path or the building
		_sign(pad,info.name,_point(q+Vector2(0,size.y*0.5+2.0)),minf(7.0,info.name.length()*0.46+2.0))
	if id == "lagoon":
		_lagoon_surface(pad,q,size)
		for i in 24:
			var angle := TAU*i/24.0
			var bank := q+Vector2(cos(angle)*size.x*0.42,sin(angle)*size.y*0.43)
			if i%3 == 0:
				_orb(pad,"LagoonShoreRock",_point(bank)+Vector3.UP*0.45,
					Vector3(0.9+0.45*(i%4),0.9+0.3*(i%3),0.8+0.25*(i%5)),
					_mat("lagoon_rock",Color("#777D6E")))
			else:
				_plant(pad,_point(bank,0.26),0.6+0.14*(i%5))
		for qbird in [Vector2(1186,-210),Vector2(1189,-213),
			Vector2(1192,-208),Vector2(1194,-211)]:
			var bird := _animal_visual("chilean_flamingo",qbird.x-q.x)
			bird.name = "LagoonFlamingo_%d" % pad.get_child_count()
			bird.position = _point(qbird)
			bird.rotation.y = (qbird.x-q.x)*1.25
			pad.add_child(bird)
	elif id == "primates":
		# A hardwood trapeze with two fixed suspension points. The swinging
		# handgrip belongs to the moving resident so neither hand loses contact.
		_beam = _point(q,5.8)
		var timber := _mat("swing_timber",Color("#804C33"))
		for side in [-1,1]:
			var post := _timber(pad,"SwingPost",0.17,timber)
			var x := float(side)*3.6
			_span(post,_point(q+Vector2(x,0)),_beam+Vector3(x,0.18,0))
		var beam := _timber(pad,"SwingBeam",0.15,timber)
		_span(beam,_beam-Vector3.RIGHT*4.0,_beam+Vector3.RIGHT*4.0)
	elif id == "africa":
		# Offset crowns behind the giraffe sightline, masking the generic city
		# blocks while preserving an open savanna foreground and feeding deck.
		for row in [
			[Vector2(1269,-214),11.0,6.5], [Vector2(1276,-218),12.5,9.0],
			[Vector2(1283,-221),12.0,10.0], [Vector2(1287,-225),12.0,11.0],
			[Vector2(1295,-224),13.0,11.0], [Vector2(1301,-227),13.0,12.0],
			[Vector2(1313,-225),12.5,11.0], [Vector2(1321,-226),11.5,10.0],
			[Vector2(1330,-223),12.0,10.0], [Vector2(1337,-222),13.5,10.0]]:
			_habitat_tree(pad,row[0],row[1],row[2])
			_orb(pad,"WoodedParkEdge",_point(row[0])+Vector3.UP*2.2,
				Vector3(row[2]*0.76,4.3,row[2]*0.72),_mat("wooded_edge",Color("#486A4C")))
		for rock_at in [Vector2(1299,-214),Vector2(1304,-216),Vector2(1324,-215)]:
			_orb(pad,"AfricaRock",_point(rock_at)+Vector3.UP*0.9,
				Vector3(3.3,1.8,2.4),_mat("habitat_rock",Color("#A59B82")))
		var tree_at := _point(Vector2(1328,-202))
		_box(pad,"AcaciaTrunk",tree_at+Vector3.UP*3.2,Vector3(0.55,6.4,0.55),_mat("wood",Color("#71543C")))
		_orb(pad,"AcaciaCrown",tree_at+Vector3.UP*6.6,Vector3(7.5,1.7,6.7),_mat("acacia",Color("#57764B")))
		var feeder := _point(Vector2(1307,-204))
		_box(pad,"GiraffeFeederPost",feeder+Vector3.UP*2.45,Vector3(0.32,4.9,0.32),rail)
		# An open slatted feeder reads as equipment from the viewing deck; the
		# former solid beige box looked like an unlettered billboard in the still.
		var basket_wood := _mat("feeder_wood",Color("#695541"))
		var hay := _mat("hay",Color("#D4B974"))
		for x in [-0.95,0.95]:
			_box(pad,"FeederLongRail",feeder+Vector3(x,4.55,0),Vector3(0.16,0.18,1.5),basket_wood)
		for z in [-0.62,0.62]:
			_box(pad,"FeederEndRail",feeder+Vector3(0,4.55,z),Vector3(2.1,0.18,0.16),basket_wood)
		for x in [-0.6,-0.3,0.0,0.3,0.6]:
			_box(pad,"FeederHay",feeder+Vector3(x,4.53,0),Vector3(0.12,0.12,0.85),hay)
		_lectern(pad,"MASAI GIRAFFE",_point(Vector2(1316.5,-179.7)))
		_lectern(pad,"AFRICAN LION",_point(Vector2(1325,-179.7)))
	elif id == "asia":
		# The cats, red panda and ape each occupy a separate closed yard behind the
		# viewing glass, with a walk along it.
		_path([Vector2(1376.7,-231.0),Vector2(1355.4,-231.0)],3.6,"AsiaViewingWalkEdge",true) # open where the path arrives
		_path([Vector2(1380.4,-231.0),Vector2(1355.4,-231.0)],3.1,"AsiaViewingWalk")
		for exhibit in [
			["leopard",Vector2(1359.0,-245.0),Vector2(11.8,23.5)],
			["panda",Vector2(1369.5,-245.0),Vector2(8.8,23.5)],
			["orangutan",Vector2(1377.5,-245.0),Vector2(6.8,23.5)]]:
			var section := Node3D.new()
			section.name = "Asia_%s_Habitat" % exhibit[0]
			pad.add_child(section)
			_habitat_floor(section,"asia_%s" % exhibit[0],exhibit[1],exhibit[2],0.205)
		for row in [
			[Vector2(1342,-258),12.5,8.0], [Vector2(1351,-253),11.5,9.0],
			[Vector2(1354,-262),11.5,9.0], [Vector2(1363,-262),12.0,10.0],
			[Vector2(1373,-262),13.0,11.0], [Vector2(1384,-258),12.0,9.0],
			[Vector2(1390,-257),12.0,9.5], [Vector2(1395,-250),11.5,7.0]]:
			_habitat_tree(pad,row[0],row[1],row[2])
			_orb(pad,"WoodedParkEdge",_point(row[0])+Vector3.UP*2.1,
				Vector3(row[2]*0.72,4.1,row[2]*0.7),_mat("asia_edge",Color("#42654B")))
		for rock_at in [Vector2(1356,-253),Vector2(1379,-255),Vector2(1384,-249)]:
			_orb(pad,"AsiaRock",_point(rock_at)+Vector3.UP*0.8,
				Vector3(3.6,1.6,2.5),_mat("asia_rock",Color("#77847A")))
		for shrub_at in [Vector2(1353,-249),Vector2(1384,-246),Vector2(1382,-255)]:
			_orb(pad,"AsiaUnderstory",_point(shrub_at)+Vector3.UP*0.85,
				Vector3(3.0,1.7,2.6),_mat("asia_shrub",Color("#416B4B")))
		# The leopard lies along the lip of its rock: tail and one paw hang down 0.81 m over the edge.
		var cat: Vector2 = ANIMAL_PLACES.amur_leopard
		_perch_y.amur_leopard = _point(cat+Vector2(-0.9,0.45)).y+0.205+0.9
		_rock_shelf(pad,"LeopardRock",Vector3(cat.x+0.1,_perch_y.amur_leopard,cat.y+0.31),4.0,2.7)
		var ape: Vector2 = ANIMAL_PLACES.orangutan
		_perch_y.orangutan = _point(ape).y+0.205+0.42
		_rock_shelf(pad,"OrangutanRock",Vector3(ape.x,_perch_y.orangutan,ape.y+0.95),2.5,2.0)
		# Smaller stones (x, z, width, depth, height) and new growth (x, z, size) at the foot of the rocks
		# and of the red panda's tree, which is part of its model.
		for s in [[1362.0,-234.1,1.0,0.8,0.55],[1375.6,-234.6,0.9,0.7,0.5],[1367.9,-235.6,1.2,0.9,0.5]]:
			_rock_shelf(pad,"YardStone",_point(Vector2(s[0],s[1]),s[4]),s[2],s[3])
		for g in [[1357.4,-234.2,0.75],[1362.9,-235.2,0.9],[1371.2,-235.3,0.8],[1367.2,-234.9,0.65],
			[1375.0,-235.4,0.85],[1379.0,-235.2,0.7]]:
			_plant(pad,_point(Vector2(g[0],g[1]),0.2),g[2],true)
		for x in [1377.0,1383.0]:
			_box(pad,"OrangutanTower",_point(Vector2(x,-251))+Vector3.UP*3.8,
				Vector3(0.4,7.6,0.4),rail)
		_box(pad,"OrangutanRope",_point(Vector2(1380,-251))+Vector3.UP*6.0,
			Vector3(6.0,0.12,0.12),_mat("rope",Color("#BDA579")))
		_solid_box(pad,"OrangutanPlatform",_point(Vector2(1380,-251))+Vector3.UP*4.1,
			Vector3(6.2,0.3,2.7),_mat("climbing_log",Color("#765C43")))
		var night_house := _point(Vector2(1378,-255))
		_box(pad,"OrangutanNightHouse",night_house+Vector3.UP*1.65,
			Vector3(5.2,3.3,3.5),_mat("night_house",Color("#9A8466")))
		_box(pad,"OrangutanNightHouseRoof",night_house+Vector3.UP*3.45,
			Vector3(5.8,0.36,4.0),_mat("roof",Color("#6C5445")))
		_box(pad,"OrangutanNightHouseDoor",night_house+Vector3(0,1.3,1.8),
			Vector3(1.6,2.6,0.14),_mat("night_door",Color("#364D43")))
		_lectern(pad,"AMUR LEOPARD",_point(Vector2(cat.x-1.3,-232.2)))
		_lectern(pad,"RED PANDA",_point(Vector2(ANIMAL_PLACES.red_panda.x-1.3,-232.2)))
		_lectern(pad,"ORANGUTAN",_point(Vector2(ape.x-1.3,-232.2)))

func _buildings():
	var wood := _mat("wood",Color("#71543C"))
	var roof := _mat("roof",Color("#6C5445"))
	var wall := _mat("wall",Color("#DBC8A3"))
	# The reptile house sits on a solid masonry plinth keyed into this slope.
	# Its few terrarium windows face the loop around a central entrance.
	var ek_site := Vector2(1148,-177)
	var corner_ground := []
	for dx in [-10.5,10.5]:
		for dz in [-8.5,8.5]:
			corner_ground.append(_point(ek_site+Vector2(dx,dz)).y)
	var floor_y: float = _point(ek_site).y+0.45
	_sandbar_y = floor_y + 0.34
	_ektopia_bed = floor_y + 0.69
	var foundation_bottom: float = corner_ground.min()-0.8
	var ek := Vector3(ek_site.x,floor_y,ek_site.y)
	_solid_box(self,"EktopiaFoundation",Vector3(ek.x,(floor_y+foundation_bottom)*0.5,ek.z),
		Vector3(21.6,floor_y-foundation_bottom,17.6),_mat("ektopia_foundation",Color("#8F8A79")))
	_solid_box(self,"EktopiaFloor",ek+Vector3(0,0.14,0),Vector3(21,0.28,17),wall)
	_box(self,"EktopiaBack",ek+Vector3(0,2.3,-8),Vector3(21,4.6,0.5),wall)
	for x in [-10.0,10.0]: _box(self,"EktopiaSide",ek+Vector3(x,2.3,0),Vector3(0.5,4.6,17),wall)
	_box(self,"EktopiaRoof",ek+Vector3(0,4.7,0),Vector3(23,0.35,19),roof)
	_box(self,"EktopiaFacadeSign",ek+Vector3(0,3.9,8.48),Vector3(8.4,0.8,0.13),
		_mat("ektopia_sign",Color("#284640")))
	var ektopia_name := Label3D.new()
	ektopia_name.name = "EktopiaFacadeLetters"
	ektopia_name.text = "EKTOPIA"
	ektopia_name.font_size = 64
	ektopia_name.pixel_size = 0.011
	ektopia_name.modulate = Color("#F4E9CD")
	ektopia_name.position = ek+Vector3(0,3.72,8.59)
	add_child(ektopia_name)
	for x in [-8.8,-3.1,3.1,8.8]:
		_box(self,"EktopiaFrontMasonry",ek+Vector3(x,2.3,8.25),
			Vector3(2.4,4.6,0.45),wall)
	for x in [-6.0,6.0]:
		_box(self,"EktopiaWindowSill",ek+Vector3(x,1.0,8.3),Vector3(3.5,2.0,0.45),wall)
		_box(self,"EktopiaWindowLintel",ek+Vector3(x,4.0,8.3),Vector3(3.5,1.2,0.45),wall)
		var window := _box(self,"EktopiaTerrariumWindow",ek+Vector3(x,2.6,8.35),
			Vector3(3.3,1.7,0.08),_mat("ektopia_glass",Color("#72979A")))
		window.transparency = 0.33
	_box(self,"EktopiaDoorLintel",ek+Vector3(0,4.1,8.3),Vector3(3.4,1.0,0.45),wall)
	_box(self,"EktopiaEntranceDoors",ek+Vector3(0,1.8,8.34),Vector3(2.6,3.6,0.15),
		_mat("ektopia_door",Color("#355449")))
	var door_step := ek+Vector3(0,0.08,8.65)
	var path_step := _point(ek_site+Vector2(0,14.2),0.10)
	for step in 12:
		var t := float(step+0.5)/12.0
		var tread_at := door_step.lerp(path_step,t)
		_solid_box(self,"EktopiaEntryStair_%d" % step,tread_at,
			Vector3(3.5,0.18,0.52),_mat("ektopia_steps",Color("#9F9886")))
	var tank_glass := StandardMaterial3D.new()
	tank_glass.albedo_color = Color(0.54,0.77,0.72,0.22)
	tank_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tank_glass.roughness = 0.12
	for x in [-6.0,0.0,6.0]:
		var case_at := ek+Vector3(x,1.35,-3.0)
		_solid_box(self,"EktopiaTerrarium",case_at,Vector3(4.2,2.3,2.2),tank_glass)
		_box(self,"EktopiaTerrariumBed",case_at+Vector3(0,-0.75,0),
			Vector3(3.9,0.18,2.0),_mat("tank_soil",Color("#8A7050")))
		_plant(self,case_at+Vector3(1.4 if x > 0 else -1.4,-0.66,-0.38),1.1)
		_box(self,"EktopiaPlinth",case_at-Vector3.UP*0.96,Vector3(4.13,0.22,2.09),
			_mat("tank_plinth",Color("#4D695D")))
		_box(self,"EktopiaCanopy",case_at+Vector3.UP*1.16,Vector3(4.27,0.15,2.29),
			_mat("tank_plinth",Color("#4D695D")))
		# Low, warm exhibit lighting reaches beneath the opaque roof.
		var light := OmniLight3D.new()
		light.position = case_at + Vector3(-0.35,0.83,0.8)
		light.light_color = Color("#FFE1AC")
		light.light_energy = 1.65
		light.omni_range = 4.6
		light.omni_attenuation = 0.7
		add_child(light)
		for i in 4:
			var side := 1.0 if x > 0 else -1.0
			_orb(self,"TerrariumStone",case_at+Vector3(side*(0.84+i*0.23),-0.6,-0.35+0.23*sin(i*2)),
				Vector3(0.55,0.33+0.18*(i%2),0.42),_mat("river_stone",Color("#B39369")))
	# A shallow pool with an exposed sandbar against the terrarium row.
	var pool := ek + Vector3(0,0.29,0.45)
	_orb(self,"EktopiaPool",pool,Vector3(6.8,0.045,4.5),_mat("pool",Color("#418887")))
	_orb(self,"EktopiaSandbar",pool+Vector3(0.36,0.015,-0.4),Vector3(5.25,0.07,2.66),
		_mat("sandbar",Color("#BC9B69")))
	for i in 15:
		var theta := TAU*i/15.0
		var bank := pool + Vector3(3.25*cos(theta),0.04,2.14*sin(theta))
		_orb(self,"BaskingStone",bank,Vector3(0.73+0.12*cos(i),0.35+0.14*sin(i),0.59),
			_mat("river_stone",Color("#B39369")))
	var gift := _point(Vector2(1170,-185))
	_box(self,"GiftsSnacks",gift+Vector3(0,1.8,0),Vector3(13,3.6,10),wall)
	_box(self,"GiftsRoof",gift+Vector3(0,3.8,0),Vector3(15,0.4,12),roof)
	_sign(self,"GIFTS & SNACKS",gift+Vector3(0,1.9,5.5),7.5)
	var edu := _point(Vector2(1230,-105))
	_box(self,"EducationCenter",edu+Vector3(0,2.1,0),Vector3(16,4.2,11),wall)
	_box(self,"EducationRoof",edu+Vector3(0,4.35,0),Vector3(18,0.35,13),roof)
	_sign(self,"EDUCATION CENTER",edu+Vector3(0,2.2,6.3),8.0)
	var classroom := _point(Vector2(1135,-60))
	_box(self,"ClassroomC",classroom+Vector3(0,1.5,0),Vector3(9,3,7),wall)
	_box(self,"ClassroomRoof",classroom+Vector3(0,3.2,0),Vector3(11,0.35,9),roof)
	# Bring the feeding rail alongside the giraffe, so a visitor can meet its
	# head at platform height without the animal leaving its yard.
	var deck := _point(Vector2(1305,-192))
	var deck_level := deck.y+4.03
	_solid_box(self,"GiraffeFeedingDeck",Vector3(deck.x,deck_level-0.18,deck.z),Vector3(16,0.36,9),wood)
	for i in 15:
		_box(self,"GiraffeDeckPlank",Vector3(deck.x-7.35+i*1.05,deck_level+0.045,deck.z),
			Vector3(0.94,0.09,8.8),_mat("deck_plank",Color("#9A7950")))
	var ramp_top := Vector3(deck.x,deck_level-0.2,deck.z+4.5)
	var ramp_low := _point(Vector2(1305,-163.0),0.12)
	var ramp := _solid_box(self,"GiraffeDeckRamp",(ramp_top+ramp_low)*0.5,
		Vector3(3.3,0.22,ramp_top.distance_to(ramp_low)),wood)
	ramp.rotation.x = atan2(ramp_top.y-ramp_low.y,ramp_low.z-ramp_top.z)
	for step in 16:
		var t := (step+0.5)/16.0
		var tread := ramp_low.lerp(ramp_top,t)
		_box(self,"DeckStairTread",tread+Vector3.UP*0.14,Vector3(3.45,0.14,0.42),
			_mat("stair_edge",Color("#937956")))
	for x in [-7.5,-3.75,0.0,3.75,7.5]:
		for z in [-4.0,4.0]:
			_solid_box(self,"DeckSupport",Vector3(deck.x+x,(deck.y+deck_level)*0.5,deck.z+z),
				Vector3(0.38,deck_level-deck.y,0.38),wood)
			_solid_box(self,"DeckRailPost",Vector3(deck.x+x,deck_level+0.58,deck.z+z),
				Vector3(0.2,1.16,0.2),wood)
	_box(self,"DeckHandrail",Vector3(deck.x-7.5,deck_level+1.12,deck.z),Vector3(0.18,0.18,8.4),wood)
	_box(self,"DeckFrontHandrail",Vector3(deck.x,deck_level+1.12,deck.z-4),Vector3(15.2,0.18,0.18),wood)
	_box(self,"DeckFrontMidrail",Vector3(deck.x,deck_level+0.58,deck.z-4),Vector3(15.2,0.12,0.12),wood)
	# Leave a feeding window in the east rail at the giraffe's head. A low sill
	# continues across it, while the full-height rail and its posts protect the rest.
	for rail_z in [[-4.0,-2.2],[1.6,4.0]]:
		_box(self,"DeckHandrail",Vector3(deck.x+7.5,deck_level+1.12,deck.z+(rail_z[0]+rail_z[1])*0.5),
			Vector3(0.18,0.18,rail_z[1]-rail_z[0]+0.2),wood)
	for z in [-2.2,1.6]:
		_solid_box(self,"DeckFeedingPost",Vector3(deck.x+7.5,deck_level+0.58,deck.z+z),Vector3(0.2,1.16,0.2),wood)
	_solid_box(self,"DeckFeedingSill",Vector3(deck.x+7.5,deck_level+0.2,deck.z-0.3),Vector3(0.16,0.24,3.8),wood)
	_lectern(self,"MASAI GIRAFFE",Vector3(deck.x+5.6,deck_level+0.09,deck.z-3.5))
	_sign(self,"GIRAFFE ENCOUNTERS",_point(Vector2(1294,-178)),9.0)
	var barn := _point(Vector2(1325,-209))
	# The west bay shelters the lion. Keep the roof, footprint and barn origin
	# while opening that bay all the way through to the north viewing rail.
	var shelter := Node3D.new()
	shelter.name = "GiraffeHoldingBarn"
	shelter.position = barn
	add_child(shelter)
	_box(shelter,"BarnStalls",Vector3(2.46,2.8,0),Vector3(8.08,5.6,9),wall)
	_box(self,"GiraffeBarnRoof",barn+Vector3(0,5.7,0),Vector3(15,0.55,11),roof)
	var door := Node3D.new()
	door.name = "GiraffeBarnDoor"
	door.position = barn+Vector3(-2,2.15,4.56)
	add_child(door)
	_box(door,"OverheadTrack",Vector3(1.85,2.2,0),Vector3(8.38,0.12,0.15),wood)
	_box(door,"OpenSlidingDoor",Vector3(3.75,0,0),Vector3(4.5,4.3,0.12),_mat("barn_door",Color("#4C665A")))
	for z in [-4.38,4.38]:
		_box(shelter,"BarnLintel",Vector3(0,4.96,z),Vector3(13.42,0.46,0.52),wood)
		for x in [-6.38,-1.55,6.38]:
			_box(shelter,"BarnTimber",Vector3(x,2.68,z),Vector3(0.31,5.36,0.42),wood)
	for i in 11:
		_box(shelter,"BarnBoard",Vector3(-1.61,1.32,i*0.83-4.15),Vector3(0.09,2.64,0.8),
			_mat("stall_board%d" % (i%2),Color("#A46844") if i%2 else Color("#97613E")))
	for q in [Vector2(1294,-208),Vector2(1316,-209)]:
		var browse := _point(q)
		_box(self,"GiraffeBrowsePole",browse+Vector3.UP*3.4,Vector3(0.36,6.8,0.36),wood)
		_orb(self,"GiraffeBrowse",browse+Vector3.UP*6.9,Vector3(3.1,2.2,2.8),_mat("browse",Color("#648656")))
	var farm := _point(Vector2(1125,-172))
	for x in [-13.0,13.0]:
		for z in [-11.0,11.0]: _box(self,"FutureFarmPost",farm+Vector3(x,1,z),Vector3(0.2,2,0.2),wood)
	_box(self,"FutureFarmBarn",farm+Vector3(0,2.1,-4),Vector3(12,4.2,9),wall)
	_box(self,"FutureFarmRoof",farm+Vector3(0,4.4,-4),Vector3(14,0.5,11),roof)
	_sign(self,"FUTURE FARMYARD",farm+Vector3(0,0,12.5),8.0)
	var aviary := _point(Vector2(1200,-190))
	for x in [-10.0,10.0]:
		for z in [-7.0,7.0]: _box(self,"AviaryPost",aviary+Vector3(x,2,z),Vector3(0.18,4,0.18),wood)
	_box(self,"AviaryCanopy",aviary+Vector3(0,4.2,0),Vector3(21,0.24,15),roof)
	_sign(self,"AVIARY",aviary+Vector3(0,0,8.5),5.5)
	var playground := _point(Vector2(1120,-70))
	_box(self,"PlaygroundPlatform",playground+Vector3(0,1.1,0),Vector3(5,0.2,5),wood)
	_box(self,"PlaygroundSlide",playground+Vector3(0,0.75,4),Vector3(1.2,0.15,6),_mat("slide",Color("#D39A51")))
	_sign(self,"PLAYGROUND",playground+Vector3(0,0,8.5),6.5)
	# Small visitor amenities make the loop inhabited without a global crowd pool.
	for q in [Vector2(1160,-78),Vector2(1220,-119),Vector2(1182,-165),Vector2(1330,-182)]:
		var at := _point(q,0.45)
		_box(self,"ZooBench",at,Vector3(2.8,0.22,0.7),wood)
		_box(self,"BenchBack",at+Vector3(0,0.55,0.28),Vector3(2.8,0.95,0.16),wood)
	for q in [Vector2(1180,-65),Vector2(1210,-115),Vector2(1270,-165),
		Vector2(1324,-163),Vector2(1350,-225),Vector2(1150,-170),
		Vector2(1240,-130),Vector2(1200,-195),Vector2(1180,-210),
		Vector2(1160,-90)]:
		_habitat_tree(self,q,10.0,5.0)
		_orb(self,"ZooPathPlanting",_point(q)+Vector3.UP*0.5,
			Vector3(3.2,1.0,2.6),_mat("path_planting",Color("#547D55")))
	for row in [[Vector2(1188,-42),"ZOO LOOP"],
		[Vector2(1240,-145),"WILDLIFE CONSERVATION"],
		[Vector2(1335,-178),"GIRAFFE ENCOUNTERS"],
		[Vector2(1350,-225),"ASIA HABITATS"]]:
		_sign(self,row[1],_point(row[0]),5.5)
		_box(self,"ZooTrashBin",_point(row[0]+Vector2(2,0))+Vector3.UP*0.55,
			Vector3(0.7,1.1,0.7),_mat("bin",Color("#405D55")))

func _animal_visual(id: String, phase_offset := 0.0) -> Node3D:
	var root := Node3D.new()
	root.name = "Animal_%s" % id
	root.add_to_group("zoo_animal")
	root.set_meta("species_id",id)
	root.set_meta("phase",float(animals.size())*0.71+phase_offset)
	var model: Node3D = load(RESIDENTS % id).instantiate()
	model.name = "AnimalMesh"
	root.add_child(model)
	model.rotation.y = PORTRAIT_YAW[id]
	model.position.y = 0.18 # habitat substrate above terrain, or wading depth
	var motion: AnimationPlayer = model.get_node("AnimationPlayer")
	var clip := motion.get_animation("Sunday")
	clip.loop_mode = Animation.LOOP_LINEAR
	motion.play("Sunday")
	motion.seek(fposmod(float(root.get_meta("phase")),clip.length),true)
	if id == "gibbon":
		model.position.y = 0.0
		var grip := _timber(root,"Grip",0.055,_mat("grip",Color("#A16A3D")))
		_span(grip,Vector3(-0.95,3.12,0),Vector3(0.95,3.12,0))
		for side in [-1,1]:
			_timber(root,"Rope%d" % side,0.026,_mat("sisal",Color("#C59A5F")))
	return root

func _people():
	var spots := [Vector2(1172,-15),Vector2(1180,-13),Vector2(1174,-26),
		Vector2(1183,-40),Vector2(1190,-48),Vector2(1200,-78),
		Vector2(1160,-90),Vector2(1140,-96),Vector2(1213,-130),
		Vector2(1235,-137),Vector2(1167,-165),Vector2(1190,-170),
		Vector2(1250,-185),Vector2(1285,-170),Vector2(1300,-171),
		Vector2(1327,-181),Vector2(1335,-185),Vector2(1352,-225),
		Vector2(1364.3,-231.8),Vector2(1373.3,-231.8)]
	for i in spots.size():
		var who := CONTENT.single_body(preload("res://crowd/crowd.gd").pick_look({"id":"zoo_visitor_%d"%i,"body_type":"average", "sex":"female" if i%2 else "male",
			"age_band":"adult","outfit_style":"casual","outfit":"zoo_visitor_%d"%i}))  # b35: no beards on women
		who.name = "ZooVisitor_%d"%i
		who.position = _point(spots[i])
		add_child(who)
	var stroller_spots := [Vector2(1179,-14),Vector2(1214,-132),Vector2(1350,-226)]
	for i in stroller_spots.size():
		var q: Vector2 = stroller_spots[i]
		var at := _point(q)
		_box(self,"ZooStrollerBody_%d" % i,at+Vector3.UP*0.67,Vector3(0.85,0.44,1.3),
			_mat("stroller",Color("#547C84")))
		_orb(self,"ZooStrollerCanopy",at+Vector3(0,1.0,-0.22),Vector3(0.95,0.55,0.75),
			_mat("stroller_canopy",Color("#C76D53")))
		for x in [-0.36,0.36]:
			for z in [-0.45,0.45]:
				_orb(self,"ZooStrollerWheel",at+Vector3(x,0.25,z),Vector3(0.24,0.24,0.24),
					_mat("wheel",Color("#282F30")))
	var keeper := CONTENT.single_body({"id":"zoo_keeper","body_type":"average","sex":"female","age_band":"adult",
		"outfit_style":"uniform","outfit":"zoo_keeper"})
	keeper.name = "ZooKeeper"
	keeper.position = _point(Vector2(1303,-181))
	add_child(keeper)

# b39 PERF: in play the build is spread over frames (one frame was 266-280 ms on the M1 Mac on the fast-flight bench, the
# worst single hitch of the route). sync (default, tools / checks) builds it all at once as before.
var _gen := 0
func _step(gen: int) -> bool:
	if not is_inside_tree():
		return false
	await get_tree().process_frame
	return gen == _gen and _built

func build(sync := true):
	if _built: return
	_built = true
	_gen += 1
	var gen := _gen
	# The visitor network follows mapped OSM footways inside the City of
	# Greenville's zoo parcel. Keeping each way separate preserves junctions.
	var gate: Node3D = main.get_node_or_null("World/greenville_zoo_gate")
	if gate:
		_entry_bed(gate, Vector2(9.5,-11.1))
		_entry_bed(gate, Vector2(7,10.2))
	var path_data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PATHS_PATH))
	for row in path_data.get("paths",[]):
		var points: Array = []
		for pair in row.points:
			points.append(Vector2(float(pair[0]),float(pair[1])))
		if gate and row.name == "ZooEntranceApproach":
			continue  # entirely within the landmark paving
		if gate and row.name == "ZooPath_822064590" and points.size() >= 3:
			points.resize(points.size()-2)  # the final two knots lie on the plaza
			_entrance_ramp(gate,points.back())
		if row.name == "ZooAsiaSpur":
			points[-1] = Vector2(1378.5,-230.3) # it ends on the walk along the glass
		var path_width := 3.8 if row.name == "ZooVisitorLoop" else 3.0
		_path(points,path_width+0.5,row.name+"Edge",true)
		_path(points,path_width,row.name)
		if not sync and not await _step(gen): return
	for id in HABITATS:
		_habitat(id,HABITATS[id])
		if not sync and not await _step(gen): return
	_wooded_boundary()
	if not sync and not await _step(gen): return
	_buildings()
	if not sync and not await _step(gen): return
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	for row in data.get("animals",[]):
		var id: String = row.species_id
		if not ANIMAL_PLACES.has(id): continue
		var n := _animal_visual(id)
		n.set_meta("area",row.area)
		n.position = _point(ANIMAL_PLACES[id])
		n.set_meta("home",n.position)
		if id in ["giant_anteater","lion"]:
			var q: Vector2 = ANIMAL_PLACES[id]
			var east := _point(q+Vector2.RIGHT) - _point(q-Vector2.RIGHT)
			var south := _point(q+Vector2.DOWN) - _point(q-Vector2.DOWN)
			n.set_meta("ground_normal",south.cross(east).normalized())
		n.rotation.y = PI
		_pose_exhibit(id,n)
		for part in n.find_children("*","MeshInstance3D",true,false):
			part.visibility_range_end = 220.0
		add_child(n)
		animals[id] = n
		if not sync and not await _step(gen): return
	_people()

func clear():
	_gen += 1  # b39: a build still spreading over frames stops
	if not _built: return
	for child in get_children(): child.queue_free()
	animals.clear()
	_built = false
