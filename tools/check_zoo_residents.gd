# Godot --headless --path game -s ../tools/check_zoo_residents.gd
# Exercise the imported skin, looping clip, exhibits and journal roots on a slope.
extends SceneTree

class Hillside extends Node3D:
	var players: Node3D
	func ground(p: Vector2, _under: bool, _lift: bool) -> Vector3:
		return Vector3(p.x, (1148.0 - p.x)*0.07 + (p.y+177)*0.05, p.y)

const SIGNATURES := {
	"aldabra_tortoise":"neck", "american_alligator":"jaw", "giant_anteater":"fan",
	"gibbon":"swing", "lion":"tip", "chilean_flamingo":"neck"
}

var failures := 0

func check(ok: bool, description: String):
	if not ok:
		failures += 1
		push_error(description)

func _initialize():
	run.call_deferred()

func run():
	var host := Hillside.new()
	root.add_child(host)
	var zoo: Node3D = load("res://world/zoo.gd").new()
	zoo.main = host
	host.add_child(zoo)
	zoo.set_process(false)
	zoo.build()
	zoo._check_t = 120.0
	zoo._process_body(0.0)
	for id in SIGNATURES:
		var animal: Node3D = zoo.animals[id]
		var model := animal.get_node_or_null("AnimalMesh")
		var player: AnimationPlayer = animal.get_node_or_null("AnimalMesh/AnimationPlayer")
		check(is_instance_valid(model) and is_instance_valid(player),id+" missing imported animation")
		if not player: continue
		check(player.is_playing() and player.current_animation == "Sunday",id+" paused")
		var clip := player.get_animation("Sunday")
		check(clip.loop_mode == Animation.LOOP_LINEAR,id+" clip does not loop")
		var meshes := model.find_children("*","MeshInstance3D",true,false)
		check(meshes.size() == 1,id+" needs one skinned mesh")
		if meshes.is_empty(): continue
		var mesh: MeshInstance3D = meshes[0]
		var skeleton: Skeleton3D = mesh.get_node_or_null(mesh.skeleton)
		check(mesh.skin != null and is_instance_valid(skeleton),id+" missing skin")
		if not skeleton: continue
		var mat: StandardMaterial3D = mesh.get_active_material(0)
		check(mat and mat.albedo_texture != null,id+" missing coat")
		var bone := skeleton.find_bone(SIGNATURES[id])
		check(bone >= 0,id+" missing signature joint")
		if bone < 0: continue
		var range_rad := 0.0
		player.seek(0.0,true)
		var start := skeleton.get_bone_pose_rotation(bone)
		for i in 33:
			player.seek(clip.length*i/32.0,true)
			var pose := skeleton.get_bone_pose_rotation(bone)
			check(pose.is_finite(),id+" invalid pose")
			range_rad = maxf(range_rad,start.angle_to(pose))
		check(range_rad > 0.05,id+" static signature")
		check(start.angle_to(skeleton.get_bone_pose_rotation(bone)) < 0.002,id+" seam at loop")
		print("RESIDENT %s %s motion %.3f rad" % [id,SIGNATURES[id],range_rad])

	var flock := zoo.get_node("Habitat_lagoon").find_children("LagoonFlamingo*","Node3D",false,false)
	check(flock.size() == 4,"lagoon flock")
	for bird in flock:
		check(bird.is_in_group("zoo_animal") and bird.get_node("AnimalMesh/AnimationPlayer").is_playing(),"flock motion")
	var floor_y: float = zoo.get_node("EktopiaFloor").position.y+0.14
	var bed_y: float = zoo.get_node("EktopiaTerrariumBed").position.y+0.09
	for i in 48:
		zoo._process_body(0.5)
		for id in SIGNATURES:
			var root_node: Node3D = zoo.animals[id]
			var home: Vector3 = root_node.get_meta("home")
			check(home.distance_to(root_node.position) < 1.0,id+" escaped walk")
			if id == "american_alligator" or id == "aldabra_tortoise":
				var height: float = root_node.get_node("AnimalMesh").global_position.y
				var target := floor_y+0.06 if id == "american_alligator" else bed_y
				check(absf(height-target) < 0.001,id+" lost contact")
		for side in [-1,1]:
			var rope: Node3D = zoo.animals.gibbon.get_node("Rope%d" % side)
			var top: Vector3 = zoo.get_node("Habitat_primates/SwingBeam").global_position
			check((rope.global_transform*Vector3(0,0.5,0)).distance_to(top-Vector3.RIGHT*side*1.25)<0.002,"detached rope")
	zoo.clear()
	await process_frame
	check(get_nodes_in_group("zoo_animal").is_empty(),"resident left after unload")
	host.queue_free()
	await process_frame
	print("ZOO_RESIDENTS ", "PASS" if failures == 0 else "FAIL %d" % failures)
	quit(int(failures != 0))
