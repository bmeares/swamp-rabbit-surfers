extends SceneTree
# Real rider rigs and per-camera full-rig culling.
# Optional native captures: -- --render --out=/absolute/folder
var PLAYER: GDScript
const FP := preload("res://player/first_person_visual.gd")
const FEEL := preload("res://player/feel_prefs.gd")
class Fixture extends Node3D:
	var coop = null
class LayerOwner extends Node3D:
	var coop_index := 0
var failed := false
var render := false
var out := ""
var stage: Node3D
var riders: Node3D
func check(ok: bool,message: String):
	print("FIRST_PERSON_BODY %s %s" % ["PASS" if ok else "FAIL",message])
	failed=failed or not ok
func _initialize(): call_deferred("run")
func actor(index: int, build := "male") -> CharacterBody3D:
	var p=PLAYER.new()
	p.name=str(index)
	p.coop_index=index
	p.appearance=PLAYER.normalize({"build":build,"outfit":"casual"})
	p.set_physics_process(false)
	riders.add_child(p)
	p.cam=Camera3D.new()
	stage.add_child(p.cam)
	p.cam.make_current()
	return p
func pose(p: Node, clip: String):
	p.rider_anim.play(clip)
	p.rider_anim.advance(0.25)
	p.rider_anim.pause()
	p.rider_skel.force_update_all_bone_transforms()
	if p.mode=="skates": p._skate_feet()
func visible_in(mesh: MeshInstance3D, camera: Camera3D) -> bool:
	return mesh.is_visible_in_tree() and (mesh.layers & camera.cull_mask)!=0
func framed(camera: Camera3D, point: Vector3) -> bool:
	var p := camera.unproject_position(point)
	var size := root.get_visible_rect().size
	return not camera.is_position_behind(point) and Rect2(Vector2.ZERO,size).has_point(p)
func snapshot(label: String):
	if not render: return
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(label+".png"))
	print("FIRST_PERSON_BODY STILL ",label)
