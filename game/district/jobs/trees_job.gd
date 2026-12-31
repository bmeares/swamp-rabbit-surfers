extends "res://district/jobs/job.gd"
# ACT 4b · Plant the trees with Tina's daycare kids. Three children run to tree spots and wave; ride past a waving
# child to plant their tree. Quick plants in a row build a combo. After a handful the kids and Tina plant the rest.
const WRAP_S := 3.2
const KID_ROWS := [
	{"sex": "female", "age_band": "child", "body_type": "average", "outfit_colour": "#E07A5F", "hair": "ponytail"},
	{"sex": "male", "age_band": "child", "body_type": "average", "outfit_colour": "#3D85C6", "hair": "short"},
	{"sex": "female", "age_band": "child", "body_type": "slim", "outfit_colour": "#6AA84F", "hair": "bob"},
]
var trees: Array = []          # site uv of every tree spot
var queue: Array = []          # tree indices still to plant, in the kids' order
var kids: Array = []           # [{node, spot: int (-1 when running), marker}]
var goal := 0
var planted := 0
var combo := 0
var _last_plant := -INF
var _wrap := -1.0
var _pending_kids := 0

func begin():
	saved.merge({"planted": 0, "best_combo": 0})
	for q in district.data.park.trees: trees.append(Vector2(float(q[0]), float(q[1])))
	queue = RULES.tree_order(trees, state.done, Vector2(86, 104))
	goal = mini(int(RULES.lv(level, RULES.TREES_TO_PLANT)) - int(saved.planted), queue.size())
	_pending_kids = RULES.KIDS
	finale.crew_watch(uv(Vector2(84, 100)), uv(Vector2(90, 125)))
	say("Tina", "The kids will show you where. Ride past them to plant!", 4.0)

func _spawn_kid(i: int):
	var row: Dictionary = KID_ROWS[i % KID_ROWS.size()].duplicate()
	row.id = "df_kid_%d" % i
	var node := Node3D.new(); node.name = row.id
	var body: Node3D = finale.content.npc_body(row)
	node.add_child(body)
	var lod = body.get_meta("lod1") if body.has_meta("lod1") else null
	if lod is Node3D: node.add_child(lod); body.remove_meta("lod1")
	root.add_child(node)
	node.global_position = ground(uv(Vector2(86 + i * 2.0, 102)))
	var kid := {"node": node, "spot": -1, "marker": null}
	kids.append(kid)
	_send(kid)

# The kid runs to the next spot in the queue and waves there.
func _send(kid: Dictionary):
	if is_instance_valid(kid.marker): kid.marker.queue_free()
	if kid.get("run"): kid.run.kill()
	kid.spot = -1
	var taken: Array = kids.map(func(k): return k.spot)
	var free: Array = queue.filter(func(i): return i not in taken)
	var next: int = free[0] if not free.is_empty() else -1
	if next < 0 or planted >= goal:
		finale.content._clip(kid.node, "wave")
		return
	var to: Vector2 = uv(trees[next])
	var node: Node3D = kid.node
	var from := Vector2(node.global_position.x, node.global_position.z)
	var d := to - from
	if d.length() > .1: node.rotation.y = atan2(-d.x, -d.y)
	finale.content._clip(node, "walk")
	var secs := clampf(from.distance_to(to) / 5.0, .4, 3.0)
	var tw := node.create_tween()
	kid.run = tw
	var stand := to + d.normalized().orthogonal() * 1.4
	tw.tween_method(func(at: Vector2): node.global_position = ground(at), from, stand, secs)
	tw.tween_callback(func():
		if not is_instance_valid(node): return
		node.rotation.y = atan2(stand.x - to.x, stand.y - to.y)
		finale.content._clip(node, "wave"))
	kid.spot = next
	kid.marker = add(PROPS.tree_spot(), to)

func tick(dt: float):
	clock(dt)
	if _pending_kids > 0:
		_spawn_kid(RULES.KIDS - _pending_kids); _pending_kids -= 1
	if _wrap >= 0.0:
		_wrap -= dt
		if _wrap < 0.0: done({"planted": int(saved.planted), "best_combo": int(saved.best_combo), "stars": RULES.trees_stars(int(saved.best_combo), int(saved.planted))})
		return
	if goal <= 0 or planted >= goal:
		_plant_the_rest()
		return
	var here := rider_xz()
	if not on_ground_ride(): return
	for kid in kids:
		if kid.spot < 0: continue
		if here.distance_to(uv(trees[kid.spot])) < RULES.PLANT_R:
			_plant(kid)
			break

func _plant(kid: Dictionary):
	var i: int = kid.spot
	queue.erase(i)
	_grow_tree(i)
	planted += 1
	saved.planted = int(saved.planted) + 1
	var now := float(saved.seconds)
	combo = combo + 1 if now - _last_plant <= RULES.COMBO_S else 1
	_last_plant = now
	saved.best_combo = maxi(int(saved.best_combo), combo)
	var top := ground(uv(trees[i])) + Vector3.UP * 5.0
	if combo >= 2: pop(top, "COMBO x%d!" % combo, PROPS.GOLD, .9 + combo * .08)
	else: PROPS.pop_text(root, top, "Yay!", PROPS.GREEN)
	sound("leaves_rustle_fall", top, -4.0)
	finale.hud.pulse(PROPS.GREEN)
	commit()
	_send(kid)

func _grow_tree(i: int):
	state.done["tree_%d" % i] = true
	var n: Node3D = district.view.tree_node(i)
	district.view.add_child(n); district.view.items["tree_%d" % i] = n
	n.scale = Vector3.ONE * .05
	n.create_tween().tween_property(n, "scale", Vector3.ONE, 1.0).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)

func _plant_the_rest():
	_wrap = WRAP_S
	for kid in kids:
		if is_instance_valid(kid.marker): kid.marker.queue_free()
		kid.spot = -1
		finale.content._clip(kid.node, "wave")
	var rest := queue.duplicate()
	queue.clear()
	var k := 0
	for i in rest:
		var idx: int = i
		finale.get_tree().create_timer(.12 * k).timeout.connect(func():
			if is_instance_valid(root) and is_instance_valid(district) and is_instance_valid(district.view): _grow_tree(idx))
		state.done["tree_%d" % idx] = true
		k += 1
	commit()
	finale.hud.clear_captions()
	say("Tina", "We'll plant the rest. Look at them go!", 3.0)
	finale.cheer("Trees!")
	sound("playground_kids_distant", null, -4.0)

func end():
	for kid in kids:
		if is_instance_valid(kid.node): kid.node.queue_free()

func marks() -> Array:
	var best: Dictionary = {}
	for kid in kids:
		if kid.spot >= 0 and (best.is_empty() or uv(trees[kid.spot]).distance_to(rider_xz()) < uv(trees[best.spot]).distance_to(rider_xz())): best = kid
	if best.is_empty(): return []
	return [mark(uv(trees[best.spot]), "A waving kid", "Ride past to plant")]

func instruction() -> String:
	return "Plant trees where the kids wave"

func readout() -> String:
	return "Trees %d of %d%s" % [planted, maxi(goal, planted), " · combo x%d" % combo if combo > 1 else ""]
