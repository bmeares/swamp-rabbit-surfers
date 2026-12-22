# b52 JETFX: the jetpack shows flames (player/jet_flame.gd) while thrusting, shrinks to a pilot / nothing without
# thrust, goes out on landing, while parked and on a mode change; local co-op riders and online (remote) riders burn
# from the synced player.jet_fire. Exit 0 = pass.
# Run: XDG_DATA_HOME=$(mktemp -d /tmp/srs-data.XXXXXX) godot --headless --path game --fixed-fps 60 -s ../tools/check_b52_jetfx.gd
extends SceneTree
var fails := 0

func ok(c: bool, what: String):
	print(("PASS " if c else "FAIL ") + what)
	if not c: fails += 1

func frames(n: int):
	for i in n: await physics_frame

func fl(p: Node) -> Node3D:
	var f := p.find_children("JetFlame", "", true, false)
	return f[0] if f.size() == 1 else null

func burning(p: Node) -> bool:
	var f := fl(p)
	return f != null and f.flame.visible and f.flame.is_visible_in_tree()

func spawn(n: String, coop := 0) -> CharacterBody3D:
	var p: CharacterBody3D = load("res://player/player.gd").new()
	p.name = n
	if coop > 0:
		p.coop_index = coop
		p.input_prefix = "p%d_" % coop
	root.add_child(p)
	p.free_play = false
	return p

func _initialize():
	var floor := StaticBody3D.new()
	var s := CollisionShape3D.new()
	s.shape = WorldBoundaryShape3D.new()
	floor.add_child(s)
	root.add_child(floor)
	for a in ["jump"]:
		if not InputMap.has_action("p2_" + a):
			InputMap.add_action("p2_" + a)
	var p := spawn("1")
	await frames(10)
	var sync: MultiplayerSynchronizer = p.get_node("Sync")
	ok(sync.replication_config.has_property(NodePath(".:jet_fire")), "jet_fire is replicated")
	p.mode = "jetpack"
	await frames(5)
	ok(fl(p) != null, "one JetFlame on the jetpack (%d)" % p.find_children("JetFlame", "", true, false).size())
	ok(not burning(p), "no flame standing on the ground")
	Input.action_press("jump")
	await frames(40)
	ok(p.jet_fire == 1.0 and burning(p) and fl(p).level > 0.9 and fl(p).embers.emitting, "thrusting: full flame + embers (level %.2f, y %.1f)" % [fl(p).level, p.global_position.y])
	var tris: int = fl(p).flame.mesh.get_faces().size() / 3
	print("flame mesh: %d tris, 1 surface" % tris)
	Input.action_release("jump")
	await frames(20)
	ok(p.jet_fire < 0.2 and fl(p).level < 0.3 and not fl(p).embers.emitting, "released in the air: pilot only (fire %.2f level %.2f)" % [p.jet_fire, fl(p).level])
	await frames(180)
	ok(p.is_on_floor() and not burning(p), "landed: flame out")
	Input.action_press("jump")
	await frames(30)
	ok(burning(p), "relit")
	p.parked = true
	await frames(30)
	ok(not burning(p), "parked (cutscene / seat): flame out")
	p.parked = false
	Input.action_release("jump")
	p.mode = "walk"
	await frames(5)
	ok(fl(p) == null, "mode change: flame node gone")
	# local co-op rider 2: its own action prefix
	var p2 := spawn("2", 2)
	await frames(5)
	p2.mode = "jetpack"
	await frames(5)
	Input.action_press("p2_jump")
	await frames(30)
	ok(burning(p2) and p2.global_position.y > 0.5, "co-op rider 2 thrusts and burns")
	Input.action_release("p2_jump")
	# online peer: not this instance's authority, driven only by the replicated jet_fire
	var r := spawn("777")
	await frames(5)
	ok(not r.is_multiplayer_authority(), "remote rider is not ours")
	r.mode = "jetpack"
	await frames(5)
	r.jet_fire = 1.0
	await frames(20)
	ok(burning(r), "remote rider burns from synced jet_fire")
	r.jet_fire = 0.0
	await frames(20)
	ok(not burning(r), "remote rider out when jet_fire 0")
	# b52 CARRY (player/carry.gd): rider 2 holds on to rider 1's jetpack, flies along, lets go; then rides in the trishaw
	for a2 in ["use", "jump", "dive"]:
		if not InputMap.has_action("p2_" + a2): InputMap.add_action("p2_" + a2)
	if not InputMap.has_action("use"): InputMap.add_action("use")
	p.add_to_group("coop_riders")
	p2.add_to_group("coop_riders")
	p.mode = "jetpack"
	p2.mode = "walk"
	await frames(60)
	p2.global_position = p.global_position + Vector3(1.0, 0, 0)
	await frames(2)
	Input.action_press("p2_use")
	await frames(2)
	Input.action_release("p2_use")
	ok(p2.carried_by == p and p.carrying == p2 and p2.parked, "P2 holds on to P1's jetpack")
	var y0 := p.global_position.y
	Input.action_press("jump")
	await frames(60)
	Input.action_release("jump")
	ok(p.global_position.y > y0 + 1.0 and p2.global_position.distance_to(p.global_position + p.global_basis * Vector3(0, -1.15, 0.12)) < 0.2, "both fly (P1 +%.1f m, P2 hangs below)" % (p.global_position.y - y0))
	Input.action_press("p2_jump")
	await frames(2)
	Input.action_release("p2_jump")
	await frames(120)
	ok(p2.carried_by == null and not p2.parked and p.carrying == null, "P2 lets go")
	await frames(120)
	p.mode = "trishaw"
	await frames(10)
	p2.global_position = p.global_position + Vector3(1.0, 0, 0)
	await frames(2)
	Input.action_press("p2_use")
	await frames(2)
	Input.action_release("p2_use")
	ok(p2.carried_by == p and p2.hold_clip == "sit", "P2 sits in P1's trishaw")
	var s0 := p.global_position
	Input.action_press("move_forward")
	await frames(90)
	Input.action_release("move_forward")
	ok(p.global_position.distance_to(s0) > 2.0 and p2.global_position.distance_to(p.global_position) < 2.0, "P2 rides along (%.1f m)" % p.global_position.distance_to(s0))
	Input.action_press("p2_dive")  # in the seat X, Y and A are for ringing, waving and picking (coop/seat.gd)
	await frames(2)
	Input.action_release("p2_dive")
	await frames(5)
	ok(p2.carried_by == null and not p2.parked, "P2 hops out")
	print("JETFX %s" % ("PASS" if fails == 0 else "FAIL %d" % fails))
	quit(1 if fails else 0)
