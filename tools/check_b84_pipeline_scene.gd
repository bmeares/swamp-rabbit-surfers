extends SceneTree
const WARM = preload("res://world/pipeline_warmup.gd")
class PrivateRound extends Node3D:
	var preparing := true
	var elapsed := 0.0
	var countdown := 5.0
	var held_ticks := 0
	func _physics_process(dt):
		if preparing: held_ticks += 1; return
		elapsed += dt; countdown -= dt
var failures := 0
var checks := 0
var scene: Node3D
var previous: Camera3D
var origin: Transform3D
var source: MeshInstance3D
var observed: Array = []
var timing: Array = []
func _initialize(): call_deferred("run")
func check(ok: bool, label: String):
	checks += 1
	if not ok: failures += 1
	print("PARTY_SCENE_WARMUP %s %s" % ["PASS" if ok else "FAIL",label])
func mesh(parent: Node3D) -> MeshInstance3D:
	var item := MeshInstance3D.new(); item.mesh = BoxMesh.new(); item.position.z = -5; parent.add_child(item); return item
func frame():
	var current := root.get_camera_3d()
	var holder := scene.get_node_or_null("PipelineWarmupCam/PipelineWarmup")
	observed.append({"camera":current,"basis":current.global_basis if is_instance_valid(current) else Basis.IDENTITY,
		"source_visible":source.visible,"samples":holder.get_child_count() if is_instance_valid(holder) else 0,
		"disabled":root.disable_3d})
func native_run(module, label: String):
	observed.clear(); RenderingServer.frame_post_draw.connect(frame)
	var began := Time.get_ticks_usec()
	await module.run(self,scene,false)
	var ms := (Time.get_ticks_usec()-began)/1000.0
	RenderingServer.frame_post_draw.disconnect(frame)
	timing.append({"case":label,"ms":ms,"frames":observed.size()})
	return ms
