extends RefCounted
# Lightweight, inspectable shop models; shared primitives need no texture downloads.
static func part(root: Node3D, mesh: Mesh, at: Vector3, color: Color, rotation := Vector3.ZERO) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	node.rotation_degrees = rotation
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = .35
	mat.metallic = .3
	node.material_override = mat
	root.add_child(node)
	return node

static func cylinder(radius: float, height: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius; mesh.bottom_radius = radius; mesh.height = height
	mesh.radial_segments = 24
	return mesh

static func make(item: Dictionary) -> Node3D:
	var root := Node3D.new()
	var color := Color(str(item.get("color", "719265")))
	var dark := Color("233630")
	var gold := Color("e3bb63")
	var base := cylinder(.8, .08)
	part(root, base, Vector3(0,.25,0), dark)
	match str(item.get("preview", "flask")):
		"lens":
			part(root,cylinder(.33,.85),Vector3(0,1.2,0),dark,Vector3(90,0,0))
			part(root,cylinder(.38,.12),Vector3(0,1.2,.45),color,Vector3(90,0,0))
			part(root,cylinder(.3,.02),Vector3(0,1.2,.52),Color("62b4be"),Vector3(90,0,0))
		"tank":
			for x in [-.26,.26]:
				part(root,cylinder(.23,1.15),Vector3(x,1.05,0),color)
				part(root,cylinder(.12,.14),Vector3(x,1.68,0),dark)
		"bearings":
			for x in [-.38,.38]:
				var ring := TorusMesh.new();ring.inner_radius=.2;ring.outer_radius=.38
				part(root,ring,Vector3(x,1.1,0),color,Vector3(90,0,0))
		"radar":
			var box := BoxMesh.new();box.size=Vector3(.7,1,.25)
			part(root,box,Vector3(0,1.05,0),color)
			part(root,cylinder(.22,.03),Vector3(0,1.16,.15),dark,Vector3(90,0,0))
			part(root,cylinder(.035,.4),Vector3(.22,1.74,0),gold)
		"tripod":
			for angle in [0,120,240]:
				var rad := deg_to_rad(float(angle))
				part(root,cylinder(.04,1.1),Vector3(sin(rad)*.22,.85,cos(rad)*.22),color,Vector3(cos(rad)*22,0,-sin(rad)*22))
			part(root,cylinder(.25,.16),Vector3(0,1.48,0),dark)
		"fins":
			for x in [-.3,.3]:
				var blade := BoxMesh.new();blade.size=Vector3(.38,.06,.95)
				part(root,blade,Vector3(x,.9,.1),color,Vector3(-25,0,0))
				var foot := BoxMesh.new();foot.size=Vector3(.3,.22,.34)
				part(root,foot,Vector3(x,1.1,-.25),dark,Vector3(-25,0,0))
		"magnet":
			for x in [-.25,.25]:
				var leg := BoxMesh.new();leg.size=Vector3(.2,.62,.2)
				part(root,leg,Vector3(x,1.05,0),color)
				var tip := BoxMesh.new();tip.size=Vector3(.21,.16,.21)
				part(root,tip,Vector3(x,.67,0),Color("e8e2d4"))
			var bar := BoxMesh.new();bar.size=Vector3(.7,.2,.2)
			part(root,bar,Vector3(0,1.42,0),color)
			part(root,cylinder(.15,.04),Vector3(0,.62,.0),gold,Vector3(90,0,0))
			part(root,cylinder(.11,.04),Vector3(.55,1.0,.1),gold,Vector3(90,0,30))
		"wax":
			var block := BoxMesh.new();block.size=Vector3(.8,.36,.5)
			part(root,block,Vector3(0,.5,0),color)
			var deck := BoxMesh.new();deck.size=Vector3(1.3,.05,.36)
			part(root,deck,Vector3(0,1.25,0),dark,Vector3(0,0,14))
			for x in [-.42,.42]:
				part(root,cylinder(.06,.05),Vector3(x,1.17 + x * .25,.16),Color("e8e2d4"),Vector3(90,0,0))
				part(root,cylinder(.06,.05),Vector3(x,1.17 + x * .25,-.16),Color("e8e2d4"),Vector3(90,0,0))
		"lungs":
			var peak := CylinderMesh.new();peak.top_radius=0;peak.bottom_radius=.7;peak.height=1.1;peak.radial_segments=6
			part(root,peak,Vector3(-.15,.85,0),color)
			var peak2 := CylinderMesh.new();peak2.top_radius=0;peak2.bottom_radius=.5;peak2.height=.8;peak2.radial_segments=6
			part(root,peak2,Vector3(.45,.7,.1),color.darkened(.2))
			part(root,cylinder(.1,.04),Vector3(-.15,1.42,0),Color("f4efe4"))
		"springs":
			for x in [-.3,.3]:
				for i in 4:
					var coil := TorusMesh.new();coil.inner_radius=.1;coil.outer_radius=.16
					part(root,coil,Vector3(x,.45 + i*.13,0),color)
				var sole := BoxMesh.new();sole.size=Vector3(.32,.12,.6)
				part(root,sole,Vector3(x,1.0,0),dark)
		"card":
			var card := BoxMesh.new();card.size=Vector3(1.0,.62,.04)
			part(root,card,Vector3(0,1.1,0),color,Vector3(-10,0,0))
			for i in 5:
				part(root,cylinder(.06,.05),Vector3(-.36+i*.18,1.0,.04),gold if i < 3 else Color("efe3c8"),Vector3(80,0,0))
		"camera":
			var body := BoxMesh.new();body.size=Vector3(.9,.55,.4)
			part(root,body,Vector3(0,1.05,0),dark)
			part(root,cylinder(.2,.3),Vector3(0,1.05,.3),color,Vector3(90,0,0))
			var flash := BoxMesh.new();flash.size=Vector3(.2,.12,.2)
			part(root,flash,Vector3(-.25,1.4,0),gold)
		_:
			part(root,cylinder(.25,.9),Vector3(0,1.0,0),color)
			part(root,cylinder(.18,.15),Vector3(0,1.52,0),dark)
	var label := Label3D.new()
	label.text = "GREENVILLE • SC"
	label.position = Vector3(0,.48,.55)
	label.font_size = 24;label.pixel_size=.004
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = gold
	root.add_child(label)
	return root

# b32: the model the Reedy Rides store and the Collection show for any catalogue item: a gear prop for perks and
# upgrades, else a mannequin in the player's own look wearing / riding the item. Returns the camera framing too.
# Call play(view) once the model is inside a viewport (animation players need the tree).
static func build(life: Node, it: Dictionary) -> Dictionary:
	const GEAR = preload("res://player/gear_visuals.gd")
	var slot := str(it.get("slot", ""))
	var close_up: bool = it.kind == "helmet_colour" or slot in ["head", "helmet", "neck"]
	var view := {"camera": Vector3(1.7, 1.8, 2.2) if close_up else Vector3(2.8, 2, 3.5), "target": Vector3(0, 1.45 if close_up else 1.0, 0),
		"fov": 30.0 if close_up else 42.0, "yaw": 0.0 if it.kind in ["perk", "upgrade"] or slot == "back" else PI, "clip": ""}
	if it.kind in ["perk", "upgrade"]:
		view.model = make(it)
		return view
	var PLAYER = life.main.PLAYER
	var mannequin = PLAYER.new()
	var look: Dictionary = PLAYER.normalize(PLAYER.saved_look(life.main.save)).duplicate(true)
	var mode := "walk"
	if it.kind == "vehicle": mode = it.value
	elif it.kind == "accessory":
		var g: Dictionary = look.get("gear", {}).duplicate()
		g[slot] = it.id
		look.gear = g
		if slot in GEAR.RIDE_SLOTS: mode = str(it.get("modes", ["bike"])[0]) if not it.get("modes", []).is_empty() else "bike"
		if slot == "head" and PLAYER.helmet(look.outfit): look.outfit = "casual"  # a hat shows on foot, not over a helmet outfit
	else: look[it.kind] = it.value
	# The walking mannequin normally hides riding helmets. Preview them with a helmet outfit.
	var helmet_view: bool = it.kind == "helmet_colour" or slot == "helmet"
	if it.kind == "helmet_colour" and PLAYER.helmet(look.outfit): look.outfit = "casual"
	mannequin.appearance = PLAYER.normalize(look)
	mannequin.mode = mode
	mannequin._build_visual()
	if helmet_view:
		for rider in mannequin.visual.get_children():
			if rider.name.begins_with("wardrobe_"): PLAYER.apply_look(rider, mannequin.appearance, true)
	if mannequin.rider_lod1: mannequin.rider_lod1.hide()
	var model: Node3D = mannequin.visual
	if mode == "skates" and mannequin.rider_skel and mannequin.veh_skel:
		var rider: Skeleton3D = mannequin.rider_skel
		var skates: Skeleton3D = mannequin.veh_skel
		if rider.skeleton_updated.is_connected(mannequin._skate_feet):
			rider.skeleton_updated.disconnect(mannequin._skate_feet)
		rider.skeleton_updated.connect(func(): PLAYER.sync_skate_feet(rider, skates))
	mannequin.remove_child(model)
	mannequin.visual = null
	mannequin.free()
	for mesh in model.find_children("*", "MeshInstance3D", true, false):
		if mesh.visibility_range_begin > 0: mesh.hide()
		mesh.visibility_range_end = 0
	view.model = model
	view.clip = "ride/coast" if mode in ["bmx", "longboard"] else "coast" if mode in ["bike", "ebike", "cargo_bike", "trishaw"] else "skate" if mode == "skates" else "idle"
	return view

static func play(view: Dictionary):
	if str(view.get("clip", "")) == "" or not is_instance_valid(view.get("model")): return
	for anim in view.model.find_children("*", "AnimationPlayer", true, false):
		if anim.has_animation(view.clip): anim.play(view.clip)
