extends SceneTree
## Godot --headless --path game --script ../tools/check_touring.gd
## Exercise the same visual rebuilds as changing mode or equipping saved gear.
var failures := 0
var checks := 0

func _initialize():
	run.call_deferred()

func check(ok: bool, message: String):
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func weighted(mesh: Mesh, skin: Skin) -> Dictionary:
	var a := mesh.surface_get_arrays(0)
	var joints: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var used := {}
	if joints.size()!=4*a[Mesh.ARRAY_VERTEX].size(): return {}
	for i in range(0,joints.size(),4):
		var total := 0.
		for k in 4:
			if weights[i+k]<=0.: continue
			if joints[i+k]>=skin.get_bind_count(): return {}
			used[String(skin.get_bind_name(joints[i+k]))] = true
			total += weights[i+k]
		if absf(total-1.)>.001: return {}
	return used

func clothing(p: Node3D, satchel: bool, scarf: bool):
	for rig: Node in [p.rider_skel, p.rider_lod1]:
		var body := rig.find_child("body", true, false) as MeshInstance3D
		var label := "%s %s %s " % [p.appearance.build, p.mode, rig.name]
		for part in ["Satchel", "Scarf"]:
			var expected := satchel if part == "Satchel" else scarf
			var items := rig.find_children(part, "MeshInstance3D", true, false)
			check(items.size() == int(expected), label + part + " count")
			if items.is_empty(): continue
			var mi: MeshInstance3D = items[0]
			check(mi.is_visible_in_tree() and mi.mesh == load("res://player/art/%s.res" % part.to_lower())
				and mi.skin == body.skin and not weighted(mi.mesh, mi.skin).is_empty()
				and mi.get_node_or_null(mi.skeleton) == body.get_node_or_null(body.skeleton)
				and mi.material_override == body.material_override, label + part + " fitted to this rig")
			check(mi.visibility_range_begin == body.visibility_range_begin and mi.visibility_range_end == body.visibility_range_end
				and mi.custom_aabb == body.custom_aabb and mi.cast_shadow == body.cast_shadow, label + part + " follows rider visibility")

func run():
	var player = load("res://player/player.gd")
	for build in ["male","female"]:
		var p = player.new()
		p.name = "2"
		p.mode = "bike"
		p.appearance = player.normalize({"build":build})
		root.add_child(p)
		p.set_physics_process(false)
		var saved: Dictionary = p.appearance.duplicate(true)
		var body: MeshInstance3D = p.rider_skel.find_child("body",true,false)
		var side := preload("res://content/char_kit.gd").sidecar("res://assets/characters/rider/rider_wardrobe_"+build+".glb")
		for key in side.outfit_variants+side.hair_variants+side.face_variants.filter(func(f): return f!="face_glasses")+["face_freckles","glasses_round","glasses_halfrim","helmet_riding","body"]:
			var path := "res://sunday/cast/%s_%s.res" % [build,key]
			var mesh = load(path)
			check(mesh!=null and not weighted(mesh,body.skin).is_empty(),path+" fits original skin")
		for mode in ["bike","ebike","cargo_bike"]:
			p.mode = mode
			var vehicle: MeshInstance3D = p.veh_skel.find_child("ebike" if mode=="ebike" else "bike",true,false)
			var used := weighted(vehicle.mesh,vehicle.skin)
			check(used.has_all(["frame","wheel_front","wheel_rear","crank","handlebar"]),mode+" animated bike")
			clothing(p, true, true)
			var part := "CargoCrate" if mode=="cargo_bike" else "Daisies"
			var item: MeshInstance3D = p.visual.find_child(part,true,false)
			check(item!=null and item.visibility_range_end==40. and not weighted(item.mesh,item.skin).is_empty(),mode+" "+part)
			check(p.appearance==saved,mode+" preserves saved look")
			check((p.visual.find_child("Battery",true,false)!=null)==(mode=="ebike"),mode+" battery")
			p.set_cycle_lights(-10)
			check(p.visual.get_node("CycleHeadlight").visible and p.visual.get_node("CycleTaillight").visible,mode+" night lighting")
		p.mode = "bike"
		p.appearance = {"build":build,"outfit":"wintercoat"}
		clothing(p, true, false)
		for gear in ["trailkit_picnic_pack","trailkit_firefly_wings","trailkit_sunset_scarf"]:
			p.appearance = {"build":build,"gear":{"trailkit":gear}}
			clothing(p, gear=="trailkit_sunset_scarf", gear!="trailkit_sunset_scarf")
		p.appearance = player.normalize({"build":build,"gear":{"paint":"paint_swamp_green","basket":"basket_wicker","back":"back_daypack_bwg","neck":"neck_trail_medal"}})
		clothing(p, false, false)
		check(p.visual.find_child("MarketBasket",true,false)!=null,"basket upgrade")
		for part in ["Daisies","Scarf","Satchel"]:
			check(p.visual.find_child(part,true,false)==null,"equipped gear replaces "+part)
		var frame: MeshInstance3D = p.veh_skel.find_child("bike",true,false)
		check(frame.get_instance_shader_parameter("accent_replace")==1.,"equipped paint")
		p.mode = "walk"
		check(not p.visual.get_meta("touring",false),"dismount")
		p.free()
	print("TOURING ",checks-failures,"/",checks)
	quit(int(failures>0))