func run():
	PLAYER=load("res://player/player.gd")
	for arg in OS.get_cmdline_user_args():
		if arg=="--render": render=true
		elif arg.begins_with("--out="): out=arg.trim_prefix("--out=")
	if render:
		DirAccess.make_dir_recursive_absolute(out)
		root.size=Vector2i(1280,800)
	FEEL.set_first_person(true)
	stage=Fixture.new()
	root.add_child(stage)
	riders=Node3D.new()
	stage.add_child(riders)
	var environment := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color("8cb8d3")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("dce8f0")
	env.ambient_light_energy=0.8
	environment.environment=env
	stage.add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees=Vector3(-45,-30,0)
	stage.add_child(sun)
	var floor := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size=Vector2(40,40)
	floor.mesh=plane
	var material := StandardMaterial3D.new()
	material.albedo_color=Color("94a27c")
	floor.material_override=material
	stage.add_child(floor)
	var p:=actor(2)
	for build: String in ["male","female"]:
		p.appearance=PLAYER.normalize({"build":build,"outfit":"casual"})
		p._build_visual()
		for mode: String in ["bike","skates"]:
			p.mode=mode
			if mode=="bike":
				p._animate(.033)
				check(p.rider_anim.current_animation=="coast","%s stopped cyclist keeps hands on the bars" % build)
			pose(p,"pedal" if mode=="bike" else "motion/skate_stand")
			p._follow_cam(1.0/60.0)
			if mode=="bike":
				p.cam_pitch=p.FIRST_PERSON_PITCH
				p._follow_cam(1.0/60.0)
				var grips: Vector3=p.veh_skel.global_transform*p.veh_skel.get_bone_global_pose(p.veh_skel.find_bone("handlebar")).origin
				print("FIRST_PERSON_GEOMETRY ",build," eye=",p.cam.global_position," grips=",grips," pixel=",p.cam.unproject_position(grips)," size=",root.get_visible_rect().size)
				check(framed(p.cam,grips),"%s default first-person view includes handlebars without looking down" % build)
				if build=="male": await snapshot("bike_default")
			p.cam_pitch=1.2
			p._follow_cam(1.0/60.0)
			var head_records: Array=p.visual.get_meta("first_person_heads")
			check(p.visual.visible and head_records.size()>=6 and head_records.all(func(r): return not visible_in(r[0],p.cam)),"%s %s hides its complete local rig without affecting other cameras" % [build,mode])
			check(head_records.all(func(r): return r[0].cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_ON or r[0].visibility_range_begin>0.0),"head culling preserves the rider's near-view shadows")
			var other:=Camera3D.new()
			stage.add_child(other)
			check(head_records.all(func(r): return int(r[1])==0 or not r[0].is_visible_in_tree() or visible_in(r[0],other)),"other cameras retain all selected head parts and their original visibility")
			other.free()
			var bodies: Array = p.visual.find_children("body","MeshInstance3D",true,false)
			check(not bodies.is_empty() and bodies.all(func(m): return not visible_in(m,p.cam)),"no partial limb meshes remain visible in first person")
			if mode=="bike":
				var handlebar: int=p.veh_skel.find_bone("handlebar")
				var point: Vector3=p.veh_skel.global_transform*p.veh_skel.get_bone_global_pose(handlebar).origin
				check(handlebar>=0 and framed(p.cam,point),"bike handlebars project inside the downward view")
			else:
				var feet_visible := true
				for foot: String in ["foot.L","foot.R"]:
					var point: Vector3=p.rider_skel.global_transform*p.rider_skel.get_bone_global_pose(p.rider_skel.find_bone(foot)).origin
					feet_visible=feet_visible and framed(p.cam,point)
				check(feet_visible,"both skating feet project inside the downward view")
			if build=="male": await snapshot(mode+"_down")
			p.cam_pitch=0.0
			p._follow_cam(1.0/60.0)
			if build=="male": await snapshot(mode+"_horizon")
			FEEL.set_first_person(false)
			p._follow_cam(1.0/60.0)
			check(head_records.all(func(r): return r[0].layers==r[1]) and (p.cam.cull_mask & FP.HEAD_LAYERS)==FP.HEAD_LAYERS,"third person restores original head layers and camera mask")
			if build=="male": await snapshot(mode+"_third_person")
			FEEL.set_first_person(true)
	# A crouching skater's lens follows the actual head rather than floating
	# half a meter above it at the old fixed height.
	p.mode="skates"
	pose(p,"motion/skate_sprint")
	p._follow_cam(1.0)
	var head: int=p.rider_skel.find_bone("head")
	var head_world: Vector3=p.rider_skel.global_transform*p.rider_skel.get_bone_global_pose(head).origin
	check(p.cam.global_position.distance_to(head_world)<0.3 and p.cam.global_position.y<1.5,"sprint skating uses the crouched head's eye position")
	var guest:=actor(3)
	guest._follow_cam(1.0/60.0)
	guest.cam.cull_mask=FP.camera_mask(guest,p.cam.cull_mask)
	check((guest.cam.cull_mask & FP.head_layer(p))!=0 and (guest.cam.cull_mask & FP.head_layer(guest))==0,"split guest excludes its own head while retaining player 1's head")
	var remote:=actor(4)
	FP.apply(remote,false)
	remote.set_multiplayer_authority(999)
	FP.apply(remote,true)
	check(FP.head_layer(remote)==0 and remote.visual.get_meta("first_person_heads").all(func(r): return r[0].layers==r[1]),"remote riders never share a local owner's hidden-head layer")
	var cpu:=actor(5)
	cpu.set_meta("party_bot",true)
	FP.apply(cpu,true)
	check(FP.head_layer(cpu)==0 and cpu.visual.get_meta("first_person_heads").all(func(r): return r[0].layers==r[1]),"host-owned CPUs stay completely visible in first person")
	var layers := {}
	for index: int in [0,2,3,4,5,6,7,8,9,10,11,12]:
		var owner:=LayerOwner.new()
		owner.coop_index=index
		stage.add_child(owner)
		layers[FP.head_layer(owner)]=true
		owner.free()
	check(layers.size()==12 and not layers.has(0),"all twelve local players receive distinct head layers, including player 1")
	check((FP.HEAD_LAYERS & (1 << 19))==0,"head layers preserve Photo Mode's independent hidden-subject layer")
	FEEL.set_first_person(false)
	stage.free()
	await process_frame
	quit(1 if failed else 0)
