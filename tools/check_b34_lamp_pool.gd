# b34: the night lamp pool keeps each lamp's light while the lamp stays in the set, fades lights in / out (no pops, no
# jumps between lamps) and never shows more than the budget. Headless, from game/:
#   godot --headless --path . -s ../tools/check_b34_lamp_pool.gd
extends SceneTree

func _initialize():
	var w = load("res://world/world_builder.gd").new()
	root.add_child(w)
	await process_frame
	var pool: Array[Light3D] = []
	for i in 8:
		var l := OmniLight3D.new(); l.visible = false; w.add_child(l); pool.append(l)
	w.lamp_pool = pool
	var lamps: Array = []
	for i in 60: lamps.append(Vector3(0, 5, i * 25.0))  # a street with a lamp every 25 m
	var fails := 0
	var jumps := 0
	var max_vis := 0
	var max_step := 0.0
	var last := {}
	var last_e := {}
	var dt := 1.0 / 60.0
	var t := 0.0
	var cam := Vector3(3, 2, 0)
	for f in 60 * 40:  # 40 s riding at 9 m/s
		cam.z += 9.0 * dt
		t -= dt
		w._fade_pools(dt, 1.0)
		if t <= 0.0:
			t = 0.25
			var near: Array = lamps.filter(func(h): return h.distance_to(cam) < 120.0)
			near = w._keep_served(near, pool, cam).slice(0, 6)
			w._retarget(near, pool, 1.4, 6)
		var vis := 0
		for l in pool:
			if not l.visible: continue
			vis += 1
			if last.has(l) and (last[l] as Vector3).distance_to(l.global_position) > 0.01 and float(last_e.get(l, 0.0)) > 0.001: jumps += 1
			max_step = maxf(max_step, absf(l.light_energy - float(last_e.get(l, 0.0))))
			last[l] = l.global_position
			last_e[l] = l.light_energy
		for l in pool: if not l.visible: last_e[l] = 0.0
		max_vis = maxi(max_vis, vis)
	print("B34 LAMP POOL jumps=%d max_visible=%d max_energy_step=%.3f/frame" % [jumps, max_vis, max_step])
	if jumps > 0: fails += 1; print("FAIL a lit light jumped to another lamp")
	if max_vis > 6: fails += 1; print("FAIL over budget")
	if max_step > 1.4 * 3.0 * dt + 1e-3: fails += 1; print("FAIL energy pops")
	print("B34 LAMP POOL %s" % ("OK" if fails == 0 else "FAILED"))
	quit(1 if fails else 0)
