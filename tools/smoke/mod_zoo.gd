extends RefCounted
# The zoo builds lazily (from check_zoo.gd): not built far away, built at the Cleveland Park gate with the verified
# roster, unloaded again when the rider leaves.

func run(s) -> void:
	var host: Node = s.host
	var ZOO = load("res://world/zoo.gd")
	var zoo: Node3D = host.zoo
	var p: Node3D = host.me()
	if not s.check(zoo != null, "the zoo node exists"): return
	p.global_position = host.ground(Vector2.ZERO) + Vector3.UP
	for i in 60: await s.process_frame
	s.check(not zoo._built, "lazy: not built away from Cleveland Park")
	p.global_position = host.ground(ZOO.GATE) + Vector3.UP
	var built: bool = await s.until(func(): return zoo._built, 10.0)
	s.check(built, "built when the rider reaches the gate")
	var ids: Array = s.raw("res://data/content/zoo.json").animals.map(func(row): return row.species_id)
	await s.until(func(): return zoo.animals.size() >= ids.size(), 10.0)
	var seen: Array = zoo.animals.keys()
	seen.sort()
	ids.sort()
	s.check(seen == ids and not seen.has("elephant"), "the verified roster (%d animals)" % seen.size())
	p.global_position = host.ground(Vector2.ZERO) + Vector3.UP
	var gone: bool = await s.until(func(): return not zoo._built and zoo.animals.is_empty(), 10.0)
	s.check(gone, "unloaded when the rider leaves")
