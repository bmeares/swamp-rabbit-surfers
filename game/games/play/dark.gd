extends "res://games/stage.gd"
## After Dark: Main Street at night. Gather glowing fireflies, bank them in the three big jars, hide or hop past the cheeky fox.
const SET := preload("res://games/play/dark_set.gd")

const HALF := SET.HALF
const MAX_FF := 136
const DASH_LEN := 0.23
const DASH_CD := 2.0
const BANK_R := 2.25
const PICK_R := 1.12

enum {FOX_PROWL, FOX_STALK, FOX_WARN, FOX_SPRINT, FOX_RECOVER, FOX_CONFUSED}

var _env: Environment
var _moon: DirectionalLight3D
var _world := {}                      # returned by SET.build_plaza
var _ff := []                         # fireflies: {pos, vel, home, phase, owner (-1 free, >=0 seat, -2 streaming), grace, jar, jar_t, from, stream_seat}
var _foxes := []                      # [{pos, yaw, vel, state, t, target, wp, lunge_dir, vis, phase}]
var _dash := {}                       # seat id -> [active_t, dir, cd_t, hit_done]
var _hidden := {}                     # seat id -> bool
var _hide_t := {}                     # seat id -> float (time still near cover)
var _bank := {}                       # seat id -> {t, jar, last_jar, streak}
var _vault_cd := {}                   # seat id -> float (cooldown for "NICE!" fox vault pop)
var _halo := {}                       # seat id -> MeshInstance3D (soft underfoot glow disc for blackout & swarm)
var _halo_mat := {}                   # seat id -> StandardMaterial3D
var _ring_mat := {}                   # seat id -> StandardMaterial3D
var _mind := {}                       # CPU AI memory
var _ff_mm: MultiMesh                 # billboarded Gaussian glow fireflies + fountain sparkles (1 draw call!)
var _second_fox := false
var _blackout := false
var _dark_k := 0.0                    # 0 = cozy evening lamps on, 1 = lights out!
var _spawn_t := 0.0
var _fx_t := 0.0

func build():
	_env = light(Color("17183c"), Color("c4d4ff"), Vector3(-52, -32, 0), 0.88, 0.62, Color("2e2854"))
	_env.adjustment_saturation = 1.12
	for c in get_children():
		if c is DirectionalLight3D:
			_moon = c
			_moon.shadow_opacity = 0.72
			break

	_world = SET.build_plaza(self)
	_make_firefly_layer()

	# Place guests evenly around the fountain (opposite pairs first so 2, 4, 8, and 12 guests all frame symmetrically!)
	var order := [0, 6, 3, 9, 1, 7, 4, 10, 2, 8, 5, 11]
	var spots := []
	for k in order:
		var a := TAU * float(k) / 12.0 + 0.12
		var p := Vector3(cos(a) * 3.18, 0.02, -0.4 + sin(a) * 2.55)
		spots.append(p)
	guests(spots, SET.FOUNTAIN_AT)

	for s in seats:
		var a = av[s.id]
		a.pace = 7.0
		a.jump_v = 9.8
		a.gravity = 26.5
		_dash[s.id] = [0.0, Vector3.ZERO, 0.0, false]
		_hidden[s.id] = false
		_hide_t[s.id] = 0.0
		_bank[s.id] = {"t": 0.0, "jar": -1, "last_jar": -1, "streak": 0}
		_vault_cd[s.id] = 0.0
		# Dedicated ring material & soft underfoot halo (all created in build(), never during play!)
		var rm := StandardMaterial3D.new()
		rm.albedo_color = a.color()
		rm.roughness = 0.48
		rm.emission_enabled = true
		rm.emission = a.color().lightened(0.28)
		rm.emission_energy_multiplier = 0.78
		a.ring.material_override = rm
		_ring_mat[s.id] = rm
		var hm := SET.glow_mat(a.color().lightened(0.35) * 0.45).duplicate()
		var h := KIT.put(a, SET.disc_mesh(), Vector3(0, 0.04, 0), hm)
		h.scale = Vector3(1.1, 1.0, 1.1)
		h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_halo[s.id] = h
		_halo_mat[s.id] = hm

	# Initial fireflies drifting over the plaza
	var start_n := _target_ff_count()
	for i in start_n:
		_spawn_firefly()

	# First cheeky fox prowling from the North-West corner
	_spawn_fox(Vector3(-8.8, 0.0, -6.1), 0.3, Color.WHITE)

	cam = preload("res://games/cam.gd").new()
	cam.pitch = 45.0
	cam.near_d = 15.0
	cam.far_d = 27.5
	cam.margin = 2.0
	cam.limit = Rect2(-5.5, -2.2, 11.0, 4.4)
	add_child(cam)
	cam.current = true

func _make_firefly_layer():
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://games/play/dark_firefly.gdshader")
	var quad := QuadMesh.new()
	quad.size = Vector2(0.86, 0.86)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = quad
	mm.instance_count = MAX_FF
	mm.visible_instance_count = 0
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	n.material_override = mat
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	n.custom_aabb = AABB(Vector3(-30, -5, -20), Vector3(60, 20, 40))
	add_child(n)
	_ff_mm = mm

func _target_ff_count() -> int:
	return clampi(18 + seats.size() * 2, 22, 36) + (8 if _blackout else 0)

func _free_ff_count() -> int:
	var n := 0
	for f in _ff:
		if f.owner == -1: n += 1
	return n

func _carried_count(sid: int) -> int:
	var n := 0
	for f in _ff:
		if f.owner == sid: n += 1
	return n

func _streaming_count(sid: int) -> int:
	var n := 0
	for f in _ff:
		if f.owner == -2 and f.stream_seat == sid: n += 1
	return n

func _random_plaza_point() -> Vector3:
	for _try in 20:
		var p := Vector3(rng.randf_range(-HALF.x + 1.4, HALF.x - 1.4), 0.0, rng.randf_range(-HALF.y + 1.2, HALF.y - 1.2))
		var ok := true
		for ob in _world.obstacles:
			if Vector2(p.x - ob.pos.x, p.z - ob.pos.z).length() < ob.radius + 0.55:
				ok = false; break
		if ok: return p
	return Vector3(rng.randf_range(-6.0, 6.0), 0.0, rng.randf_range(-4.0, 4.0))

