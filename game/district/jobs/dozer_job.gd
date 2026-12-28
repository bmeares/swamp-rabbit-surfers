extends "res://district/jobs/job.gd"
# ACT 2b · The bulldozer. You drive it (forward / back to drive, left / right to turn) and shove the torn-up asphalt
# into the dump trucks your friends brought. The lot comes up from its low end so rain keeps draining toward the
# Reedy: the lit zone goes first, then the next one uphill lights. A slab near a truck is pulled in; a truck backs up
# closer if a load is slow coming. Slabs are pooled kinematic props: no physics piles.
const MS := 1.4
const DRIVERS := ["main_st_mike", "mary_mcgowan", "steve_eager"]
var groups: Array = []
var gi := 0
var dozer: Node3D
var blade: Node3D
var pos := Vector2.ZERO
var heading := Vector2(0, -1)
var speed := 0.0
var slabs: Array = []          # [{node, xz, loaded, pushed}]
var truck: Node3D
var truck_xz := Vector2.ZERO
var truck_dir := Vector2(0, 1)
var lit: Node3D
var _since_load := 0.0
var _loop = null
var next_ring: MeshInstance3D   # gold ring under the pile to push next
var bed_ring: MeshInstance3D    # the truck's loading spot

func _init():
	machine = true

func begin():
	saved.merge({"slabs": 0})
	groups = RULES.dozer_groups(district.zones, state.done)
	dozer = KIT.bulldozer(); dozer.scale = Vector3.ONE * MS; root.add_child(dozer)
	blade = dozer.get_node("blade")
	if groups.is_empty(): return
	_start_group(true)
	say("", "Push the slabs into the truck", 4.0)
	_loop = finale.get_node_or_null("/root/Audio").sfx_loop("demo_bulldozer_loop", dozer, -8.0) if finale.get_node_or_null("/root/Audio") and finale.get_node("/root/Audio").has_method("sfx_loop") else null

func _centre() -> Vector2:
	return district.to_world_uv(Vector2(78, 40))

func _group_xz(g: Array) -> Vector2:
	var c := Vector2.ZERO
	for z in g: c += z.xz
	return c / maxf(1.0, g.size())

func _start_group(first := false):
	for s in slabs:
		if is_instance_valid(s.node): s.node.queue_free()
	slabs.clear()
	var g: Array = groups[gi]
	var c := _group_xz(g)
	var to_centre := (_centre() - c).normalized() if _centre().distance_to(c) > 1.0 else Vector2(1, 0)
	# the truck waits at the lot's edge side of the zone; the slabs lie between it and the open middle of the lot, so
	# the dozer always comes at them from inside the site
	truck_xz = _inside(c - to_centre * 10.0)
	truck_dir = ((c + to_centre * 8.0) - truck_xz).normalized()
	if truck == null:
		truck = KIT.dump_truck(); truck.scale = Vector3.ONE * MS; root.add_child(truck)
		PROPS.tag(truck, "", 5.6)
	var label: Label3D = truck.find_children("*", "Label3D", true, false)[0]
	label.text = "%s's truck" % finale.npc_name(DRIVERS[gi % DRIVERS.size()])
	truck.global_position = ground(truck_xz)
	truck.rotation.y = atan2(-truck_dir.x, -truck_dir.y)  # its tipping bed (the rear) faces the zone
	var patches: Array = []
	for z in g:
		for pid in z.patches:
			if not state.done.has(pid): patches.append(district.patch_by_id(str(pid)))
	var n: int = RULES.lv(level, RULES.SLABS_PER_GROUP)
	for i in n:
		var jitter := Vector2(sin(i * 2.3) * 4.0, cos(i * 1.7) * 4.0)
		# the torn-up asphalt lies in a fan on the lit zone, a short shove (about 8 m) short of the truck's magnet
		var fan := truck_dir.rotated((float(i) - float(n - 1) * .5) * .5)
		var xz := _inside(truck_xz + fan * (RULES.MAGNET_R + 10.0 + 4.0 * (i % 2)) + jitter * .3)
		var node: Node3D = PROPS.slab(i); node.scale = Vector3.ONE * 1.25
		add(node, xz, i * 0.9)
		slabs.append({"node": node, "xz": xz, "loaded": false})
	if next_ring == null:
		next_ring = PROPS.ring(3.6); root.add_child(next_ring)
		bed_ring = PROPS.ring(RULES.TRUCK_R * .8); root.add_child(bed_ring)
		var load_tag := Label3D.new(); load_tag.text = "LOAD HERE"; load_tag.position = Vector3.UP * 1.2
		load_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED; load_tag.font_size = 72; load_tag.pixel_size = .012
		load_tag.modulate = PROPS.GOLD; load_tag.outline_size = 14; load_tag.outline_modulate = PROPS.DARK; load_tag.no_depth_test = true
		bed_ring.add_child(load_tag)
	bed_ring.global_position = ground(_bed())
	if lit: lit.queue_free()
	lit = Node3D.new(); lit.name = "lit_zone"; root.add_child(lit)
	for pa in patches:
		var r: Array = pa.rect
		var pts := [uv(Vector2(r[0], r[1])), uv(Vector2(r[2], r[1])), uv(Vector2(r[2], r[3])), uv(Vector2(r[0], r[3]))]
		lit.add_child(PROPS.ribbon(pts, .8, PROPS.GOLD, Callable(district, "gy"), .3, true))
	if first:
		pos = _inside(c + to_centre * 30.0)
		heading = (c - pos).normalized() if c.distance_to(pos) > 1.0 else Vector2(0, -1)
	_since_load = 0.0
	finale.crew_watch(_inside(truck_xz + truck_dir.orthogonal() * 12.0), c)
	if gi > 0: say("", "Now the next zone uphill.", 3.6)

