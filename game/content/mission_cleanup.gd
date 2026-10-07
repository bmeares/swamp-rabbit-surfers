extends RefCounted
# Litter belongs to the current quest step; removing it never creates a global
# collectible or replays rewards. Reloading reconstructs only uncollected pieces.
var owner: Node
var scene: Node3D
var bag: MeshInstance3D
var key := ""
var support_seconds := 0.0
var pieces: Array[Node3D] = []

func _init(world: Node): owner = world

# b39 CAST: a step with "litter_base" bags base x DIFF.target_mult pieces (Easy 1, Medium 1.2, Hard 1.4; capped by the
# authored list, which is ordered so every tier uses its first N). Steps without it (Cleanville) bag the whole list.
const DIFF := preload("res://content/difficulty.gd")
func count(sp: Dictionary) -> int:
	var n: int = sp.get("litter", []).size()
	if not sp.has("litter_base"): return n
	return clampi(int(round(float(sp.litter_base) * DIFF.target_mult(owner.main))), 1, n)

func active_id() -> String:
	for id in owner.state().quests:
		if owner.main.content.data.quests.has(id) and owner.main.content.step(id).get("activity", "") == "cleanup": return id
	return "q_world_cleanville" if owner.state().quests.has("q_world_cleanville") else ""

func target(id: String) -> Vector3:
	var sp: Dictionary = owner.main.content.step(id)
	var index := int(owner.state().quests[id].get("cleanup_count", 0))
	var at: Vector3 = owner._place(sp.place)
	if index >= count(sp): return at
	return owner.main.ground(Vector2(at.x + float(sp.litter[index][0]), at.z + float(sp.litter[index][1])))

func status(id: String) -> String:
	var sp: Dictionary = owner.main.content.step(id)
	var n := int(owner.state().quests[id].get("cleanup_count", 0))
	return "%s · %d/%d pieces bagged. Follow the litter marker; %s beside the next piece to pick it up." % [sp.label, n, count(sp), owner.BRIEFING.action("use")]

func use(id: String):
	var player = owner.main.me()
	var sp: Dictionary = owner.main.content.step(id)
	if not player or player.mode != "walk": return
	var at := target(id)
	if player.global_position.distance_to(at) > 3.5:
		owner.main.msg = "Move beside the marked litter, then " + owner.BRIEFING.action("use") + " to bag it."
		return
	var qs: Dictionary = owner.state().quests[id]
	qs.cleanup_count = int(qs.get("cleanup_count", 0)) + 1
	owner._play_tone(660.0)
	var spark := MeshInstance3D.new()
	var orb := SphereMesh.new()
	orb.radius = 0.12
	orb.height = 0.24
	spark.mesh = orb
	owner.main.add_child(spark)
	spark.global_position = at + Vector3(0, 0.3, 0)
	var tween = owner.create_tween()
	tween.tween_property(spark, "global_position", at + Vector3(0, 1.4, 0), 0.35)
	tween.tween_callback(spark.queue_free)
	if int(qs.cleanup_count) >= count(sp):
		owner.state().get_or_add("cleanville_stops", {})[sp.place] = true
		qs.erase("cleanup_count")
		owner.main.content.advance(id)
		owner.main.msg = "Bag tied! This stop is clean. " + owner.main.msg
	else: owner.main.content.commit("Picked up and bagged · %d/%d. Thank you for leaving the path cleaner." % [qs.cleanup_count, count(sp)])
	key = ""
	sync()

func clear():
	if is_instance_valid(scene): scene.queue_free()
	if is_instance_valid(bag): bag.queue_free()
	scene = null
	bag = null
	pieces.clear()
	key = ""

func sync(dt := 0.0):
	var id := active_id()
	var player = owner.main.me()
	if id.is_empty() or not player:
		if not key.is_empty(): clear()
		return
	var sp: Dictionary = owner.main.content.step(id)
	if sp.get("activity", "") != "cleanup":
		if key != "return_bags":
			clear()
			key = "return_bags"
			_make_bag(player)
		return
	var base: Vector3 = owner._place(sp.place)
	if Vector2(player.global_position.x - base.x, player.global_position.z - base.z).length() > 80.0:
		if not key.is_empty(): clear()
		return
	support_seconds += dt
	var refresh := support_seconds >= 1.0
	if refresh: support_seconds = 0.0
	var qs: Dictionary = owner.state().quests[id]
	var next_key := "%s:%d:%d" % [id, int(qs.step), int(qs.get("cleanup_count", 0))]
	if next_key == key:
		if refresh: _refresh_support(sp, qs, base)
		return
	clear()
	key = next_key
	scene = Node3D.new()
	scene.name = "CleanvilleLitter"
	owner.main.add_child(scene)
	for i in range(int(qs.get("cleanup_count", 0)), count(sp)):
		var mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.48, 0.025, 0.34)
		if i % 2 == 0: mesh.mesh = box
		else:
			var can := CylinderMesh.new()
			can.top_radius = 0.10
			can.bottom_radius = 0.10
			can.height = 0.24
			mesh.mesh = can
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color("efc77d") if i % 2 == 0 else Color("80c7e5")
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mesh.material_override = mat
		scene.add_child(mesh)
		mesh.global_position = _piece_position(sp, i, base)
		mesh.rotation.y = float(i) * 0.8
		pieces.append(mesh)
	_make_bag(player)

func _piece_position(sp: Dictionary, index: int, base: Vector3) -> Vector3:
	return owner.main.ground(Vector2(base.x + float(sp.litter[index][0]), base.z + float(sp.litter[index][1]))) + Vector3.UP * (0.013 if index % 2 == 0 else 0.12)

func _refresh_support(sp: Dictionary, qs: Dictionary, base: Vector3):
	for offset in pieces.size():
		if is_instance_valid(pieces[offset]): pieces[offset].global_position = _piece_position(sp, int(qs.get("cleanup_count", 0)) + offset, base)

func _make_bag(player: Node3D):
	bag = MeshInstance3D.new()
	var sack := SphereMesh.new()
	sack.radius = 0.22
	sack.height = 0.52
	bag.mesh = sack
	var bag_mat := StandardMaterial3D.new()
	bag_mat.albedo_color = Color("426e51")
	bag.material_override = bag_mat
	player.add_child(bag)
	bag.position = Vector3(0.42, 0.64, 0.08)
	var knot := MeshInstance3D.new()
	var tie := CylinderMesh.new()
	tie.top_radius = 0.035
	tie.bottom_radius = 0.07
	tie.height = 0.10
	knot.mesh = tie
	knot.material_override = bag_mat
	bag.add_child(knot)
	knot.position.y = 0.28