func _spawn_firefly(at = null):
	if _ff.size() >= MAX_FF - 28: return
	var h: Vector3 = at if at != null else _random_plaza_point()
	h.y = rng.randf_range(0.82, 1.26)
	_ff.append({
		"pos": h,
		"vel": Vector3.ZERO,
		"home": h,
		"phase": rng.randf() * TAU,
		"owner": -1,
		"grace": 0.0,
		"jar": -1,
		"jar_t": 0.0,
		"from": h,
		"stream_seat": -1,
	})

func _spawn_fox(at: Vector3, yaw: float, tint := Color.WHITE):
	var vis := SET.build_fox(self, at, tint)
	vis.root.rotation.y = yaw
	_foxes.append({
		"pos": at,
		"yaw": yaw,
		"vel": Vector3.ZERO,
		"state": FOX_PROWL,
		"t": 1.2,
		"target": -1,
		"wp": _random_plaza_point(),
		"lunge_dir": Vector3(-sin(yaw), 0, -cos(yaw)),
		"vis": vis,
		"phase": rng.randf() * TAU,
	})

func start():
	for j in _world.jars:
		burst(j.pos + Vector3.UP * 1.4, KIT.GOLD, 10, 4.0)

func steer(s, a, dt: float):
	var d: Array = _dash[s.id]
	d[2] = maxf(0.0, d[2] - dt)
	_vault_cd[s.id] = maxf(0.0, _vault_cd[s.id] - dt)
	var dir := world_dir(s.move)

	# Active short dash
	if d[0] > 0.0:
		var prev_t: float = d[0]
		d[0] -= dt
		if prev_t > 0.11 and d[0] <= 0.11:
			puff(a.global_position, 3)
		a.shove_v = d[1] * lerpf(8.5, 14.2, clampf(d[0] / DASH_LEN, 0.0, 1.0))
		if s.hit("a"): a.jump()
		a.walk(dir * 0.25, dt)
		_hidden[s.id] = false
		_hide_t[s.id] = 0.0
		a.clip = ""
		return

	if a.able():
		if s.hit("a"):
			a.jump()
			_hidden[s.id] = false
			_hide_t[s.id] = 0.0
			a.clip = ""
		if s.let("a"): a.cut_jump()
		if s.hit("x") and d[2] <= 0.0:
			var lunge: Vector3 = (dir if dir.length() > 0.25 else a.forward()).normalized()
			d[0] = DASH_LEN
			d[1] = lunge
			d[2] = DASH_CD
			d[3] = false
			a.facing = atan2(-lunge.x, -lunge.z)
			a.shove_v = lunge * 14.2
			_hidden[s.id] = false
			_hide_t[s.id] = 0.0
			a.clip = ""
			sound("whoosh", a.global_position, -5, 1.18)
			puff(a.global_position, 6)
			s.rumble(0.22, 0.42, 0.1)
			a.walk(Vector3.ZERO, dt)
			return
	a.walk(dir, dt)
	a.position.x = clampf(a.position.x, -HALF.x + 0.42, HALF.x - 0.42)
	a.position.z = clampf(a.position.z, -HALF.y + 0.42, HALF.y - 0.42)

func tick(dt: float):
	# Mid-round twist: the fox gets a friend!
	if not _second_fox and clock <= 50.0:
		_second_fox = true
		var entry := Vector3(HALF.x - 0.8, 0.0, -1.5)
		_spawn_fox(entry, PI * 0.5, Color("f6c28b"))
		banner("Another fox!", KIT.HONEY, 1.5)
		sound("power", entry, -2, 0.92)
		puff(entry + Vector3.UP * 0.5, 12)
		shake(0.18)

	# Last 25 s twist: lights out!
	if not _blackout and clock <= 25.0:
		_blackout = true
		banner("Lights out!", Color("ffe184"), 1.6)
		sound("zap", null, -3, 0.72)
		sound("last", null, -5)
		for i in 7:
			_spawn_firefly()

	# Spawn fireflies steadily to keep the plaza lively
	_spawn_t -= dt
	if _spawn_t <= 0.0:
		_spawn_t = 0.62 if _blackout else 0.92
		if _free_ff_count() < _target_ff_count():
			_spawn_firefly()

	# Dash-bump rivals: drop half their carried fireflies!
	for s in seats:
		var d: Array = _dash[s.id]
		if d[0] <= 0.0 or d[3]: continue
		var a = av[s.id]
		for q in rivals(s):
			var qa = av[q.id]
			var diff: Vector3 = qa.global_position - a.global_position
			var flat := Vector2(diff.x, diff.z).length()
			if flat < 1.25 and absf(diff.y) < 1.15 and qa.bonk(d[1] * 6.5, 4.4, 0.72):
				d[3] = true
				sound("bump", qa.global_position, -1)
				burst(qa.global_position + Vector3.UP, KIT.GOLD, 12, 5.2)
				s.rumble(0.3, 0.55, 0.12)
				var have := _carried_count(q.id)
				if have > 0:
					var drop_n := ceili(have * 0.5)
					_spill_fireflies(q.id, drop_n, qa.global_position, 4.4)
					pop("-%d!" % drop_n, qa.global_position + Vector3.UP * 2.4, KIT.RUST, 64)
				break

	# Hiding check: stand still behind a hedge/planter or tucked beside a café table
	for s in seats:
		var a = av[s.id]
		var spd := Vector2(a.velocity.x, a.velocity.z).length()
		var near_cover := false
		if a.able() and a.grounded() and a.position.y < 0.45 and spd < 0.75 and s.move.length() < 0.25:
			for c in _world.cover:
				if Vector2(a.position.x - c.pos.x, a.position.z - c.pos.z).length() < c.radius:
					near_cover = true; break
		if near_cover:
			_hide_t[s.id] += dt
			if _hide_t[s.id] >= 0.20 and not _hidden[s.id]:
				_hidden[s.id] = true
				a.clip = "sit"
				sound("tick", a.global_position, -12, 0.72)
				puff(a.global_position, 3)
		else:
			if _hidden[s.id]:
				_hidden[s.id] = false
				a.clip = ""
			_hide_t[s.id] = 0.0

	_tick_fireflies(dt)
	_tick_banking(dt)
	_tick_foxes(dt)

func _spill_fireflies(sid: int, count: int, origin: Vector3, speed: float):
	var dropped := 0
	for f in _ff:
		if f.owner != sid: continue
		if dropped >= count: break
		f.owner = -1
		f.grace = 0.52
		var ang := TAU * float(dropped) / maxf(1, count) + rng.randf_range(-0.35, 0.35)
		var r_sp := speed * rng.randf_range(0.75, 1.25)
		f.pos = origin + Vector3(0, 1.15, 0)
		f.vel = Vector3(cos(ang) * r_sp, rng.randf_range(3.2, 5.2), sin(ang) * r_sp)
		dropped += 1

