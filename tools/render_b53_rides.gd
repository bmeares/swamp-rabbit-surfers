extends SceneTree
# Native review: isolated user directory; --resolution 1280x800 -s ../tools/render_b53_rides.gd -- --render --out=/abs/build/stills
var render := false
var out_dir := "user://b53_rides"
func _initialize(): call_deferred("run")
func run():
	for arg in OS.get_cmdline_user_args():
		if arg=="--render": render=true
		elif arg.begins_with("--out="): out_dir=arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	var stage := Node3D.new()
	root.add_child(stage)
	var env := WorldEnvironment.new()
	env.environment=Environment.new()
	env.environment.background_mode=Environment.BG_COLOR
	env.environment.background_color=Color("9eb8c5")
	env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color=Color.WHITE
	env.environment.ambient_light_energy=.65
	stage.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees=Vector3(-45,-30,0)
	sun.light_energy=1.3
	sun.shadow_enabled=true
	sun.shadow_bias=.02
	sun.shadow_normal_bias=.1
	stage.add_child(sun)
	load("res://player/new_rides.gd").box(stage,Vector3(20,.10,20),Vector3(0,-.05,0),Color("777f73"),"Floor")
	var camera := Camera3D.new()
	stage.add_child(camera)
	camera.current=true
	camera.fov=42
	var pl=load("res://player/player.gd")
	for mode in ["longboard","bmx"]:
		for build in ["male","female"]:
			var p=pl.new()
			p.coop_index=1
			p.mode=mode
			p.appearance=pl.normalize({"build":build,"outfit":"casual"})
			stage.add_child(p)
			p.set_physics_process(false)
			p.set_process(false)
			for clip in ["coast","drive"]:
				p.rider_anim.play("ride/"+clip)
				for phase in [0.0,.25,.5,.75]:
					p.rider_anim.seek(phase*p.rider_anim.current_animation_length,true)
					p.rider_anim.pause()
					p.rider_skel.force_update_all_bone_transforms()
					pl.NEW_RIDES.animate(p.visual,0,0,phase if clip=="drive" else 0)
					camera.position=Vector3(3,2.1,-3.8)
					camera.look_at(Vector3(0,.9,0))
					for i in 3: await process_frame
					if render:
						await RenderingServer.frame_post_draw
						root.get_viewport().get_texture().get_image().save_png(out_dir.path_join("%s_%s_%s_%d.png"%[mode,build,clip,int(phase*100)]))
					print("B53RIDES shot ",mode," ",build," ",clip," ",phase)
			p.free()
	print("B53RIDES RENDER DONE")
	quit(0)
