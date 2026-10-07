# Focused P19 guard: a pause-menu recovery escapes a local blocker and an idle
# rider never triggers automatic recovery. Held forward motion into a wall does.
extends SceneTree

const GROUND_RAY = preload("res://world/ground_ray.gd")

func _block(name: String, at: Vector3, size: Vector3, basis := Basis()) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.name = name
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	b.add_child(col)
	b.global_transform = Transform3D(basis, at)
	return b

func _supported(main: Node3D, p: CharacterBody3D) -> bool:
	var q := Vector2(p.global_position.x, p.global_position.z)
	var ground: Vector3 = main.ground(q)
	var ray := PhysicsRayQueryParameters3D.create(ground + Vector3.UP * 6.0, ground + Vector3.DOWN * 6.0)
	ray.exclude = [p.get_rid()]
	var hit: Dictionary = GROUND_RAY.intersect(main.get_world_3d().direct_space_state, ray)
	return not hit.is_empty() and hit.normal.y >= 0.65 and absf(hit.position.y - ground.y) < 1.0

func _initialize() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main._offline()
	var p: CharacterBody3D = main.me()
	var world: Node3D = main.get_node("World")
	var q := Vector2(p.global_position.x, p.global_position.z)
	world.terrain.stream(q)
	world.stream([q], -1.0)
	world.update_colliders([p.global_position])
	for i in 16: await physics_frame
	p.parked = true
	var origin: Vector3 = p.global_position
	var trap := _block("p19_trap", origin + Vector3.UP * 1.2, Vector3(5.0, 2.4, 5.0))
	main.add_child(trap)
	for i in 2: await physics_frame
	p.parked = false
	var manual: bool = main.recover_stuck()
	for i in 12: await physics_frame
	var clear: bool = manual and Vector2(p.global_position.x, p.global_position.z).distance_to(q) >= 3.0 and _supported(main, p)
	trap.queue_free()
	await physics_frame
	var idle_at: Vector2 = Vector2(p.global_position.x, p.global_position.z)
	for i in ceili(2.3 * Engine.physics_ticks_per_second): await physics_frame
	var idle: bool = idle_at.distance_to(Vector2(p.global_position.x, p.global_position.z)) < 0.35 and float(p.get("_blocked_move_s")) == 0.0
	var forward: Vector3 = -p.global_basis.z
	var wall := _block("p19_wall", p.global_position + forward * 1.15 + Vector3.UP * 1.2,
		Vector3(5.0, 2.4, 0.65), p.global_basis)
	main.add_child(wall)
	var wall_at: Vector2 = Vector2(p.global_position.x, p.global_position.z)
	Input.action_press("move_forward")
	for i in ceili(3.2 * Engine.physics_ticks_per_second): await physics_frame
	Input.action_release("move_forward")
	var automatic: bool = wall_at.distance_to(Vector2(p.global_position.x, p.global_position.z)) > 1.5 and main.get("msg") == "Moved to clear ground nearby."
	var ok: bool = clear and idle and automatic and _supported(main, p)
	print("UNSTUCK %s manual=%s clear=%s idle=%s automatic=%s support=%s from=%s to=%s" % [
		"PASS" if ok else "FAIL", manual, clear, idle, automatic, _supported(main, p), origin.snappedf(0.1), p.global_position.snappedf(0.1)])
	quit(0 if ok else 1)