func _tick_fireflies(dt: float):
	var slots := {}
	var totals := {}
	for f in _ff:
		if f.owner >= 0: totals[f.owner] = totals.get(f.owner, 0) + 1

	var keep := []
	for f in _ff:
		f.phase += dt * 3.4
		if f.owner == -1:
			if f.grace > 0.0:
				f.grace = maxf(0.0, f.grace - dt)
				f.vel.y -= 11.5 * dt
				f.pos += f.vel * dt
				if f.pos.y < 0.85:
					f.pos.y = 0.85
					f.vel.y = absf(f.vel.y) * 0.35
					f.vel.x *= 0.65; f.vel.z *= 0.65
				f.pos.x = clampf(f.pos.x, -HALF.x + 0.9, HALF.x - 0.9)
				f.pos.z = clampf(f.pos.z, -HALF.y + 0.9, HALF.y - 0.9)
				f.home = f.pos
			else:
				var drift := Vector3(sin(f.phase * 0.73) * 1.1, sin(f.phase * 1.6) * 0.24, cos(f.phase * 0.57) * 1.1)
				var want: Vector3 = f.home + drift
				want.x = clampf(want.x, -HALF.x + 1.0, HALF.x - 1.0)
				want.z = clampf(want.z, -HALF.y + 1.0, HALF.y - 1.0)
				want.y = clampf(f.home.y + drift.y, 0.72, 1.45)
				f.pos = f.pos.lerp(want, 1.0 - exp(-2.6 * dt))
				# A contested pickup goes to the closest guest in reach.
				var winner = null
				var best := PICK_R * PICK_R
				for s in seats:
					var a = av[s.id]
					if not a.able() or absf(f.pos.y - (a.position.y + 1.0)) >= 1.35: continue
					var d := Vector2(f.pos.x - a.position.x, f.pos.z - a.position.z).length_squared()
					if d < best:
						winner = s
						best = d
				if winner != null:
					f.owner = winner.id
					var now_n := _carried_count(winner.id)
					sound("pop", f.pos, -8, clampf(0.95 + now_n * 0.055, 0.95, 1.85))
					burst(f.pos, Color("ffe87a"), 5, 2.8)
					winner.rumble(0.10, 0.0, 0.05)
			keep.append(f)
		elif f.owner >= 0:
			var a = av.get(f.owner)
			if a == null or a.out:
				f.owner = -1; keep.append(f); continue
			var idx: int = slots.get(f.owner, 0)
			slots[f.owner] = idx + 1
			var tot: int = maxf(1, totals.get(f.owner, 1))
			var ang: float = float(f.phase) * 1.05 + TAU * float(idx) / float(tot)
			var rad := 0.52 + float(idx % 4) * 0.14
			var h_off := 1.25 + sin(float(f.phase) * 1.3 + idx) * 0.32 + float(idx / 6) * 0.22
			if _hidden.get(f.owner, false):
				h_off *= 0.65
				rad *= 0.72
			var target: Vector3 = a.position - a.forward() * 0.35 + Vector3(cos(ang) * rad, h_off, sin(ang) * rad)
			f.pos = f.pos.lerp(target, 1.0 - exp(-10.5 * dt))
			keep.append(f)
		else:
			f.jar_t += dt / 0.28
			var jp: Vector3 = _world.jars[f.jar].pos + Vector3(0, 1.05, 0)
			var k := clampf(f.jar_t, 0.0, 1.0)
			f.pos = f.from.lerp(jp, k) + Vector3.UP * sin(k * PI) * 0.95
			if k >= 1.0:
				_jar_receive(f.stream_seat, f.jar)
			else:
				keep.append(f)
	_ff = keep

func _tick_banking(dt: float):
	for s in seats:
		var a = av[s.id]
		var b: Dictionary = _bank[s.id]
		var spd := Vector2(a.velocity.x, a.velocity.z).length()
		var in_jar := -1
		if a.able() and spd < 3.0:
			for ji in _world.jars.size():
				if Vector2(a.position.x - _world.jars[ji].pos.x, a.position.z - _world.jars[ji].pos.z).length() < BANK_R:
					in_jar = ji; break

		var carried := _carried_count(s.id)
		if in_jar >= 0 and carried > 0:
			if b.jar != in_jar:
				b.jar = in_jar
				b.t = 0.20
			b.t -= dt
			if b.t <= 0.0:
				b.t = 0.155
				for f in _ff:
					if f.owner == s.id:
						f.owner = -2
						f.jar = in_jar
						f.jar_t = 0.0
						f.from = f.pos
						f.stream_seat = s.id
						break
		else:
			if b.streak > 0 and _streaming_count(s.id) == 0:
				_finish_bank_streak(s, b)
			if in_jar < 0:
				b.jar = -1
				b.t = 0.20
	# The last fireflies already sent to a jar count even if their flight
	# animation hasn't finished. Anything still being carried stays unbanked.
	if clock <= 0:
		for f in _ff:
			if f.owner == -2: _jar_receive(f.stream_seat, f.jar)
		_ff = _ff.filter(func(f): return f.owner != -2)
		for s in seats:
			if _bank[s.id].streak > 0: _finish_bank_streak(s, _bank[s.id])

func _jar_receive(sid: int, ji: int):
	var s = null
	for q in seats:
		if q.id == sid: s = q; break
	if s == null: return
	var b: Dictionary = _bank[sid]
	b.last_jar = ji
	b.streak += 1
	score[sid] = score.get(sid, 0) + 1
	var j: Dictionary = _world.jars[ji]
	j.count += 1
	j.pulse = 1.0
	var jp: Vector3 = j.pos + Vector3(0, 1.98, 0)
	sound("coin", jp, -4, clampf(0.86 + b.streak * 0.075, 0.86, 1.95))
	var pop_off := Vector3((-0.58 if b.streak % 2 == 0 else 0.58) * (0.75 + 0.25 * float(b.streak % 3)), 0.14 + float(b.streak % 3) * 0.28, 0.0)
	pop("+1", jp + pop_off, KIT.GOLD, 54)
	burst(j.pos + Vector3(0, 1.25, 0), Color("ffe67d"), 5, 3.2)
	s.rumble(0.14, 0.18, 0.06)

