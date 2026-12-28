extends RefCounted
## Dress the city rig in its touring kit. The paint and attachments are visual
## only. Purchases and the player's saved appearance retain their own slots.
const Kit = preload("res://content/char_kit.gd")
const Gear = preload("res://player/gear_visuals.gd")

static func attach(source: MeshInstance3D, mesh: ArrayMesh, title: String):
	var part := MeshInstance3D.new()
	part.name = title
	part.mesh = mesh
	part.skin = source.skin
	part.skeleton = source.skeleton
	part.transform = source.transform
	part.material_override = Kit.material()
	part.custom_aabb = source.custom_aabb
	part.visibility_range_begin = source.visibility_range_begin
	part.visibility_range_end = source.visibility_range_end
	part.cast_shadow = source.cast_shadow
	source.get_parent().add_child(part)

# A bike standing by itself, the very bike a rider gets: origin on the ground, front to -Z. `paint` is a frame colour;
# `basket` false leaves the front rack without its flowers (a bike that carries something else). `look`: whose bike it is.
static func parked(mode := "bike", paint := Color.TRANSPARENT, basket := true, look := {}) -> Node3D:
	var stand := Node3D.new()
	stand.name = "ParkedBike"
	var path := "res://assets/v2/vehicles/%s.glb" % ("ebike" if mode=="ebike" else "bike")
	if not ResourceLoader.exists(path): return stand
	var bike: Node3D = load(path).instantiate()
	stand.add_child(bike)
	dress(null,bike,mode,look)
	if paint.a > 0.:
		var frame := bike.find_child("ebike" if mode=="ebike" else "bike",true,false) as MeshInstance3D
		frame.set_instance_shader_parameter("accent_tint",paint)
		frame.set_instance_shader_parameter("accent_replace",1.)
	if not basket:
		var flowers := bike.find_child("Daisies",true,false)
		if flowers: flowers.free()
	return stand

# The same bike from 40 m on (bike_lod1.glb, ebike_lod1.glb): the kit's one material, so its frame takes the near one's paint.
# `basket` false folds the basket and its lamp away on their own bone.
static func distant(bike: Node3D, paint := Color.TRANSPARENT, basket := true):
	if not basket:
		for bones: Skeleton3D in bike.find_children("*","Skeleton3D",true,false):
			var hook := bones.find_bone("basket")
			if hook >= 0: bones.set_bone_pose_scale(hook,Vector3.ONE*.001)
	for part: MeshInstance3D in bike.find_children("*","MeshInstance3D",true,false):
		part.material_override = Kit.material()
		if paint.a > 0.:
			part.set_instance_shader_parameter("accent_tint",paint)
			part.set_instance_shader_parameter("accent_replace",1.)

static func dress(rider: Node3D, bike: Node3D, mode: String, look: Dictionary):
	var frame := bike.find_child("ebike" if mode=="ebike" else "bike",true,false) as MeshInstance3D
	if not frame or not frame.skin: return
	bike.get_parent().set_meta("touring",true)
	frame.mesh = preload("res://player/art/touring.res")
	frame.material_override = Kit.material()
	var paint := Gear.equipped(look,"paint")
	if paint != "":
		frame.set_instance_shader_parameter("accent_tint",Color(Gear.item(paint).color))
		frame.set_instance_shader_parameter("accent_replace",1.)
	if mode=="ebike":
		attach(frame,preload("res://player/art/battery.res"),"Battery")
	if mode=="cargo_bike":
		attach(frame,preload("res://player/art/crate.res"),"CargoCrate")
	elif Gear.equipped(look,"basket")=="basket_wicker":
		attach(frame,preload("res://player/art/peaches.res"),"MarketBasket")
	else:
		attach(frame,preload("res://player/art/daisies.res"),"Daisies")
	if not rider or not rider.has_meta("kit"): return
	# The two wardrobe rigs are siblings. Each carries its own skinned
	# accessories so the scarf and bag follow the same pose and distance cut.
	_clothing(rider, look)
	var far := rider.get_parent().get_node_or_null(String(rider.name) + "_lod1")
	if far and far.has_meta("kit"): _clothing(far, look)

static func _clothing(rider: Node, look: Dictionary):
	var body := rider.find_child("body",true,false) as MeshInstance3D
	if not body: return
	var kit := Gear.equipped(look,"trailkit")
	if Gear.equipped(look,"back")=="" and kit not in ["trailkit_picnic_pack","trailkit_firefly_wings"]:
		attach(body,preload("res://player/art/satchel.res"),"Satchel")
	if Gear.equipped(look,"neck")=="" and kit!="trailkit_sunset_scarf" and look.outfit!="wintercoat":
		attach(body,preload("res://player/art/scarf.res"),"Scarf")
