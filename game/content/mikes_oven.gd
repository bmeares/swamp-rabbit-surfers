extends RefCounted
## The first delivery and the return to Belladina's. A player can arrive
## from either direction, even right on Mike's spot. Keep the scene facing
## the actual storefront and leave space for the bike on the other side.
const MIKE := "main_st_mike"
const FRAME := preload("res://content/framing.gd")
var front: Vector3
var side: Vector3
var mode := ""
var _rider: Node3D
var _hands := preload("res://content/handwork/body.gd").new()

# The sidewalk can sit slightly above the terrain after its tile streams in.
func _feet(content: Node, here: Vector3) -> Vector3:
	var at: Vector3 = content.main.ground(Vector2(here.x,here.z))
	var on_walk: Vector3 = content._footing(at)
	return on_walk if on_walk.is_finite() and absf(on_walk.y-at.y) < .32 else at

func arrange(cs: Node, p: Node3D) -> bool:
	var c: Node = cs.main.content
	if not c or not cs.npc_rows.has(MIKE): return false
	var site: Dictionary = c.story_places.get("mikes_pizza", {})
	var toward: Array = site.get("face_xz", [])
	var at = c.place("story:mikes_pizza")
	if toward.size() != 2 or not at is Vector3 or p.global_position.distance_to(at) > 6.: return false
	front = Vector3(toward[0]-at.x,0,toward[1]-at.z).normalized()
	if front.is_zero_approx(): return false
	var stand := Vector3.INF
	var park := Vector3.INF
	for sign_x in [1., -1.]:
		side = front.cross(Vector3.UP) * sign_x
		var near: Vector3 = at + side*1.45 + front*.70
		var far: Vector3 = at - side*1.48 + front*.26
		if not cs._slot_ok(near,p) or not cs._slot_ok(far,p): continue
		stand = _feet(c,near)
		park = _feet(c,far)
		break
	if not stand.is_finite() or not park.is_finite(): return false
	# As with the opening scene, keep the resident (and his closed box)
	# out of the shot while the talking model and the open box are on screen.
	cs._hide_resident(MIKE,c.npcs.get(MIKE))
	var mike: Node3D = cs._stand_in(MIKE)
	mike.global_position = _feet(c,at)
	cs.actors[MIKE] = mike
	_rider = p
	mode = p.mode
	if mode != "walk": p.mode = "walk"
	p.hold_clip = ""
	if p.cam:
		p.cam.global_position += stand - p.global_position
		p._cam_fresh = true
	p.global_position = stand
	cs._face(p,mike.global_position)
	p.reset_physics_interpolation()
	cs._keep_clear(true)
	if cs.playing == "meet:q_mike_pizza":
		var bike := preload("res://content/pizza_prop.gd").parked_bike(true)
		cs.main.add_child(bike)
		cs._temp.append(bike)
		bike.global_position = park
		bike.rotation.y = atan2(side.x,side.z)
		cs._bike = bike
	# A little light bounced off the sidewalk keeps faces legible even in
	# the shadow of the awning. It disappears with the rest of the scene.
	var fill := OmniLight3D.new()
	fill.light_color = Color("ffe6ca")
	fill.light_energy = .80
	fill.omni_range = 4.4
	cs.main.add_child(fill)
	fill.global_position = mike.global_position + front*1.72 + side*.44 + Vector3.UP*2.04
	cs._temp.append(fill)
	return true

func close(p: Node3D):
	_hands.release()
	if is_instance_valid(_rider) and p == _rider and p.mode == "walk" and mode != "walk":
		p.mode = mode

# The wave uses his right arm. Let him hold the tomato and then the little
# golden rabbit in his left palm, including while the talk animation plays.
func hold(actor: Node3D, prop: Node3D, ear: bool):
	if not is_instance_valid(prop):
		_hands.rest()
		return
	if not _hands.attached():
		var rigs := actor.find_children("*","Skeleton3D",true,false)
		if rigs.is_empty() or rigs[0].find_bone("hand.L") < 0: return
		_hands.attach(rigs[0])
		_hands.pace = 11.
	prop.position = Vector3(.22,1.16 if ear else 1.14,-.39)
	_hands.reach("L",prop.global_position-Vector3.UP*(.075 if ear else .055),-actor.global_basis.z)

func shot(actor: Node3D, p: Node3D, i: int, wide: bool, aspect: float) -> Transform3D:
	var at := actor.global_position
	var head := at + Vector3.UP*1.65
	var space := p.get_world_3d().direct_space_state
	var exclude := [p.get_rid()]
	var covered := FRAME.covered(space,head-Vector3.UP*1.3,exclude)
	# First show the whole bike. Lean in a little towards the open pizza
	# on the next line. On the return trip follow Mike and the gift.
	var portrait := aspect < .92
	var dist := maxf(3.95 if i == 0 else 3.50,3.85/aspect) if wide else maxf(2.63,2.44/aspect)
	var target := at + Vector3.UP * (1.12 if wide else 1.28)
	if not wide: target += side * (.50 if i % 2 == 0 or portrait else .12)
	if portrait: target.y -= dist*.095
	var shoulder := .70 if i % 2 == 0 else 1.19
	for offset in [shoulder,.10,-.72,1.75]:
		var from: Vector3 = at + front*dist + side*offset + Vector3.UP*(1.60 if i == 0 else 1.83)
		var xf := Transform3D(Basis.IDENTITY,from).looking_at(target)
		if FRAME.check(space,xf,50.,aspect,head,exclude,covered).ok: return xf
	return FRAME.best(space,head,at+front*dist+Vector3.UP*1.65,front,exclude,50.,aspect,dist)