func _finish_bank_streak(s, b: Dictionary):
	var n: int = b.streak
	var ji: int = b.last_jar
	b.streak = 0
	if n < 5: return
	var bonus := 2 if n < 8 else (4 if n < 12 else 7)
	score[s.id] = score.get(s.id, 0) + bonus
	var jp: Vector3 = _world.jars[ji].pos + Vector3(0, 2.95, 0)
	pop("+%d BONUS!" % bonus, jp, Color("fff099"), 78)
	sound("power", jp, -1, 1.16)
	confetti(jp, 26, 2.2)
	cheer_crowd(1.9)
	s.rumble(0.35, 0.65, 0.18)

func _tick_foxes(dt: float):
	for fi in _foxes.size():
		var fox: Dictionary = _foxes[fi]
		fox.phase += dt
		fox.t -= dt

		match fox.state:
			FOX_PROWL:
				var best := _pick_fox_target(fi, fox)
				if best >= 0:
					fox.target = best
					fox.state = FOX_STALK
					fox.t = 3.5
				else:
					var to_wp: Vector3 = fox.wp - fox.pos
					to_wp.y = 0
					if to_wp.length() < 1.2 or fox.t <= 0.0:
						fox.wp = _random_plaza_point()
						fox.t = rng.randf_range(2.4, 4.2)
					_move_fox(fi, fox, to_wp.normalized(), 3.7, dt, true)

			FOX_STALK:
				var t_sid: int = fox.target
				var ta = av.get(t_sid)
				if ta == null or ta.out or ta.floored > 0.0 or ta.safe > 0.0:
					fox.state = FOX_PROWL; fox.target = -1; fox.t = 0.8
					continue
				if _hidden.get(t_sid, false) and fox.pos.distance_to(ta.position) > 1.55:
					fox.state = FOX_CONFUSED
					fox.target = -1
					fox.t = 1.05
					sound("tick", fox.pos + Vector3.UP * 1.8, -6, 0.62)
					continue
				var alt := _pick_fox_target(fi, fox)
				if alt >= 0 and alt != t_sid and _carried_count(alt) >= _carried_count(t_sid) + 3:
					fox.target = alt
					ta = av[alt]
				var to_t: Vector3 = ta.position - fox.pos
				to_t.y = 0
				var dist := to_t.length()
				if dist < 5.4 and _clear_line(fox.pos, ta.position):
					fox.state = FOX_WARN
					fox.t = 0.56
					fox.lunge_dir = to_t.normalized()
					fox.yaw = atan2(-fox.lunge_dir.x, -fox.lunge_dir.z)
					fox.vel = Vector3.ZERO
					sound("urgent", fox.pos + Vector3.UP * 1.8, -1, 1.38)
					sound("tag", fox.pos + Vector3.UP * 1.8, -3, 1.22)
					continue
				if dist < 0.95 and ta.position.y < 0.65:
					_fox_catch(fox, ta)
					continue
				_move_fox(fi, fox, to_t.normalized(), 4.6, dt, true)
				if fox.t <= 0.0:
					fox.state = FOX_PROWL; fox.t = 0.6

			FOX_WARN:
				var ta = av.get(fox.target)
				if ta != null and not _hidden.get(fox.target, false) and fox.t > 0.24:
					var d: Vector3 = ta.position - fox.pos
					d.y = 0
					if d.length() > 0.2:
						fox.lunge_dir = fox.lunge_dir.slerp(d.normalized(), 1.0 - exp(-9.0 * dt)).normalized()
						fox.yaw = atan2(-fox.lunge_dir.x, -fox.lunge_dir.z)
				if fox.t <= 0.0:
					fox.state = FOX_SPRINT
					fox.t = 0.68
					sound("whoosh", fox.pos + Vector3.UP, -2, 0.85)
					puff(fox.pos, 8)

			FOX_SPRINT:
				var hit_obs := _move_fox(fi, fox, fox.lunge_dir, 13.2, dt, false)
				var caught := false
				for s in seats:
					var a = av[s.id]
					if a.out or a.safe > 0.0 or a.floored > 0.0: continue
					var flat := Vector2(a.position.x - fox.pos.x, a.position.z - fox.pos.z).length()
					if flat < 1.15:
						if a.position.y > 0.72:
							if _vault_cd[s.id] <= 0.0:
								_vault_cd[s.id] = 1.6
								sound("whoosh", a.global_position, -4, 1.38)
								pop("NICE!", a.global_position + Vector3.UP * 2.2, KIT.TEAL.lightened(0.35), 56)
						else:
							_fox_catch(fox, a)
							caught = true
							break
				if not caught and (hit_obs or fox.t <= 0.0):
					if hit_obs:
						sound("thud", fox.pos + Vector3.UP, -4, 0.9)
						puff(fox.pos + Vector3.UP * 0.5, 7)
					fox.state = FOX_RECOVER
					fox.t = 0.82
					fox.vel = Vector3.ZERO

			FOX_RECOVER:
				fox.vel = fox.vel.move_toward(Vector3.ZERO, 18.0 * dt)
				if fox.t <= 0.0:
					fox.state = FOX_PROWL
					fox.target = -1
					fox.wp = _random_plaza_point()
					fox.t = 1.8

			FOX_CONFUSED:
				fox.vel = fox.vel.move_toward(Vector3.ZERO, 16.0 * dt)
				fox.yaw += sin(fox.phase * 7.5) * 1.8 * dt
				if fox.t <= 0.0:
					fox.state = FOX_PROWL
					fox.wp = _random_plaza_point()
					fox.t = 2.2

		fox.vis.root.position = fox.pos
		fox.vis.root.rotation.y = fox.yaw

func _pick_fox_target(fi: int, fox: Dictionary) -> int:
	var best_id := -1
	var best_score := -999.0
	var fwd := Vector3(-sin(fox.yaw), 0, -cos(fox.yaw))
	var other_target := -1
	if _foxes.size() > 1:
		other_target = _foxes[1 - fi].target

	var lead_score := 0
	for q in seats: lead_score = maxi(lead_score, score.get(q.id, 0))
	for s in seats:
		var a = av[s.id]
		if a.out or a.floored > 0.0 or a.safe > 0.0: continue
		var d: Vector3 = a.position - fox.pos
		d.y = 0
		var dist := d.length()
		if _hidden.get(s.id, false) and dist > 1.55: continue
		var carried := _carried_count(s.id)
		var in_cone := dist < 7.2 and d.normalized().dot(fwd) > 0.72
		if carried == 0 and not in_cone and dist > 4.2: continue
		var sc := float(carried) * 3.6 - dist * 0.42 + (3.2 if in_cone else 0.0)
		if lead_score > 4 and score.get(s.id, 0) >= lead_score - 1 and carried >= 2:
			sc += 1.4   # keep gentle pressure on the leader so they stay catchable
		if s.id == other_target: sc -= 7.5   # two foxes spread across the plaza
		if sc > best_score:
			best_score = sc
			best_id = s.id
	return best_id

