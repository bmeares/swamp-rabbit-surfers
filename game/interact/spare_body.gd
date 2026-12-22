extends RefCounted
# A rider's body, taken off whole and put on again later: rig, clothes, bicycle, lamps. To build one takes a Steam Deck about ten
# milliseconds, and going for a swim needed three of them (she on foot, the bicycle at the bank, she on the bicycle again). So
# the body she arrives in waits at the bank, with nobody on it, and she takes it back as it was.
const PARTS := [&"visual", &"rider_anim", &"rider_anim_lod1", &"rider_skel", &"rider_lod1", &"veh_skel", &"veh_skel1", &"_veh_bones", &"_gear_lamps"]
const LISTS := [&"_veh_bones", &"_gear_lamps"]

# She changes to `mode`. The body she wears goes into `spares` under the mode it was for; one that lies there for the new mode,
# and still shows her as she looks now, is put on instead of being built.
static func change(p: Node3D, mode: String, spares: Dictionary):
	if p.mode == mode: return
	var old: String = p.mode
	drop(spares, old)
	if is_instance_valid(p.visual): spares[old] = _take_off(p)
	if spares.has(mode):
		if spares[mode].look == p.appearance and is_instance_valid(spares[mode].visual):
			p.set_meta(&"put_on", spares[mode])
			spares.erase(mode)
		else: drop(spares, mode)
	p.mode = mode
	p.remove_meta(&"put_on")

static func _take_off(p: Node3D) -> Dictionary:
	p.stop_trick()
	var body := {"look": p.appearance}
	for part: StringName in PARTS:
		body[part] = p.get(part)
		p.set(part, [] if part in LISTS else null)
	for skeleton: Skeleton3D in body.visual.find_children("*", "Skeleton3D", true, false):
		var grips := skeleton.get_node_or_null("RideControls")   # ride_contact.gd gives every body it meets its own
		if grips: grips.free()
	p.remove_child(body.visual)
	return body

# player.gd asks this before it builds a body.
static func put_on(p: Node3D) -> bool:
	var body: Dictionary = p.get_meta(&"put_on", {})
	if body.is_empty(): return false
	for part: StringName in PARTS: p.set(part, body[part])
	alone(body, false)
	p.visual.transform = Transform3D.IDENTITY
	p.add_child(p.visual)
	p._keep_local_detail()
	p.show_bread_bag(p._loaves)
	p._update_cycle_lights()
	var contact := p.get_node_or_null("RideContact")
	if contact: contact.sync()
	return true

# The wheels alone, with nobody on them (`on`), or everything again.
static func alone(body: Dictionary, on: bool):
	var visual: Node3D = body.visual
	visual.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT
	var rig: Node3D = body.rider_skel
	while rig and rig.get_parent() != visual: rig = rig.get_parent()
	for figure: Node3D in [rig, body.rider_lod1]:
		if figure: figure.visible = not on
	if on:
		visual.visible = true
		visual.transform = Transform3D.IDENTITY
		for wheels: Skeleton3D in [body.veh_skel, body.veh_skel1]:
			if wheels: wheels.reset_bone_poses()

static func drop(spares: Dictionary, mode: String):
	if spares.has(mode) and is_instance_valid(spares[mode].visual): spares[mode].visual.free()
	spares.erase(mode)