func run():
	scene = Node3D.new(); scene.name = "Fixture"; root.add_child(scene)
	previous = Camera3D.new(); scene.add_child(previous); previous.position = Vector3(0,2,6)
	previous.rotation.x = -.15; previous.fov = 63; previous.far = 480; previous.near = .075
	previous.environment = Environment.new(); previous.environment.background_mode = Environment.BG_COLOR
	previous.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; previous.environment.ambient_light_color = Color.WHITE
	if DisplayServer.get_name() != "headless" and RenderingServer.get_current_rendering_method() == "forward_plus": previous.environment.ssao_enabled = true
	previous.environment.glow_enabled = true
	previous.attributes = CameraAttributesPractical.new(); previous.make_current(); origin = previous.global_transform
	root.msaa_3d = Viewport.MSAA_4X; root.scaling_3d_scale = 1.0
	var quality := [previous.environment,previous.attributes,root.msaa_3d,root.scaling_3d_scale,previous.fov,previous.far,previous.near,previous.cull_mask]
	var sun := DirectionalLight3D.new(); sun.shadow_enabled = true; scene.add_child(sun)
	source = mesh(scene)
	var instanced := MultiMeshInstance3D.new(); instanced.multimesh = MultiMesh.new(); instanced.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	instanced.multimesh.mesh = SphereMesh.new(); instanced.multimesh.instance_count = 1; instanced.multimesh.set_instance_transform(0,Transform3D(Basis.IDENTITY,Vector3(2,0,-6))); scene.add_child(instanced)
	var party := PrivateRound.new(); party.name = "Party"; scene.add_child(party)
	var course := Node3D.new(); course.name = "PartyCourse"; course.visible = false; party.add_child(course)
	var tag := Label3D.new(); tag.text = "Future GOAL effect"; tag.modulate.a = 0; tag.outline_modulate.a = 0; tag.visibility_range_end = 14; course.add_child(tag)
	var sprite := Sprite3D.new(); sprite.texture = load("res://icon.png"); course.add_child(sprite)
	var gpu := GPUParticles3D.new(); gpu.amount = 12; gpu.amount_ratio = 0; gpu.emitting = false; gpu.process_material = ParticleProcessMaterial.new(); gpu.draw_pass_1 = QuadMesh.new(); course.add_child(gpu)
	var cpu := CPUParticles3D.new(); cpu.amount = 12; cpu.emitting = false; cpu.mesh = QuadMesh.new(); course.add_child(cpu)
	var scope := {"camera":previous,"event":course,"radius":160.0}
	var effects: Array = WARM._collect(scene,self,scope,true)
	check(effects.size()==4 and effects.all(func(record):return record[0] in ["label","sprite","particles"]),"effects preparation retains hidden text, sprite and both particle passes")
	check(int(WARM.stats.mi)==0 and int(WARM.stats.mm)==0,"effects collection does not construct detached mesh or MultiMesh variants")
	check(source.visible and instanced.visible and not course.visible,"effects collection preserves all real scene visibility")
	var source_mesh := source.mesh; var source_multimesh := instanced.multimesh
	var actor := Node3D.new(); actor.set_physics_process(false); scene.add_child(actor)
	if DisplayServer.get_name() != "headless" and RenderingServer.get_current_rendering_method() != "gl_compatibility":
		root.disable_3d = true
		await native_run(WARM,"actual-scene-cold")
		check(observed.size()==9,"Party preparation completes exactly eight real views and one handoff without a quiet timer")
		for heading in mini(8,observed.size()):
			check(observed[heading].basis.is_equal_approx(Basis(Vector3.UP,heading*TAU/8.0)*origin.basis),"real view%d covers its45degree heading with the actual projection" % heading)
		check(observed.slice(0,mini(8,observed.size())).all(func(row):return row.source_visible and row.samples>=4 and not row.disabled),"every360degree view renders actual geometry and all four active FX copies")
		check(observed.size()==9 and observed.back().camera==previous and root.get_camera_3d()==previous,"last completed view is the original player camera")
		check(party.held_ticks>0 and party.preparing and party.elapsed==0 and party.countdown==5 and not actor.is_physics_processing(),"graphics preparation preserves private round clock, countdown and held rider callbacks")
		check(source.mesh==source_mesh and instanced.multimesh==source_multimesh and source.visible and instanced.visible,"real geometry identities and visibility are never replaced or hidden")
		check(not course.visible and tag.modulate.a==0 and tag.outline_modulate.a==0 and tag.visibility_range_end==14 and not gpu.emitting and gpu.amount_ratio==0 and not cpu.emitting,"hidden live FX, fades and emission states remain untouched")
		check(quality==[previous.environment,previous.attributes,root.msaa_3d,root.scaling_3d_scale,previous.fov,previous.far,previous.near,previous.cull_mask] and sun.visible and sun.shadow_enabled and previous.environment.ssao_enabled and previous.environment.glow_enabled,"Ultra features, native scale, lights and real camera quality remain unchanged")
		await process_frame
		check(not scene.has_node("PipelineWarmupCam"),"temporary camera and FX copies are retired after handoff")
		var reference: Script
		for argument in OS.get_cmdline_user_args():
			if argument.begins_with("--reference="): reference = load(argument.trim_prefix("--reference="))
		if reference:
			# First populate the legacy copy variants as well. The following pair
			# compares already-cached warmup overhead in the same renderer/process.
			await native_run(reference,"legacy-prime")
			await process_frame
			var old_ms: float = await native_run(reference,"legacy-cached")
			await process_frame
			var new_ms: float = await native_run(WARM,"actual-scene-cached")
			check(new_ms < old_ms,"cached actual-scene preparation removes legacy batching and quiet-time overhead")
	else: check(true,"native completed-view checks require a graphics renderer")
	print("PARTY_SCENE_TIMING ",JSON.stringify(timing))
	scene.free()
	print("PARTY_SCENE_WARMUP_RESULT checks=",checks," failures=",failures)
	quit(1 if failures else 0)