func _clear_line(a: Vector3, b: Vector3) -> bool:
	var ab := Vector2(b.x - a.x, b.z - a.z)
	var l2 := ab.length_squared()
	if l2 < 0.01: return true
	for ob in _world.obstacles:
		var ap := Vector2(ob.pos.x - a.x, ob.pos.z - a.z)
		var t := clampf(ap.dot(ab) / l2, 0.0, 1.0)
		var closest := Vector2(a.x, a.z) + ab * t
		if closest.distance_to(Vector2(ob.pos.x, ob.pos.z)) < ob.radius * 0.78:
			return false
	return true

func _move_fox(fi: int, fox: Dictionary, dir: Vector3, speed: float, dt: float, steer_around: bool) -> bool:
	var move_d := dir
	if steer_around:
		for ob in _world.obstacles:
			var away := Vector3(fox.pos.x - ob.pos.x, 0, fox.pos.z - ob.pos.z)
			var dist := away.length()
			var pad: float = ob.radius + 0.95
			if dist < pad and dist > 0.01:
				move_d += away.normalized() * ((pad - dist) / pad) * 2.2
		# Keep the two foxes spread apart so they flank instead of clumping
		for oi in _foxes.size():
			if oi == fi: continue
			var sep: Vector3 = fox.pos - _foxes[oi].pos
			sep.y = 0
			var sd := sep.length()
			if sd < 4.4 and sd > 0.01:
				move_d += sep.normalized() * ((4.4 - sd) / 4.4) * 1.4
		if move_d.length() > 0.01: move_d = move_d.normalized()

	var next_p: Vector3 = fox.pos + move_d * speed * dt
	var hit := false
	if absf(next_p.x) > HALF.x - 0.65:
		next_p.x = clampf(next_p.x, -HALF.x + 0.65, HALF.x - 0.65)
		hit = true
	if absf(next_p.z) > HALF.y - 0.65:
		next_p.z = clampf(next_p.z, -HALF.y + 0.65, HALF.y - 0.65)
		hit = true
	for ob in _world.obstacles:
		var away := Vector3(next_p.x - ob.pos.x, 0, next_p.z - ob.pos.z)
		var dist := away.length()
		var min_d: float = ob.radius + 0.25
		if dist < min_d:
			var n := away.normalized() if dist > 0.01 else Vector3.RIGHT
			next_p = Vector3(ob.pos.x, 0, ob.pos.z) + n * min_d
			if not steer_around: hit = true

	fox.vel = (next_p - fox.pos) / maxf(dt, 0.001)
	fox.pos = next_p
	if steer_around and move_d.length() > 0.15:
		fox.yaw = lerp_angle(fox.yaw, atan2(-move_d.x, -move_d.z), 1.0 - exp(-9.0 * dt))
	return hit

func _fox_catch(fox: Dictionary, a):
	var away: Vector3 = a.position - fox.pos
	away.y = 0
	if away.length() < 0.05: away = fox.lunge_dir
	away = away.normalized()
	if not a.bonk(away * 7.8, 5.4, 1.15): return
	sound("bonk", a.global_position, 0)
	sound("pow", a.global_position, -3)
	shake(0.28)
	burst(a.global_position + Vector3.UP, KIT.HONEY, 18, 6.8)
	var have := _carried_count(a.seat.id)
	if have > 0:
		_spill_fireflies(a.seat.id, have, a.position, 5.6)
		pop("DROPPED %d!" % have, a.global_position + Vector3.UP * 2.5, KIT.RUST, 66)
	else:
		pop("CAUGHT!", a.global_position + Vector3.UP * 2.4, KIT.RUST, 66)
	fox.state = FOX_RECOVER
	fox.t = 1.05
	fox.target = -1
	fox.vel = Vector3.ZERO

func frame(dt: float):
	_fx_t += dt
	_dark_k = move_toward(_dark_k, 1.0 if _blackout else 0.0, dt * 1.25)
	_apply_lighting()
	_animate_jars(dt)
	_animate_guests()
	_animate_foxes()
	_draw_fireflies()

func _apply_lighting():
	var k := _dark_k
	if _moon:
		_moon.light_energy = lerpf(0.88, 0.50, k)
	if _env:
		_env.ambient_light_energy = lerpf(0.62, 0.37, k)
		var sky_m := _env.sky.sky_material as ProceduralSkyMaterial
		if sky_m:
			sky_m.sky_top_color = Color("17183c").lerp(Color("08091a"), k)
			sky_m.sky_horizon_color = Color("2e2854").lerp(Color("121129"), k)
	if _world.plaza_fill:
		_world.plaza_fill.light_energy = lerpf(1.15, 0.0, k)
	if _world.lamp_mat:
		_world.lamp_mat.emission_energy_multiplier = lerpf(1.35, 0.0, k)
	for p in _world.lamp_pools:
		var sc := lerpf(4.2, 0.01, k)
		p.scale = Vector3(sc, 1.0, sc)
		p.visible = k < 0.98
	if _world.string_glows:
		_world.string_glows.set_instance_shader_parameter("glow", lerpf(1.7, 0.0, k))
		_world.string_glows.set_instance_shader_parameter("tint", Color.WHITE.lerp(Color("22243a"), k))
	if _world.candle_glows:
		_world.candle_glows.set_instance_shader_parameter("glow", lerpf(1.55, 0.0, k))
		_world.candle_glows.set_instance_shader_parameter("tint", Color.WHITE.lerp(Color("282436"), k))
	if _world.window_glows:
		_world.window_glows.set_instance_shader_parameter("glow", lerpf(1.3, 0.0, k))
		_world.window_glows.set_instance_shader_parameter("tint", Color.WHITE.lerp(Color("1b1e3b"), k))

