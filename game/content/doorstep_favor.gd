extends Node
# The tiny favor somebody asks through their door (doorstep.gd), done within a minute and never far away: the newspaper that lies
# in the grass before the house, or a letter that belongs a few doors down. A large bobbing paper or envelope floats over the
# place to go to. One at a time, for everybody on this screen; whoever wanders off lets it go without a word.
const THINGS = preload("res://content/doorstep_things.gd")
const NEAR := 1.5            # m: she takes the paper along, on foot or riding by
const FAR := 170.0           # m: she has forgotten about it
const LETTER := Vector2(16.0, 70.0)    # m to the other door
const OVER := Vector3(0, 3.3, 3.3)         # over the steps of a porch: under its roof nobody would see it
const BIGGER_M := 9.5        # from here on it grows with the distance
const TOLD := {"paper": "The paper is somewhere in the grass out front.", "letter": "The letter goes to the door with the envelope over it."}
var host: Node
var kind := ""               # "paper", "letter", "" for none
var found := {}              # what look_for has come up with: {kind, from, to, at}
var _job := {}               # found, once it is asked
var _have := false
var _t := 0.0
var _signs := {}
var _paper: Node3D

func _ready():
	name = "Favor"
	_paper = THINGS.thing("paper")
	_paper.visible = false
	add_child(_paper)
	for what in ["paper", "letter"]:
		_signs[what] = THINGS.sign_of(what)
		_signs[what].visible = false
		add_child(_signs[what])
	for n: Node3D in [_paper] + _signs.values(): THINGS.seen_until(n, 130.0)
	set_physics_process(false)

# Is there something to ask for at this door? The answer waits in `found`.
func look_for(v: Dictionary) -> bool:
	found = {}
	if kind != "": return false
	var other := _neighbors(v)
	if not other.is_empty() and host._rng.randf() < .5: found = {"kind": "letter", "from": v, "to": other, "at": host.sill_of(other).origin}
	else:
		var at := _in_the_grass(v)
		if at.is_finite(): found = {"kind": "paper", "from": v, "to": v, "at": at}
		elif not other.is_empty(): found = {"kind": "letter", "from": v, "to": other, "at": host.sill_of(other).origin}
	return not found.is_empty()

func _neighbors(v: Dictionary) -> Dictionary:
	var here := Vector2(v.x, v.z)
	var done: Array = host.today().doors
	var best := {}
	var least := LETTER.y
	for dx in range(-4, 5):
		for dz in range(-4, 5):
			for o: Dictionary in host.life.entry_grid.get(Vector2i(floori(here.x / 16.0) + dx, floori(here.y / 16.0) + dz), []):
				if o.kind != "visit" or not o.has("y") or o.id in done: continue
				var d := here.distance_to(Vector2(o.x, o.z))
				if d < LETTER.x or d >= least: continue
				least = d
				best = o
	return best

# Six to eleven metres before the house, on open ground: not on the road, not under a hedge.
func _in_the_grass(v: Dictionary) -> Vector3:
	var main: Node = host.life.main
	var sill: Transform3D = host.sill_of(v)
	var free := PhysicsShapeQueryParameters3D.new()
	free.shape = SphereShape3D.new()
	free.shape.radius = .45
	for i in 9:
		var to: Vector3 = sill * Vector3((2.0 + 2.6 * host._rng.randf()) * (1.0 if host._rng.randf() < .5 else -1.0), 0, host._rng.randf_range(5.6, 10.5))
		var at: Vector3 = main.ground(Vector2(to.x, to.z), false, true, sill.origin.y)
		if not at.is_finite() or absf(at.y - sill.origin.y) > 2.0 or main.get_node("World").in_carriageway(Vector2(at.x, at.z), .4): continue
		free.transform.origin = at + Vector3.UP * .62
		if main.get_world_3d().direct_space_state.intersect_shape(free, 1).is_empty(): return at
	return Vector3.INF

func begin(what: Dictionary, r: Node3D):
	_job = what
	kind = what.kind
	_have = kind == "letter"
	_t = 0.0
	if kind == "paper":
		_paper.global_position = what.at
		_paper.rotation.y = host._rng.randf() * TAU
		_paper.reset_physics_interpolation()
		_paper.visible = true
	_show_sign()
	host.tell(r, TOLD[kind])
	set_physics_process(true)

func _show_sign():
	for what in _signs: _signs[what].visible = what == kind
	if kind == "": return
	_signs[kind].global_position = _sign_at()
	_signs[kind].reset_physics_interpolation()

func _sign_at() -> Vector3:
	if kind == "paper" and not _have: return _job.at + Vector3.UP * 1.25
	return host.sill_of(_job.to) * OVER

func end():
	kind = ""
	_job = {}
	_paper.visible = false
	_show_sign()
	set_physics_process(false)

# "give" / "drop" at the door this is for, "" at any other.
func at_door(v: Dictionary) -> String:
	if kind == "" or not _have or v.id != _job.to.id: return ""
	return "give" if kind == "paper" else "drop"

# The door that has asked stays quiet until it is done.
func asked_at(v: Dictionary) -> bool:
	return kind != "" and v.id == _job.from.id

func _physics_process(dt: float):
	_t += dt
	var main: Node = host.life.main
	var least := INF
	var near: Vector3 = _job.at
	for r: Node3D in [main.me()] + (main.coop.riders() if main.coop else []):
		if not is_instance_valid(r): continue
		if r.global_position.distance_to(_job.at) < least:
			least = r.global_position.distance_to(_job.at)
			near = r.global_position
		if _have or r.global_position.distance_to(_job.at) > NEAR or absf(r.global_position.y - _job.at.y) > 1.6: continue
		_have = true
		_paper.visible = false
		_show_sign()
		host.sound("paper", _job.at)
		r.rumble.give("find")
		host.tell(r, "You have the paper. Back to the door.")
	if least > FAR or main.party_session: end()
	else: _float(near)

# Bobbing, with its front to whoever is nearest.
func _float(to: Vector3):
	var sign_: Node3D = _signs[kind]
	var at := _sign_at()
	var big := clampf(at.distance_to(to) / BIGGER_M, 1.0, 4.0)
	sign_.scale = Vector3.ONE * big
	sign_.rotation.y = atan2(to.x - at.x, to.z - at.z) + .40 * sin(_t * 1.7)
	sign_.global_position = at + Vector3.UP * (.35 * (big - 1.0) + .10 * sin(_t * 2.6))
