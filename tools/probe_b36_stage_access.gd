extends SceneTree
# b36 STAGE: can a rider / walker reach the TD Stage meeting point (Steve's spot on the lawn) from the Reedy trail,
# S Main / RiverPlace, the Wyche Pavilion side and the daycare? A 0.5 m grid of down-rays (the player's collision
# mask) over the area, then a flood fill from the meeting point: a step to a neighbour is allowed when the height
# change is within --step (default 0.3 m: the wheel curb step 0.25 m plus slope), the surface is walkable, no
# horizontal ray at knee / chest height between the two cells hits anything, and the cell is not river water.
# Prints which seeds connect, the blocking colliders on the meeting component's boundary nearest each failed seed,
# and writes a PNG (--png=/abs/path) coloured: green = reachable, grey = walkable but cut off, blue = water,
# red = blocked/steep, yellow = seeds.
#   XDG_DATA_HOME=$(mktemp -d) godot --headless --path game -s res://../tools/probe_b36_stage_access.gd -- [--png=/abs/x.png]
var host: Node
const X0 := -190.0
const X1 := 40.0
const Z0 := -300.0
const Z1 := -70.0
const CELL := 0.5

func arg(n: String, fb: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + n + "="): return a.split("=", true, 1)[1]
	return fb

func _initialize(): call_deferred("run")

