# Native Compatibility-renderer review on a real X display (1280x800).
extends SceneTree
class ReviewHost extends Node3D:
	var lm := {}
	var env = null
	var content = null
	var menus = null
	var world_ready := false
	var wj := {}
	func me(): return null
	func ground(xz: Vector2):
		return Vector3(xz.x,get_node("World").ground_y(xz),xz.y)
var out := "res://../build/downtown-polish-20261008/native-final"
var world: Node3D
var camera: Camera3D
func _initialize(): call_deferred("run")
func shot(label: String, eye: Vector3, target: Vector3, events = null):
	camera.position=eye;camera.look_at(target)
	var at:=Vector2(target.x,target.z)
	world.terrain.cam.position=camera.position
	world.terrain.stream(at)
	world.stream([at],-1)
	for frame in 16:
		world.stream([at],30)
		if events:
			events._clock += 1.0/60.0
			events.festival_crowds.fall_for_greenville.material_override.set_shader_parameter("now",events._clock)
			if frame%15==0: events._update_festival_walkers();events._sync_nearby_cast()
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(label+".png"))
	print("NATIVE_REVIEW ",label)
func run():
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	root.size=Vector2i(1280,800)
	for singleton in root.get_children(): singleton.process_mode=Node.PROCESS_MODE_DISABLED
	var host:=ReviewHost.new();host.name="Main";root.add_child(host)
	world=load("res://world/world_builder.gd").new();world.name="World";world.force_quality="Low";host.add_child(world)
	print("NATIVE_WORLD_READY")
	var environment:=WorldEnvironment.new();environment.environment=Environment.new()
	environment.environment.background_mode=Environment.BG_COLOR;environment.environment.background_color=Color("95bad2")
	environment.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;environment.environment.ambient_light_color=Color.WHITE;environment.environment.ambient_light_energy=.7
	root.add_child(environment)
	var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-55,-35,0);sun.light_energy=1.2;root.add_child(sun)
	camera=Camera3D.new();camera.far=2500;camera.fov=65;root.add_child(camera);camera.make_current()
	await shot("church_side",Vector3(290,39,-155),Vector3(410,15,-175))
	await shot("church_longitudinal",Vector3(340,15,28),Vector3(460,18,-320))
	await shot("crosswalk",Vector3(125,41,-456),Vector3(152,28,-462))
	var events=root.get_node("Events");events.set_process(false)
	events.active=["fall_for_greenville"]
	events._set_closures();world._parked_apply()
	events._place("fall_for_greenville");events._batch_props("fall_for_greenville");events._place_festival_crowd("fall_for_greenville")
	var path: PackedVector2Array=events.main_st_path(events.defs.fall_for_greenville.place.main_st)
	var sample: Array=events.path_at(path,events.path_len(path)*.46)
	var at: Vector2=sample[0];var along: Vector2=sample[1];var y: float=world.ground_y(at)
	var target:=Vector3(at.x,y+1.0,at.y)
	await shot("festival_near",target-Vector3(along.x,0,along.y)*14+Vector3(0,2.5,0),target,events)
	await shot("festival_far",target-Vector3(along.x,0,along.y)*95+Vector3(0,20,0),target,events)
	await shot("festival_turn",target+Vector3(along.x,0,along.y)*14+Vector3(0,2.5,0),target,events)
	await shot("festival_return",target-Vector3(along.x,0,along.y)*14+Vector3(0,2.5,0),target,events)
	quit()