func _animate_jars(dt: float):
	for i in _world.jars.size():
		var j: Dictionary = _world.jars[i]
		j.pulse = maxf(0.0, j.pulse - dt * 3.0)
		var active := false
		for s in seats:
			if _bank.get(s.id, {}).get("jar", -1) == i and _carried_count(s.id) > 0:
				active = true; break
		var act_k := 0.35 if active else 0.0
		var fill_k := minf(1.0, float(j.count) / 18.0)
		var breathe: float = 1.0 + sin(_fx_t * (5.5 if active else 2.8) + i * 2.1) * (0.09 if active else 0.06) + float(j.pulse) * 0.25
		j.core.scale = Vector3.ONE * (0.76 + fill_k * 0.48 + act_k * 0.15) * breathe
		j.core.set_instance_shader_parameter("glow", (1.25 + fill_k * 0.65 + _dark_k * 0.72 + act_k * 0.6 + float(j.pulse) * 0.85))
		j.light.light_energy = (1.50 + fill_k * 0.45 + _dark_k * 0.88 + act_k * 0.4 + float(j.pulse) * 0.60)
		j.pool.scale = Vector3(3.0 + _dark_k * 0.65 + act_k * 0.4 + float(j.pulse) * 0.40, 1.0, 3.0 + _dark_k * 0.65 + act_k * 0.4 + float(j.pulse) * 0.40)
		j.ring.scale = Vector3(1.0 + act_k * 0.08 + float(j.pulse) * 0.07, 0.25, 1.0 + act_k * 0.08 + float(j.pulse) * 0.07)
		j.ring_mat.emission_energy_multiplier = 0.65 + _dark_k * 0.68 + act_k * 0.85 + float(j.pulse) * 0.85

func _animate_guests():
	for s in seats:
		var a = av[s.id]
		var carried := _carried_count(s.id)
		var hid: bool = _hidden.get(s.id, false)
		var cd: float = _dash[s.id][2]
		var rm: StandardMaterial3D = _ring_mat[s.id]
		var hm: StandardMaterial3D = _halo_mat[s.id]
		var h: MeshInstance3D = _halo[s.id]
		var base_c: Color = a.color()
		if hid:
			rm.albedo_color = Color("7b8ce4")
			rm.emission = Color("96a8ff")
			rm.emission_energy_multiplier = 0.75 + _dark_k * 0.85
			a.ring.scale = Vector3(0.86, 0.26, 0.86)
		else:
			rm.albedo_color = base_c.lightened(0.32 if _dark_k > 0.5 else 0.12)
			rm.emission = base_c.lightened(0.42)
			rm.emission_energy_multiplier = (0.80 if cd <= 0.0 else 0.45) + _dark_k * 1.25
			var pulse := 1.05 + sin(_fx_t * 5.0 + s.id) * 0.04 if _dark_k > 0.5 else 1.0
			a.ring.scale = Vector3(pulse, 0.34 + _dark_k * 0.18, pulse)
		# Soft underfoot halo scales with carried swarm AND keeps every guest bright in blackout!
		var swarm_k := minf(1.0, float(carried) / 8.0)
		var halo_c := Color("8898f0") if hid else base_c.lightened(0.42).lerp(Color("ffe070"), swarm_k * 0.68)
		var power := (0.28 + _dark_k * 0.42) if hid else (0.22 + swarm_k * 0.52 + _dark_k * 0.56)
		hm.albedo_color = halo_c * power
		var hr := (1.0 + _dark_k * 0.25) if hid else (1.15 + swarm_k * 0.75 + _dark_k * 0.42)
		h.scale = Vector3(hr, 1.0, hr)

func _animate_foxes():
	for fi in _foxes.size():
		var fox: Dictionary = _foxes[fi]
		var vis: Dictionary = fox.vis
		var parts: Dictionary = vis.parts
		var rest: Dictionary = vis.rest
		var spd := Vector2(fox.vel.x, fox.vel.z).length()
		var walk_k := clampf(spd / 4.5, 0.0, 2.2)
		var t: float = fox.phase
		var crouch := 0.0
		if fox.state == FOX_STALK: crouch = 0.12
		elif fox.state == FOX_WARN: crouch = 0.18
		elif fox.state == FOX_SPRINT: crouch = 0.14

		if parts.has("body"):
			var r: Array = rest.body
			var bob := absf(sin(t * (12.0 if fox.state == FOX_SPRINT else 7.5))) * 0.07 * walk_k
			parts.body.position = r[0] + Vector3(0, bob - crouch, 0)
			var lean := -0.24 if fox.state == FOX_SPRINT else (-0.14 if fox.state == FOX_STALK else (-0.10 if fox.state == FOX_WARN else 0.0))
			parts.body.rotation = r[1] + Vector3(lean, 0, sin(t * 7.5) * 0.05 * walk_k)
		if parts.has("head"):
			var r: Array = rest.head
			var look_y := sin(t * 2.2) * 0.25 if fox.state == FOX_PROWL else (sin(t * 10.0) * 0.42 if fox.state == FOX_CONFUSED else 0.0)
			var perk := 0.12 if fox.state == FOX_WARN else 0.0
			parts.head.position = r[0] + Vector3(0, perk - crouch * 0.85, 0)
			parts.head.rotation = r[1] + Vector3(-0.18 if fox.state == FOX_WARN else 0.0, look_y, 0.0)
		if parts.has("tail"):
			var r: Array = rest.tail
			var wag_sp := 14.0 if fox.state in [FOX_WARN, FOX_SPRINT] else 4.2
			var wag_amp := 0.45 if fox.state in [FOX_WARN, FOX_SPRINT] else 0.22
			parts.tail.position = r[0] + Vector3(0, -crouch * 0.8, 0)
			parts.tail.rotation = r[1] + Vector3(-0.20 if fox.state == FOX_STALK else 0.0, sin(t * wag_sp) * wag_amp, 0.0)
		for lside in [["leg_l", 1.0], ["leg_r", -1.0]]:
			if parts.has(lside[0]):
				var r: Array = rest[lside[0]]
				var stride: float = sin(t * (15.0 if fox.state == FOX_SPRINT else 8.0)) * 0.52 * minf(walk_k, 1.3) * float(lside[1])
				parts[lside[0]].rotation = r[1] + Vector3(stride, 0, 0)
		if parts.has("arm_l"):
			var r: Array = rest.arm_l
			var swing := -sin(t * 8.0) * 0.38 * minf(walk_k, 1.2)
			parts.arm_l.position = r[0] + Vector3(0, -crouch * 0.85, 0)
			parts.arm_l.rotation = r[1] + Vector3(swing, 0, 0)
		if parts.has("arm_r"):
			var r: Array = rest.arm_r
			var sweep := sin(t * 2.2) * 0.16 if fox.state == FOX_PROWL else 0.0
			parts.arm_r.position = r[0] + Vector3(0, -crouch * 0.85, 0)
			parts.arm_r.rotation = r[1] + Vector3(0.28 + (-0.12 if fox.state == FOX_WARN else 0.0), sweep, 0.0)

		# Lantern cone sweeps gently and flares fiery orange-gold on WARN / SPRINT!
		var cone_yaw := sin(t * 2.2) * 0.22 if fox.state == FOX_PROWL else 0.0
		vis.cone.rotation.y = cone_yaw
		var hot: bool = fox.state in [FOX_WARN, FOX_SPRINT]
		var calm_c := Color("ffd058") if fi == 0 else Color("ffaa42")
		var cone_c := Color("ff762e") if hot else calm_c
		var boost := (1.20 if hot else 0.78) * (1.42 if _blackout else 1.0)
		vis.cone_mat.albedo_color = cone_c * boost
		vis.aura_mat.albedo_color = Color("ffa842") * (0.48 + _dark_k * 0.36)
		var c_len := 6.8 if hot else 6.0
		var c_wid := 5.2 if hot else 6.0
		vis.cone.scale = Vector3(c_wid, 1.0, c_len)

		var al: Label3D = vis.alert
		if fox.state == FOX_WARN:
			al.visible = true
			al.text = "!"
			al.modulate = Color("ffcb47")
			al.scale = Vector3.ONE * (1.15 + sin(t * 26.0) * 0.18)
		elif fox.state == FOX_CONFUSED:
			al.visible = true
			al.text = "?"
			al.modulate = Color("cce0ff")
			al.scale = Vector3.ONE * (1.12 + sin(t * 9.0) * 0.12)
		else:
			al.visible = false