func run():
	load("res://world/env.gd").save_quality("Basic")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	host.menus.hide_title()
	for i in 10: await process_frame
	var meet := Vector2(-74.83, -176.7)
	var stage = host.get_node_or_null("TdStage")
	if stage: meet = stage.meeting_xz()
	await host.teleport(host.ground(meet))
	var w = host.get_node("World")
	var t0 := Time.get_ticks_msec()
	while ((stage and not stage.built) or w.ring_progress(meet, 200.0, true) < 0.99) and Time.get_ticks_msec() - t0 < 180000:
		await process_frame
	for i in 90: await process_frame
	for i in 6: await physics_frame
	var p: CharacterBody3D = host.me()
	var mask: int = p.collision_mask
	var max_ang: float = p.floor_max_angle
	var step := float(arg("step", "0.3"))
	var inter := root.get_node_or_null("Interact")
	var swim = inter.swim if inter and inter.get("swim") else null
	var space := root.get_world_3d().direct_space_state
	print("ACCESS swim=", swim, " water_at river centre (-100,-164.5)=", swim.water_at(Vector2(-100, -164.5)) if swim else "n/a", " at (-93,-151.4)=", swim.water_at(Vector2(-93, -151.4)) if swim else "n/a")
	var excl := [p.get_rid()]
	var nx := int((X1 - X0) / CELL)
	var nz := int((Z1 - Z0) / CELL)
	var ys := PackedFloat32Array(); ys.resize(nx * nz)
	var kind := PackedByteArray(); kind.resize(nx * nz)  # 0 walkable, 1 steep/none, 2 water
	var names := {}
	for iz in nz:
		for ix in nx:
			var x := X0 + (ix + 0.5) * CELL
			var z := Z0 + (iz + 0.5) * CELL
			var q := PhysicsRayQueryParameters3D.create(Vector3(x, 80, z), Vector3(x, -40, z), mask, excl)
			var h := space.intersect_ray(q)
			var k := 0
			var y := -999.0
			if h.is_empty(): k = 1
			else:
				y = h.position.y
				if h.normal.angle_to(Vector3.UP) > max_ang + 0.02: k = 1
				names[iz * nx + ix] = str(h.collider.name)
			if k == 0 and swim:
				var wa: Dictionary = swim.water_at(Vector2(x, z))
				if wa.kind in ["river", "lake", "pool"] and float(wa.surface) > y + 0.4: k = 2
				elif wa.kind == "drop": k = 2
			ys[iz * nx + ix] = y
			kind[iz * nx + ix] = k
	var idx := func(xz: Vector2) -> int: return int((xz.y - Z0) / CELL) * nx + int((xz.x - X0) / CELL)
	var blockers := {}  # edge-blocking collider -> count, near the frontier
	var passable := func(a: int, b: int) -> String:
		if kind[a] != 0 or kind[b] != 0: return "kind"
		if absf(ys[a] - ys[b]) > step: return "step"
		var ax := X0 + (a % nx + 0.5) * CELL; var az := Z0 + (a / nx + 0.5) * CELL
		var bx := X0 + (b % nx + 0.5) * CELL; var bz := Z0 + (b / nx + 0.5) * CELL
		var yy := maxf(ys[a], ys[b])
		for hh in [0.45, 1.1]:
			var q := PhysicsRayQueryParameters3D.create(Vector3(ax, yy + hh, az), Vector3(bx, yy + hh, bz), mask, excl)
			var r := space.intersect_ray(q)
			if not r.is_empty(): return "wall:" + str(r.collider.name)
		return ""
	var comp := PackedInt32Array(); comp.resize(nx * nz); comp.fill(-1)
	var start: int = idx.call(meet)
	# the meeting point itself may sit a hair off a cell: take the nearest walkable cell
	if kind[start] != 0:
		for r in range(1, 8):
			if kind[start + r] == 0: start += r; break
	var cid := 0
	var sizes := []
	var order := [start]
	for i in nx * nz:
		if kind[i] == 0 and i != start: order.append(i)
	var frontier_block := {}  # meeting component: blocked edges -> reason
	for s in order:
		if comp[s] != -1 or kind[s] != 0: continue
		var stack := [s]
		comp[s] = cid
		var n := 0
		while stack:
			var c: int = stack.pop_back()
			n += 1
			var cx := c % nx; var cz := c / nx
			for d in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
				var ex: int = cx + d[0]; var ez: int = cz + d[1]
				if ex < 0 or ez < 0 or ex >= nx or ez >= nz: continue
				var e := ez * nx + ex
				if comp[e] != -1: continue
				var why: String = passable.call(c, e)
				if why == "":
					comp[e] = cid
					stack.append(e)
				elif cid == 0:
					frontier_block[c * 8 + (0 if d[0] == 1 else 1 if d[0] == -1 else 2 if d[1] == 1 else 3)] = [c, e, why]
		sizes.append(n)
		cid += 1
	print("ACCESS meet=", meet, " start_y=", ys[start], " component0 cells=", sizes[0], " (", sizes[0] * CELL * CELL, " m2) step=", step)
	var seeds := {
		"daycare (-108,-151)": Vector2(-108, -151),
		"SRT node (-116,-151.4)": Vector2(-116, -151.4),
		"SRT (-130,-181.9)": Vector2(-130, -181.9),
		"Japanese Dogwood Ln (-45.6,-118)": Vector2(-45.6, -118),
		"S Main (19.5,-115)": Vector2(19.5, -115),
		"S Main / Broad (-33,-272)": Vector2(-33, -272.4),
		"Peace Center plaza (-52.9,-230.2)": Vector2(-52.9, -230.2),
		"cycleway near Broad (-45,-273)": Vector2(-45, -273.1),
	}
	var seed_cells := []
	for k in seeds:
		var c: int = idx.call(seeds[k])
		# nearest walkable cell within 4 m
		var best := -1; var bd := INF
		for dz in range(-8, 9):
			for dx in range(-8, 9):
				var e: int = c + dz * nx + dx
				if e >= 0 and e < nx * nz and kind[e] == 0 and Vector2(dx, dz).length() < bd: bd = Vector2(dx, dz).length(); best = e
		seed_cells.append(best)
		var ok := best >= 0 and comp[best] == 0
		print("ACCESS seed ", k, ": ", "REACHES the meeting point" if ok else "CUT OFF (component %d, %s cells, y=%.2f, hit=%s)" % [comp[best] if best >= 0 else -1, sizes[comp[best]] if best >= 0 and comp[best] >= 0 else 0, ys[best] if best >= 0 else 0.0, names.get(best, "-")])
	# boundary of the meeting component: summarise the blockers by reason/collider and by direction toward each seed
	var tally := {}
	for key in frontier_block:
		var fb: Array = frontier_block[key]
		var why: String = fb[2]
		if why == "step":
			why = "step>%.2f onto %s" % [step, names.get(fb[1], "-")]
		elif why == "kind":
			why = ["", "steep/no-hit", "water"][kind[fb[1]]] + " (" + str(names.get(fb[1], "-")) + ")"
		tally[why] = tally.get(why, 0) + 1
	var keys := tally.keys()
	keys.sort_custom(func(a, b): return tally[a] > tally[b])
	for k in keys.slice(0, 25): print("ACCESS boundary ", tally[k], "x ", k)
	# extent of the reachable region
	var mn := Vector2(INF, INF); var mx := -mn
	for i in nx * nz:
		if comp[i] == 0:
			var v := Vector2(X0 + (i % nx) * CELL, Z0 + (i / nx) * CELL)
			mn = mn.min(v); mx = mx.max(v)
	print("ACCESS reachable bbox ", mn, " .. ", mx)
	# where the component comes closest to the daycare / trail: what's in between
	for k in ["daycare (-108,-151)", "SRT (-130,-181.9)"]:
		var sp: Vector2 = seeds[k]
		var bi := -1; var bd := INF
		for i in nx * nz:
			if comp[i] == 0:
				var v := Vector2(X0 + (i % nx + 0.5) * CELL, Z0 + (i / nx + 0.5) * CELL)
				if v.distance_to(sp) < bd: bd = v.distance_to(sp); bi = i
		var v := Vector2(X0 + (bi % nx + 0.5) * CELL, Z0 + (bi / nx + 0.5) * CELL)
		var line := []
		for t in range(0, 21):
			var u := v.lerp(sp, t / 20.0)
			var c: int = idx.call(u)
			line.append("%s:%s y%.1f %s" % [str(u.round()), ["ok", "steep", "WATER"][kind[c]], ys[c], names.get(c, "-")])
		print("ACCESS nearest reachable to ", k, " = ", v, " (", bd, " m). Transect: ", " | ".join(line))
	var png := arg("png", "")
	if png != "":
		var img := Image.create(nx, nz, false, Image.FORMAT_RGB8)
		for i in nx * nz:
			var c := Color(0.55, 0.55, 0.55)
			if kind[i] == 2: c = Color(0.2, 0.4, 0.9)
			elif kind[i] == 1: c = Color(0.75, 0.15, 0.15)
			elif comp[i] == 0: c = Color(0.2, 0.75, 0.3)
			var shade := clampf(0.75 + (ys[i] - ys[start]) * 0.04, 0.4, 1.2)
			img.set_pixel(i % nx, i / nx, c * shade)
		for s in seed_cells:
			if s < 0: continue
			for dz in range(-3, 4):
				for dx in range(-3, 4):
					var e: int = s + dz * nx + dx
					if e >= 0 and e < nx * nz: img.set_pixel(e % nx, e / nx, Color.YELLOW)
		for dz in range(-3, 4):
			for dx in range(-3, 4): img.set_pixel(start % nx + dx, start / nx + dz, Color.MAGENTA)
		img.save_png(png)
		print("ACCESS png ", png)
	host.queue_free()
	await process_frame
	quit(0)
