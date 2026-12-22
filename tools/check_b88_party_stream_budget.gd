extends SceneTree
# Exercise the actual World policy with deterministic scene readiness. No city
# regeneration, cache writes, hardware spoofing or real user data is involved.
class TestEnv extends Node:
	var recommended := true
	func party_auto_profile() -> bool: return recommended
class TestParty extends Node:
	var state := {"kind":"greenville_race","phase":"playing","round":1}
	var preparing := false
	func preparing_round() -> bool: return preparing
class TestHost extends Node3D:
	var env: Node
	var party_session := true
	var begin_pending := false
	var travel_pending := false
	var people: Array = []
	func local_riders() -> Array: return people
var failures := 0
var checks := 0
func _initialize(): call_deferred("run")
func check(ok: bool, label: String):
	checks += 1
	if not ok: failures += 1
	print("B88_PARTY_STREAM ","PASS " if ok else "FAIL ",label)
func run():
	for node in root.get_children(): node.process_mode = Node.PROCESS_MODE_DISABLED
	Engine.max_fps = 60
	load("res://world/quiet.gd").off = true  # every picture alike: this check is about the Party allowance
	var host := TestHost.new(); host.name = "StreamFixture"; root.add_child(host)
	host.env = TestEnv.new(); host.add_child(host.env)
	var party := TestParty.new(); party.name = "Party"; host.add_child(party)
	# Load after autoload registration so actual World telemetry bindings exist.
	var fixture := GDScript.new()
	fixture.source_code = """extends "res://world/world_builder.gd"
var probes: Array = []
var missing_after := INF
func ring_progress(xz: Vector2, radius := 450.0, glbs := true) -> float:
	probes.append({"at":xz,"radius":radius,"glbs":glbs})
	return 0.5 if xz.x >= missing_after else 1.0
"""
	if fixture.reload() != OK: quit(2); return
	var world: Node3D = fixture.new(); world.async_boot = true; host.add_child(world)
	world._hurry_left = 10
	for i in 6:
		var rider := CharacterBody3D.new(); host.add_child(rider); rider.position = Vector3(i * 200,0,0)
		host.people.append(rider)
	check(world._stream_frame_budget(0.01) == 1.0 and world.party_stream_metrics.local_views == 6,"all six ready human views permit the one-ms background allowance")
	check(world.probes.size() == 6 and world.probes.all(func(p):return p.radius == 160 and p.glbs),"every local view checks nearby authored visuals and terrain")
	var before: int = world.probes.size()
	world._stream_frame_budget(0.1)
	check(world.probes.size() == before,"spatial readiness is cached between quarter-second checks")
	world.missing_after = 900
	check(world._stream_frame_budget(0.26) == 4.0 and not world._party_stream_ready,"one incomplete local view restores normal urgent streaming")
	world.missing_after = INF
	host.people.resize(1)
	world._walk_q.append({"k":Vector2i.ZERO})
	check(world._stream_frame_budget(0.01) == 4.0,"unfinished nearby sidewalk collision retains urgent streaming")
	world._walk_q.clear()
	world._dt_fill_q.append([Vector2i.ZERO,null,0,null])
	check(world._stream_frame_budget(0.26) == 4.0,"unfinished nearby downtown buildings retain urgent streaming")
	world._dt_fill_q.clear()
	host.people[0].velocity = Vector3(20,0,0)
	check(world._stream_frame_budget(0.26) == 1.0,"completed nearby geometry permits background work")
	check(world.probes[-1].at == Vector2(15,0),"moving riders also check a short forward scenery lead")
	world.missing_after = 10
	check(world._stream_frame_budget(0.26) == 4.0,"incomplete scenery ahead retains urgent work before the rider arrives")
	world.missing_after = INF
	world._stream_frame_budget(0.26)
	host.people[0].position.x = 1200
	world.missing_after = 1100
	check(world._stream_frame_budget(0.001) == 4.0,"a recovery teleport invalidates cached readiness without waiting")
	world.missing_after = INF
	for kind in world.PARTY_COLLISION_STAGES:
		party.state.kind = kind; party.state.round += 1
		check(world._stream_frame_budget(0.01) == 1.0,"round-owned collision supports the policy: " + kind)
	party.state.kind = "manhunt"
	check(world._stream_frame_budget(0.001) == 4.0,"Downtown Chase keeps normal city collision streaming")
	party.state.kind = "greenville_race"; party.state.phase = "countdown"
	check(world._stream_frame_budget(0.001) == 4.0,"countdown retains the original preparation allowance")
	party.state.phase = "playing"; party.preparing = true
	check(world._stream_frame_budget(0.001) == 4.0,"covered round preparation retains normal work")
	party.preparing = false; world.pump_budget_ms = 24.0
	check(world._stream_frame_budget(0.001) == 24.0,"loading screens keep their larger streaming allowance")
	world.pump_budget_ms = 2.0; world._stream_frame_budget(0.26)
	host.env.recommended = false
	check(world._stream_frame_budget(0.001) == 4.0,"explicit Native or another device/profile restores immediately")
	host.env.recommended = true; world._stream_frame_budget(0.26)
	host.party_session = false
	check(world._stream_frame_budget(0.001) == 4.0 and not world._party_stream_ready,"return to Story restores the normal allowance and clears cached eligibility")
	host.party_session = true; host.begin_pending = true
	check(world._stream_frame_budget(0.001) == 4.0,"a pending mode transition cannot use stale Party readiness")
	host.begin_pending = false; host.travel_pending = true
	check(world._stream_frame_budget(0.001) == 4.0,"travel retains its normal work budget")
	host.travel_pending = false; party.state.phase = "results"
	check(world._stream_frame_budget(0.001) == 4.0,"results release the runtime profile immediately")
	party.state.phase = "playing"; host.people.clear()
	check(world._stream_frame_budget(0.001) == 4.0,"no local gameplay view never grants a reduced allowance")
	check(world._hurry_left == 10 and world.pump_budget_ms == 2.0,"the policy preserves queue urgency and the caller's streaming setting")
	print("B88_PARTY_STREAM_RESULT checks=",checks," failures=",failures)
	host.free(); quit(int(failures > 0))
