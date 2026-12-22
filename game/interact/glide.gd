# Paraglider. Launch on foot by jumping at a launch point (Paris Mountain summit, the Honor Tower deck,
# the middle of the Liberty Bridge, or anywhere with 20 m of drop within 30 m), or press G while falling
# more than 6 m. Arcade glide: 9 m/s forward (W faster and sinkier, S brakes), 1.5 m/s sink, A/D bank
# into turns, auto-flare in the last 3 m, land anywhere; touchdown faster than 3 m/s down is a hard
# landing. Lift: summer-afternoon thermals over sun-warmed parks (rising leaf particles) and ridge lift
# where the wind blows up Paris Mountain's slopes. Unlock: save flag/owned `glider` (the plane licence
# chain), always in debug builds. Wing: Codex's vehicles/paraglider.glb (wing_root, brake_L/R, `seat`)
# when imported, else a curved 10 m arc of Swamp Rabbit orange/green quads.
extends Node

const LIBERTY := preload("res://world/liberty.gd")
const FWD := 9.0
const SINK := 1.5
const TURN := 40.0          # deg/s at full bank
const FLARE_H := 3.0
const LAND_VY := 3.0
const LAUNCH_R := 8.0
const DROP_M := 20.0
const DROP_R := 30.0
const FALL_M := 6.0
const THERMAL_R := 40.0
const THERMAL_V := 2.4
const THERMAL_TOP := 450.0  # m above ground
const RIDGE_V := 2.5
const RIDGE_ABS := 330.0    # absolute elevation (m) where Paris Mountain slopes start
const WINGS := ["res://assets/v2/vehicles/paraglider_swamp_rabbit.glb", "res://assets/v2/vehicles/paraglider.glb"]
const SEAT_UP := 0.12       # Codex: rider root at `seat` + 0.12 m, playing `glide`
const LEAN := 0.38          # radians into a full turn, her and the wing alike
const WING_LOD := 60.0      # LOD0 to 60 m, the _lod1 glb beyond
const ORANGE := Color("#C07A45")
const GREEN := Color("#4E7A3A")

var ix: Node
var active := false
var launches := 0
var landings := 0
var hard := 0
var last_vy := 0.0
var t_air := 0.0
var _top := Vector3.INF      # Paris Mountain's summit
var thermals := []          # Vector3 park centres (ground)
var wing: Node3D
var _bank := 0.0
var _fall_top := -INF
var _skel: Skeleton3D
var _thermal_fx := []

func unlocked() -> bool:
	var s: Dictionary = ix.st()
	return OS.is_debug_build() or "glider" in s.get("flags", []) or "glider" in s.get("owned", [])

func bind():
	var w: Node3D = ix.world
	_top = _summit()
	thermals.clear()
	for pk in w.parks_zones:
		if pk.get("class", "") in ["regional", "community"] and pk.get("area_ha", 0.0) > 2.0:
			thermals.append(ix.main.ground(Vector2(pk.c[0], pk.c[1])))
	for fx in _thermal_fx:
		if is_instance_valid(fx): fx.queue_free()
	_thermal_fx.clear()
	for c in thermals:  # drifting leaves spiralling up the column; emitting only in thermal hours
		var fx: GPUParticles3D = ix.particles(Color("#B08A3A"), 30, 12.0, 0.18, Vector3(0.3, THERMAL_V * 0.5, 0.0), 10.0, Vector2(0.5, 1.5), Vector3(THERMAL_R * 0.5, 2.0, THERMAL_R * 0.5))
		fx.visibility_range_end = 800.0
		fx.emitting = false
		w.add_child(fx)
		fx.global_position = c + Vector3.UP * 3.0
		_thermal_fx.append(fx)

# Highest terrain on a 16 m grid over 2 x 2 km around the real summit (34.9425 N, -82.3585 W, approx).
# Coarse 64 m pass followed by 16 m refinement around the highest coarse candidates (~13x fewer samples).
func _summit() -> Vector3:
	var terrain = ix.world.terrain
	var coarse_max := -INF
	var coarse_pts: Array = []
	for gx in range(-60, 61, 4):
		for gz in range(-60, 61, 4):
			var h: float = terrain.height(3895.0 + gx * 16.0, -10731.0 + gz * 16.0)
			if h > coarse_max - 15.0:
				if h > coarse_max:
					coarse_max = h
				coarse_pts.append([h, gx, gz])
	coarse_pts.sort_custom(func(a, b): return a[0] > b[0])
	var best := Vector3(3895, -INF, -10731)
	var checked := {}
	var limit := mini(6, coarse_pts.size())
	for ci in limit:
		var cgx: int = coarse_pts[ci][1]
		var cgz: int = coarse_pts[ci][2]
		for gx in range(maxi(-62, cgx - 3), mini(63, cgx + 4)):
			for gz in range(maxi(-62, cgz - 3), mini(63, cgz + 4)):
				var key := Vector2i(gx, gz)
				if checked.has(key): continue
				checked[key] = true
				var x := 3895.0 + gx * 16.0
				var z := -10731.0 + gz * 16.0
				var h: float = terrain.height(x, z)
				if h > best.y:
					best = Vector3(x, h, z)
	return best

