extends SceneTree
## tools/run_check.sh check_seated_wardrobe
## Skin the actual rider outfits after Godot runs the bench pose. Measure both
## shoes and the cloth over the boards independently of the pelvis position.
const BENCH = preload("res://player/seated_pose.gd")
const PATIO = preload("res://world/coffee_patio.gd")
const LOGAN = preload("res://world/logan_park.gd")
# name, marker, wood, floor, reach of the slats towards the knees (metres)
const SEATS := [
	["picnic",.49,.49,0.,.135], ["bench",.53,.52,0.,.33], [PATIO.NAME,.59,.49,.12,.135],
	[LOGAN.NAME,.557,.557,.052,.17], ["reading",.563,.5455,0.,.23], ["bistro",.513,.4885,0.,.22],
]
var failures := 0
var samples := 0
var lowest := INF
var highest := -INF
var shoe_error := 0.
var pose := BENCH.new()
var rider: CharacterBody3D

class City extends Node:
	var content := {"seat_name":"bench","seat_kind":"bench"}
	func ground(xz: Vector2, _under: bool, _lift: bool, _near_y: float) -> Vector3:
		return Vector3(xz.x,0.,xz.y)

func _initialize(): run.call_deferred()

func check(ok: bool, label: String):
	if not ok:
		failures += 1
		print("SEATED FAIL ",label)

func sample(sk: Skeleton3D, poses: Dictionary):
	for i in sk.get_bone_count(): poses[sk.get_bone_name(i)] = sk.get_bone_global_pose(i)

func measure(layer: MeshInstance3D, poses: Dictionary, seat: Array, label: String):
	check(poses.has("hips"),label+" missing final skeleton")
	if not poses.has("hips"): return
	var skin := layer.skin
	var transforms: Array[Transform3D] = []
	var lap: Array[bool] = []
	for i in skin.get_bind_count():
		var bone := skin.get_bind_name(i)
		transforms.append(poses[bone] * skin.get_bind_pose(i))
		lap.append(bone in ["hips","thigh.L","thigh.R"])
	var arr := layer.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var b: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var w: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var soles := [INF,INF]
	var gap := INF
	var clearance := INF
	var world := layer.global_transform
	for i in v.size():
		var at := Vector3.ZERO
		for j in range(4*i,4*i+4):
			if w[j] > 0.: at += (transforms[b[j]] * v[i]) * w[j]
		at = world * at
		if v[i].y < .05:
			var side := int(at.x < 0.)
			soles[side] = minf(soles[side],at.y - seat[3])
		# A long edge can cross a board even when neither end is over it.
		if lap[b[4*i]]: clearance = minf(clearance,at.y - seat[2])
		if at.z >= -seat[4] and at.z <= .2 and at.y > seat[2] - .08:
			gap = minf(gap,at.y - seat[2])
	var error := maxf(absf(soles[0]),absf(soles[1]))
	if "--list" in OS.get_cmdline_user_args(): print(label," gap=",gap," soles=",soles)
	check(clearance >= -.001,label+" low hip or thigh panel "+str(clearance))
	check(gap >= -.001 and gap < .015,label+" garment/wood gap "+str(gap))
	check(error < .003,label+" soles "+str(soles))
	lowest = minf(lowest,gap)
	highest = maxf(highest,gap)
	shoe_error = maxf(shoe_error,error)
	samples += 1

func sit(city: City, seat: Array, clip: String):
	city.content.seat_name = seat[0]
	rider.position = Vector3.UP * (seat[1] - rider.SEAT_HIP)
	var start := rider.transform
	rider.visual.position.y = .025  # trail lift carried into the seat
	var before: Vector3 = rider.visual.position
	rider.parked = true
	if clip == "home/cup": rider.rider_anim_lod1.play("idle",0.)
	rider.hold_clip = clip
	rider._animate(.05)
	var rigs := [rider.rider_skel,rider.rider_lod1.find_children("*","Skeleton3D",true,false)[0]]
	var layers := []
	var originals := []
	var frames := [{},{}]
	for i in 2:
		var layer: MeshInstance3D = rigs[i].find_child("outfit_"+rider.outfit,true,false)
		layers.append(layer)
		originals.append(layer.mesh)
		rigs[i].skeleton_updated.connect(sample.bind(rigs[i],frames[i]))
	pose.sync(rider,city)
	for anim: AnimationPlayer in [rider.rider_anim,rider.rider_anim_lod1]:
		anim.advance(.3)
		anim.seek(anim.current_animation_length*.6,true)
		anim.pause()
	for i in 2: await process_frame
	check(start == rider.transform,"pose moved the player")
	for i in 2:
		var label := "%s %s %s %s LOD%d" % [seat[0],rider.appearance.build,rider.outfit,clip,i]
		measure(layers[i],frames[i],seat,label)
		if seat[0] == "shelter" and frames[i].has("hand.L"):
			var hand: Vector3 = layers[i].global_transform * frames[i]["hand.L"].origin
			if clip == "sit":
				check(hand.y > .94 and hand.y < 1. and hand.z < -.375,label+" resting on the table "+str(hand))
			elif i == 0:
				check(hand.y > 1.1,label+" free to sip "+str(hand))
		rigs[i].skeleton_updated.disconnect(sample.bind(rigs[i],frames[i]))
	rider.parked = false
	rider.hold_clip = ""
	pose.sync(rider,city)
	check(rider.visual.position == before,"standing restores the visual offset")
	for i in 2:
		check(layers[i].mesh == originals[i] and not rigs[i].has_node("BenchPose"),"standing restores the outfit and rig")

func shelter(city: City):
	# A raised slab over the ground and a table facing the rider.
	var furniture := StaticBody3D.new()
	for box in [[Vector3(0.,.06,0.),Vector3(3.,.12,3.)],[Vector3(0.,.85,-.72),Vector3(2.,.08,.8)]]:
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.position = box[0]
		shape.shape.size = box[1]
		furniture.add_child(shape)
	root.add_child(furniture)
	for i in 2: await physics_frame
	rider.appearance = {"build":"female","outfit":"sundress","hair":"bob","face":"oval"}
	for clip in ["sit","home/cup"]: await sit(city,["shelter",.59,.5925,.12,.165],clip)
	furniture.free()

func run():
	for node in root.get_children(): node.process_mode = Node.PROCESS_MODE_DISABLED
	var city := City.new()
	var player = load("res://player/player.gd")
	rider = player.new()
	rider.name = "1"
	root.add_child(rider)
	rider.set_physics_process(false)
	rider.set_process(false)
	for build in ["female","male"]:
		for outfit in player.ids("outfits"):
			rider.appearance = {"build":build,"outfit":outfit,"hair":"bob","face":"oval"}
			for seat in SEATS: await sit(city,seat,"sit")
			if outfit == "sundress": await sit(city,SEATS[0],"home/cup")
	await shelter(city)
	rider.rider_anim.play("idle",0.)
	rider.rider_anim.advance(.3)
	pose.sync(rider,city)
	var sk: Skeleton3D = rider.rider_skel
	check(sk.get_bone_global_pose(sk.find_bone("hips")).origin.y > .9,"standing idle")
	rider.mode = "bike"
	rider._animate(.05)
	pose.sync(rider,city)
	check(rider.rider_anim.assigned_animation == "coast" and not rider.rider_skel.has_node("BenchPose"),"free to ride")
	rider.free()
	city.free()
	print("SEATED %d samples, cloth %.2f to %.2f mm above boards, worst shoe error %.3f mm, %d failures" % [
		samples,lowest*1000.,highest*1000.,shoe_error*1000.,failures])
	quit(int(failures > 0 or samples == 0))