# Keep a point on the lot (a few meters inside the site ring).
func _inside(xz: Vector2) -> Vector2:
	if Geometry2D.is_point_in_polygon(xz, district.ring): return xz
	var c := _centre()
	for k in 20:
		xz = xz.lerp(c, .15)
		if Geometry2D.is_point_in_polygon(xz, district.ring): return xz
	return c

func _bed() -> Vector2:
	return truck_xz + truck_dir * 3.6 * MS

func tick(dt: float):
	if gi >= groups.size():
		done({"slabs": int(saved.slabs), "stars": RULES.dozer_stars(float(saved.seconds), int(saved.slabs))})
		return
	clock(dt)
	_since_load += dt
	var inp := move_input()
	var target_speed := inp.y * (RULES.DOZER_SPEED if inp.y > 0.0 else RULES.DOZER_REVERSE)
	speed = move_toward(speed, target_speed, RULES.DOZER_ACCEL * dt)
	if absf(speed) > .3 or absf(inp.x) > .1:
		heading = heading.rotated(inp.x * RULES.DOZER_TURN * dt * (1.0 if speed >= -0.3 else -1.0)).normalized()
	var next := pos + heading * speed * dt
	if Geometry2D.is_point_in_polygon(next, district.ring): pos = next
	else: speed = 0.0
	dozer.global_position = ground(pos)
	dozer.rotation.y = atan2(heading.x, heading.y)  # the kit's machines face +Z
	blade.rotation.x = -.1 if speed > .5 else 0.0
	var pushing := false
	for s in slabs:
		if s.loaded: continue
		var xz: Vector2 = s.xz
		if speed > .2 and RULES.blade_hits(pos, heading, xz):
			xz = RULES.on_blade(pos, heading, xz); pushing = true
		var to_bed := _bed() - xz
		if to_bed.length() < RULES.MAGNET_R:
			xz += to_bed.normalized() * minf(to_bed.length(), RULES.MAGNET_PULL * dt)
		xz = _inside(xz)
		var moved: float = xz.distance_to(s.xz)
		s.xz = xz
		s.node.global_position = ground(xz)
		if moved > .01: s.node.rotate_y(moved * .35)  # the pile churns and tumbles ahead of the blade
		if xz.distance_to(_bed()) < RULES.TRUCK_R: _load(s)
	if pushing and Engine.get_physics_frames() % 40 == 0: dust(ground(pos + heading * RULES.BLADE_AHEAD * MS), 14, 2.0)
	if _since_load > RULES.TRUCK_HELP_S: _truck_helps()
	view(dozer.global_position + Vector3.UP * 2.0, atan2(-heading.x, -heading.y) + 0.25, 24.0, 34.0, dt)
	var nxt: Array = slabs.filter(func(s): return not s.loaded)
	if next_ring:
		next_ring.visible = not nxt.is_empty()
		if not nxt.is_empty(): next_ring.global_position = ground(nxt[0].xz) + Vector3.UP * .1
	if truck and bed_ring:      # "LOAD HERE" comes along when the truck backs up closer
		bed_ring.global_position = ground(Vector2(truck.global_position.x, truck.global_position.z) + _bed() - truck_xz)
	if slabs.all(func(s): return s.loaded): _finish_group()