func _draw_fireflies():
	var n := 0
	var glow_boost := 1.0 + _dark_k * 0.38
	# Wild, carried, and streaming fireflies (soft Gaussian billboarded glow!)
	for f in _ff:
		if n >= MAX_FF: break
		var ph: float = f.phase
		var pulse := 0.80 + 0.26 * sin(ph * 2.1)
		var sc := (0.96 if f.owner >= 0 else 0.86) * pulse * (1.0 + _dark_k * 0.14)
		var col := Color(1.0, 0.88, 0.36, 1.0) * (0.95 * glow_boost)
		if f.owner == -1:
			col = Color(0.90, 0.96, 0.38, 1.0) * (0.92 * glow_boost)   # warm golden-lime wild firefly
		elif f.owner == -2:
			col = Color(1.0, 0.78, 0.28, 1.0) * (1.15 * glow_boost)    # bright amber streaming into jar!
		_ff_mm.set_instance_transform(n, Transform3D(Basis().scaled(Vector3.ONE * sc), f.pos))
		_ff_mm.set_instance_color(n, col)
		n += 1

	# Trapped fireflies swirling happily inside each of the 3 big jars
	for ji in _world.jars.size():
		var j: Dictionary = _world.jars[ji]
		var show_k := mini(6, 2 + int(j.count / 2))
		for k in show_k:
			if n >= MAX_FF: break
			var a: float = _fx_t * (1.8 + k * 0.35) + k * 1.9 + ji * 2.3
			var p: Vector3 = j.pos + Vector3(cos(a) * 0.28, 0.65 + sin(_fx_t * 2.4 + k * 1.3) * 0.28 + (k % 3) * 0.14, sin(a) * 0.28)
			_ff_mm.set_instance_transform(n, Transform3D(Basis().scaled(Vector3.ONE * 0.56), p))
			_ff_mm.set_instance_color(n, Color(1.0, 0.88, 0.38, 1.0) * (0.85 * glow_boost))
			n += 1

	# Gentle sparkling water arcs from the top of the fountain (8 droplets, 0 extra draw calls!)
	for k in 8:
		if n >= MAX_FF: break
		var frac := fmod(_fx_t * 1.15 + float(k) / 8.0, 1.0)
		var ang := TAU * float(k) / 8.0 + _fx_t * 0.35
		var rad := 0.18 + frac * 1.08
		var y := 1.82 + sin(frac * PI) * 0.58 - frac * frac * 1.28
		var dp := SET.FOUNTAIN_AT + Vector3(cos(ang) * rad, maxf(0.52, y), sin(ang) * rad)
		var fade := sin(frac * PI) * 0.42
		_ff_mm.set_instance_transform(n, Transform3D(Basis().scaled(Vector3.ONE * (0.28 + fade * 0.25)), dp))
		_ff_mm.set_instance_color(n, Color(0.62, 0.92, 1.0, 1.0) * (0.35 + fade * 0.45))
		n += 1

	_ff_mm.visible_instance_count = n

func focus() -> Array:
	var out := super()
	for fox in _foxes:
		out.append(fox.pos * Vector3(0.85, 0.2, 0.85))
	return out