func thermal_hours() -> bool:
	var env = ix.main.env
	return env != null and env.season == "summer" and env.hour >= 12.0 and env.hour <= 17.0

func lift(at: Vector3, agl: float) -> float:
	var up := 0.0
	if thermal_hours() and agl < THERMAL_TOP:
		for c: Vector3 in thermals:
			var d := Vector2(at.x - c.x, at.z - c.z).length()
			if d < THERMAL_R:
				up = maxf(up, THERMAL_V * (1.0 - d / THERMAL_R))
	var t: Node3D = ix.world.terrain
	if agl < 150.0 and t.height(at.x, at.z) + t.meta.ground_m > RIDGE_ABS:
		var n: Vector3 = t.normal(at.x, at.z)
		var down := Vector2(n.x, n.z)       # horizontal part of the normal points downhill
		var wind: Vector2 = ix.field.wind
		if down.length() > 0.05 and wind.length() > 0.01:
			up += RIDGE_V * clampf(-down.normalized().dot(wind.normalized()), 0.0, 1.0) * clampf(down.length() * 3.0, 0.0, 1.0) * minf(wind.length(), 1.5)
	return up

func _near_launch(at: Vector3) -> bool:
	var points: Array = ix.world.elevators.map(func(e): return e[1])  # the Honor Tower's deck
	points.append(_top)
	if ix.world.falls != null:  # the Liberty Bridge's deck, where it crosses the river
		points.append(ix.world.falls * LIBERTY.at(-0.18))
	if points.any(func(q: Vector3): return q.distance_to(at) < LAUNCH_R):
		return true
	for i in 8:  # any point with a 20 m drop within 30 m
		var d := Vector2.from_angle(i * TAU / 8.0) * DROP_R
		if ix.ground_y(ix.xz(at) + d, at.y + 2.0) < at.y - DROP_M:
			return true
	return false

func tick(dt: float):
	var p: CharacterBody3D = ix.p
	for fx in _thermal_fx:
		fx.emitting = thermal_hours()
	if not active:
		if p.parked or p.mode != "walk" or ix.swim.swimming:
			_fall_top = -INF
			return
		if p.is_on_floor():
			_fall_top = p.global_position.y
		else:
			_fall_top = maxf(_fall_top, p.global_position.y)
		if not unlocked():
			return
		var falling := not p.is_on_floor() and p.velocity.y < 0.0 and _fall_top - p.global_position.y > FALL_M
		# b35: a midair Jump is a Swamp Rabbit ear hop while any are left (player.gd); the launch takes the jump otherwise
		var hop_left: bool = not p.is_on_floor() and int(p.get("air_hops_used")) < int(p.get("air_hops_max"))
		if (Input.is_action_just_pressed("jump") and not hop_left and _near_launch(p.global_position)) or (falling and Input.is_action_just_pressed("gear")):
			start()
		return
	t_air += dt
	var steer := Input.get_axis("move_right", "move_left")
	var pitch := Input.get_axis("move_back", "move_forward")
	_bank = move_toward(_bank, steer, dt * 1.5)
	p.rotation.y += deg_to_rad(TURN) * _bank * dt
	var at := p.global_position
	var agl: float = at.y - ix.ground_y(ix.xz(at), at.y + 1.0)
	var spd := FWD + pitch * 2.0
	var sink := SINK + maxf(pitch, 0.0) * 0.6 - maxf(-pitch, 0.0) * 0.3 - lift(at, agl) + absf(_bank) * 0.4
	if t_air < 0.8:  # the launch run: climb off the edge and over any railing
		sink = -2.0
	elif agl < FLARE_H:  # flare: trade speed for a soft touchdown
		var k := 1.0 - clampf(agl / FLARE_H, 0.0, 1.0)
		spd = lerpf(spd, 4.0, k)
		sink = minf(sink, lerpf(sink, 0.6, k))
	var fwd := -p.global_transform.basis.z
	p.velocity = Vector3(fwd.x, 0.0, fwd.z).normalized() * spd + Vector3.DOWN * sink
	last_vy = p.velocity.y
	p.speed = spd
	p.move_and_slide()
	p.hold_clip = ix.clip("glide", "fly")
	if wing:
		# She sits in the wing's own swing, so both lean into the turn together. player.gd eases her upright a little on
		# every step; the wing takes the lean she really has.
		wing.rotation.z = p.visual.rotation.z
		p.visual.rotation.z = _bank * LEAN
		_brakes(steer, pitch)
	p._follow_cam(dt, Vector3(0, 6.0, 14.0))
	if t_air > 0.8 and (p.is_on_floor() or agl < 0.05 or (p.is_on_wall() and p.get_real_velocity().length() < 2.0)):
		land()  # a wall stop just drops you