func _load(s: Dictionary):
	s.loaded = true
	saved.slabs = int(saved.slabs) + 1
	_since_load = 0.0
	var node: Node3D = s.node
	var bed := ground(_bed()) + Vector3.UP * 3.0
	var tw := node.create_tween()
	tw.tween_property(node, "global_position", bed, .45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(node, "scale", node.scale * .55, .45)
	pop(bed + Vector3.UP * 2.0, "CRUNCH!" if int(saved.slabs) % 2 == 0 else "THUNK!", Color("e99a49"), .9)
	sound("demo_debris_crash", bed)
	var b: Node3D = truck.get_node_or_null("bed")
	if b:
		var bt := b.create_tween()
		bt.tween_property(b, "rotation:x", -.18, .15); bt.tween_property(b, "rotation:x", 0.0, .3)
	finale.hud.pulse(PROPS.GOLD)
	var driver: String = DRIVERS[gi % DRIVERS.size()]
	finale.cheer()
	PROPS.pop_text(root, ground(truck_xz) + Vector3.UP * 6.5, "%s: Woo!" % finale.npc_name(driver), PROPS.GOLD, 80, .02, .6)
	commit()

func _truck_helps():
	_since_load = 0.0
	var best := Vector2.INF
	for s in slabs:
		if not s.loaded and (best == Vector2.INF or (s.xz as Vector2).distance_to(truck_xz) < best.distance_to(truck_xz)): best = s.xz
	if best == Vector2.INF: return
	var step := (best - truck_xz).normalized() * minf(RULES.TRUCK_HELP_M, maxf(0.0, best.distance_to(truck_xz) - 10.0))
	if step.length() < .5: return   # it stands as close as it can: nothing to announce
	truck_xz = _inside(truck_xz + step)
	truck.create_tween().tween_property(truck, "global_position", ground(truck_xz), 1.4).set_trans(Tween.TRANS_SINE)
	say(finale.npc_name(DRIVERS[gi % DRIVERS.size()]), "I'll back up closer!", 2.4)
	sound("demo_dump_truck_dump", ground(truck_xz), -6.0)

func _finish_group():
	var g: Array = groups[gi]
	for z in g:
		state.done[z.id] = true
		for pid in z.patches:
			state.done[pid] = true
			var old := view_item(str(pid))
			if old: old.queue_free()
			var pa: Dictionary = district.patch_by_id(str(pid))
			if not pa.is_empty():
				var torn: Node3D = district.view._patch(pa, true)
				district.view.add_child(torn); district.view.items[str(pid)] = torn
	commit()
	pop(ground(truck_xz) + Vector3.UP * 7.0, "ZONE CLEAR!", PROPS.GREEN, 1.3)
	sound("quest_complete", null, -6.0)
	var leaving := truck
	truck = null
	var out := truck_xz + (truck_xz - _centre()).normalized() * 60.0
	var tw := leaving.create_tween()
	tw.tween_interval(.4)
	tw.tween_property(leaving, "global_position", ground(out), 2.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_callback(leaving.queue_free)
	gi += 1
	if gi < groups.size(): _start_group()

func end():
	var a := finale.get_node_or_null("/root/Audio")
	if _loop != null and is_instance_valid(_loop) and a and a.has_method("sfx_stop"): a.sfx_stop(_loop, .5)

func marks() -> Array:
	return [mark(_bed(), "Dump truck", "Push the asphalt here")] if truck else []

func instruction() -> String:
	return "Push the asphalt into the trucks"

func readout() -> String:
	var left := 0
	for s in slabs: left += int(not s.loaded)
	return "Zone %d of %d · %d slab%s left" % [mini(gi + 1, groups.size()), groups.size(), left, "" if left == 1 else "s"]