# ---- Computer players (levels 0 easy, 1 fair, 2 sharp)
func think(s, a, dt: float):
	var m: Dictionary = _mind.get_or_add(s.id, {
		"t": 0.0, "to": a.position, "mode": "gather", "jar": 0, "hide_cd": 0.0,
		"goal_n": [4, 5, 7][s.level] + (s.id % 3), "stuck_t": 0.0, "last_p": a.position
	})
	m.t -= dt
	m.hide_cd = maxf(0.0, m.hide_cd - dt)
	var here: Vector3 = a.position
	var carried := _carried_count(s.id)
	var btn := []

	# 1. Immediate fox threat check
	var danger_fox = null
	var danger_d := 999.0
	for fox in _foxes:
		var d := Vector2(fox.pos.x - here.x, fox.pos.z - here.z).length()
		if d < danger_d:
			danger_d = d; danger_fox = fox

	if danger_fox != null:
		if danger_fox.state == FOX_SPRINT and danger_d < 3.6 and a.grounded():
			var to_me := Vector3(here.x - danger_fox.pos.x, 0, here.z - danger_fox.pos.z).normalized()
			if to_me.dot(danger_fox.lunge_dir) > 0.55 and rng.randf() < [0.45, 0.82, 0.96][s.level]:
				btn.append("a")
				var side := Vector3(-danger_fox.lunge_dir.z, 0, danger_fox.lunge_dir.x)
				s.put(stick_to(Vector3.ZERO, side), btn)
				return
		if danger_fox.state == FOX_WARN and danger_d < 5.8:
			var side := Vector3(-danger_fox.lunge_dir.z, 0, danger_fox.lunge_dir.x)
			if (here - danger_fox.pos).dot(side) < 0: side = -side
			if _dash[s.id][2] <= 0.0 and rng.randf() < [0.25, 0.65, 0.90][s.level]:
				btn.append("x")
			s.put(stick_to(Vector3.ZERO, side), btn)
			return

	# 2. Periodic strategic choice
	if m.t <= 0.0:
		m.t = [0.34, 0.20, 0.12][s.level] * rng.randf_range(0.85, 1.25)
		var bank_thresh: int = 2 if clock < 14.0 else m.goal_n
		if danger_fox != null and danger_fox.state == FOX_STALK and danger_fox.target == s.id and carried >= 3 and danger_d < 7.2 and m.hide_cd <= 0.0 and s.level >= 1:
			var best_cov = null
			var cov_d := 4.8
			for c in _world.cover:
				var cd := Vector2(c.pos.x - here.x, c.pos.z - here.z).length()
				if cd < cov_d:
					cov_d = cd; best_cov = c
			if best_cov != null:
				m.mode = "hide"
				var away: Vector3 = best_cov.pos - danger_fox.pos
				away.y = 0
				away = away.normalized() if away.length() > 0.1 else Vector3.RIGHT
				m.to = best_cov.pos + away * (best_cov.radius * 0.68)
				m.hide_cd = 1.6
		elif carried >= bank_thresh or (m.mode == "bank" and carried > 0):
			m.mode = "bank"
			var best_j := 0
			var best_sc := -999.0
			for ji in _world.jars.size():
				var jp: Vector3 = _world.jars[ji].pos
				var sc := -here.distance_to(jp) * 0.8
				for fox in _foxes:
					sc += minf(9.0, fox.pos.distance_to(jp)) * 1.15
				if sc > best_sc:
					best_sc = sc; best_j = ji
			m.jar = best_j
			var jp: Vector3 = _world.jars[best_j].pos
			var approach := (here - jp)
			approach.y = 0
			approach = approach.normalized() if approach.length() > 0.1 else Vector3.BACK
			m.to = jp + approach * 1.45
		else:
			m.mode = "gather"
			var steal_target = null
			if _dash[s.id][2] <= 0.0 and s.level >= 1:
				for q in rivals(s):
					if _carried_count(q.id) >= 4 and av[q.id].safe <= 0.0 and av[q.id].position.distance_to(here) < 3.4:
						steal_target = av[q.id]; break
			if steal_target != null:
				m.mode = "steal"
				m.to = steal_target.position
			else:
				var best_p := _random_plaza_point()
				var best_sc := -999.0
				for f in _ff:
					if f.owner != -1 or f.grace > 0.15: continue
					var sc := -here.distance_to(f.pos)
					for fox in _foxes:
						var fd: float = fox.pos.distance_to(f.pos)
						if fd < 4.5: sc -= (4.5 - fd) * 2.2
					if sc > best_sc:
						best_sc = sc; best_p = f.pos
				m.to = best_p + Vector3(rng.randfn(0, 0.25), 0, rng.randfn(0, 0.25)) * [1.4, 0.7, 0.25][s.level]

	# 3. Execute current mode
	if m.mode == "hide":
		if here.distance_to(m.to) < 0.55:
			s.put(Vector2.ZERO, [])
			if danger_fox == null or danger_fox.state != FOX_STALK:
				m.mode = "gather"
			return
	if m.mode == "bank":
		var jp: Vector3 = _world.jars[m.jar].pos
		if Vector2(here.x - jp.x, here.z - jp.z).length() < BANK_R - 0.35 and carried > 0:
			s.put(Vector2.ZERO, [])
			return
	if m.mode == "steal":
		var to_s: Vector3 = m.to - here; to_s.y = 0
		if to_s.length() < 2.2 and _dash[s.id][2] <= 0.0:
			btn.append("x")
			m.mode = "gather"
		s.put(stick_to(Vector3.ZERO, to_s.normalized()), btn)
		return

	var go: Vector3 = m.to - here
	go.y = 0
	var steer_d := go.normalized() if go.length() > 0.2 else Vector3.ZERO

	for ob in _world.obstacles:
		var away := Vector3(here.x - ob.pos.x, 0, here.z - ob.pos.z)
		var dist := away.length()
		var pad: float = ob.radius + 0.65
		if dist < pad and dist > 0.01:
			steer_d += away.normalized() * ((pad - dist) / pad) * 1.8

	if here.distance_to(m.last_p) < 0.08:
		m.stuck_t += dt
		if m.stuck_t > 0.65:
			btn.append("a")
			m.stuck_t = 0.0
			m.to = _random_plaza_point()
	else:
		m.stuck_t = 0.0
		m.last_p = here

	s.put(stick_to(Vector3.ZERO, steer_d.normalized() if steer_d.length() > 0.1 else Vector3.ZERO), btn)

# ---- Online state sync (plain small values)
func save_state() -> Dictionary:
	return {
		"f": _ff.map(func(f): return [f.pos, f.owner, f.jar]),
		"x": _foxes.map(func(x): return [x.pos, x.yaw, x.state, x.vel]),
		"j": _world.jars.map(func(j): return j.count),
		"b": 1 if _blackout else 0,
		"h": seats.filter(func(s): return _hidden.get(s.id, false)).map(func(s): return s.id),
	}

func load_state(d: Dictionary):
	_blackout = int(d.get("b", 0)) == 1
	var hid_list: Array = d.get("h", [])
	for s in seats:
		var now_h: bool = s.id in hid_list
		if now_h != _hidden.get(s.id, false):
			_hidden[s.id] = now_h
			if av.has(s.id): av[s.id].clip = "sit" if now_h else ""
	var jc: Array = d.get("j", [])
	for i in mini(jc.size(), _world.jars.size()):
		if jc[i] > _world.jars[i].count: _world.jars[i].pulse = 1.0
		_world.jars[i].count = jc[i]
	var fd: Array = d.get("f", [])
	_ff.clear()
	for row in fd:
		_ff.append({"pos": row[0], "owner": row[1], "jar": row[2], "phase": _fx_t * 3.0})
	var xd: Array = d.get("x", [])
	while _foxes.size() < xd.size():
		_spawn_fox(xd[_foxes.size()][0], xd[_foxes.size()][1], Color("f6c28b") if _foxes.size() > 0 else Color.WHITE)
	for i in xd.size():
		var fox: Dictionary = _foxes[i]
		fox.pos = xd[i][0]; fox.yaw = xd[i][1]; fox.state = xd[i][2]; fox.vel = xd[i][3]
		fox.vis.root.position = fox.pos
		fox.vis.root.rotation.y = fox.yaw