func start():
	var p: CharacterBody3D = ix.p
	active = true
	launches += 1
	t_air = 0.0
	_bank = 0.0
	p.parked = true
	p.velocity = Vector3.ZERO
	wing = _wing()
	p.add_child(wing)
	ix.main.msg = "Gliding! Steer with %s, forward for speed. Land anywhere." % preload("res://ui/input_prompts.gd").key("move")

func land():
	var p: CharacterBody3D = ix.p
	active = false
	landings += 1
	hard += int(-last_vy > LAND_VY)
	p.parked = false
	p.hold_clip = ""
	p.velocity = Vector3.ZERO
	p.speed = 0.0
	if is_instance_valid(wing):
		wing.queue_free()
	wing = null
	_skel = null
	ix.main.msg = "Hard landing!" if -last_vy > LAND_VY else "Nice landing (%.1f ft/s down, %d s aloft)." % [-last_vy * 3.28084, t_air]

func _brakes(steer: float, pitch: float):
	if _skel == null:
		return
	for b in [["brake_L", maxf(steer, 0.0)], ["brake_R", maxf(-steer, 0.0)]]:
		var i := _skel.find_bone(b[0])
		if i >= 0:
			_skel.set_bone_pose_rotation(i, _skel.get_bone_rest(i).basis.get_rotation_quaternion() * Quaternion(Vector3.RIGHT, (b[1] + maxf(-pitch, 0.0)) * 0.6))

func _wing() -> Node3D:
	var root := Node3D.new()
	root.name = "interact_glider"
	for k in WINGS.size():  # The rabbit first, the daisies next time: wing_root, brake_L and brake_R bones, `seat`, and a _lod1
		var path: String = WINGS[(launches + 1 + k) % WINGS.size()]
		if not ResourceLoader.exists(path):
			continue
		var g: Node3D = load(path).instantiate()
		var seat: Node3D = g.find_child("seat", true, false)
		var off := -((seat.position if seat else Vector3.ZERO) + Vector3.UP * SEAT_UP)
		g.position = off
		root.add_child(g)
		var sk := g.find_children("*", "Skeleton3D", true, false)
		_skel = sk.front() if sk else null
		var l1 := path.get_basename() + "_lod1.glb"
		if ResourceLoader.exists(l1):
			var far: Node3D = load(l1).instantiate()
			far.position = off
			root.add_child(far)
			for m: MeshInstance3D in g.find_children("*", "MeshInstance3D", true, false):
				m.visibility_range_end = WING_LOD
			for m: MeshInstance3D in far.find_children("*", "MeshInstance3D", true, false):
				m.visibility_range_begin = WING_LOD
				m.visibility_range_end = 2000.0
		return root
	# placeholder: a 10 m arc of quads (radius 6 m, +-56 deg), 2.2 m chord, 7.5 m above the pilot, + lines
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 12
	var c := Vector3(0, 1.5, 0)
	for i in n:
		var a0 := deg_to_rad(-56.0 + 112.0 * i / n)
		var a1 := deg_to_rad(-56.0 + 112.0 * (i + 1) / n)
		var p0 := c + Vector3(sin(a0), cos(a0), 0) * 6.0
		var p1 := c + Vector3(sin(a1), cos(a1), 0) * 6.0
		st.set_color(ORANGE if i % 2 == 0 else GREEN)
		for v in [p0 + Vector3(0, 0, -1.3), p1 + Vector3(0, 0, -1.3), p1 + Vector3(0, 0, 0.9), p0 + Vector3(0, 0, -1.3), p1 + Vector3(0, 0, 0.9), p0 + Vector3(0, 0, 0.9)]:
			st.add_vertex(v)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	root.add_child(mi)
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	for a in [-56.0, -28.0, 28.0, 56.0]:
		im.surface_add_vertex(Vector3(0, 1.0, 0))
		im.surface_add_vertex(c + Vector3(sin(deg_to_rad(a)), cos(deg_to_rad(a)), 0) * 6.0)
	im.surface_end()
	var lines := MeshInstance3D.new()
	lines.mesh = im
	root.add_child(lines)
	return root
