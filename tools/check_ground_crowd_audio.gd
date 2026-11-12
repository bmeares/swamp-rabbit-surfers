extends SceneTree
# Actual physics contact and playback under isolated user:// (tools/run_check.sh).
class Rider extends CharacterBody3D:
	var mode := "bike"
	var speed := 7.0
	var throttle := 1.0
	var sprinting := false
	var stamina := 1.0
	var fuel := 1.0
	var thr := 0.0
	var parked := false
	var carried_by: Node
	const MODES := {"bike":{"speed":9.0}}
class World extends Node3D:
	var landmarks := {}
	var jets := []
	var market_tents := []
class Host extends Node:
	var wildlife: Node
var fails := 0
func _initialize(): call_deferred("run")
func ok(value: bool, label: String):
	print("GROUND_CROWD_AUDIO ", "PASS " if value else "FAIL ", label)
	if not value: fails += 1
func silent(a) -> bool:
	for name in a.GROUND_RIDER_LOOPS:
		if a.loops[name].playing or a.loop_w[name] != 0.0 or a.loop_db[name] > -79.0: return false
	return true
func run():
	await process_frame
	for node in root.get_children(): node.set_process(false)
	var a = root.get_node("Audio")
	var world := World.new()
	root.add_child(world)
	var floor_body := StaticBody3D.new()
	floor_body.name = "Asphalt"
	var floor_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(100,1,100)
	floor_shape.shape = box
	floor_body.position.y = -0.5
	floor_body.add_child(floor_shape)
	world.add_child(floor_body)
	var p := Rider.new()
	var collider := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.0
	collider.shape = capsule
	collider.position.y = 0.5
	p.add_child(collider)
	p.position.y = 0.1
	world.add_child(p)
	await physics_frame
	for i in 12:
		await physics_frame
		p.velocity = Vector3(0,-2,0)
		p.move_and_slide()
		a._rider(p,1.0/60.0)
		a._loops(1.0/60.0)
	ok(p.is_on_floor(),"real rider makes floor contact")
	ok(a.loops.tire_asphalt.playing and a.loops.chain_pedal_loop.playing,"moving grounded bike plays tire and chain streams")
	p.throttle = 0.0
	a._rider(p,0.1)
	a._loops(0.1)
	ok(a.loops.freehub_click_loop.playing,"grounded coasting starts actual freehub playback")
	# Include an outgoing surface crossfade: every residual surface must stop on takeoff.
	a.loop_db.tire_grass = -12.0
	a._loops(0.1)
	ok(a.loops.tire_grass.playing,"outgoing grass surface has real playback before takeoff")
	await physics_frame
	p.velocity = Vector3(0,7,0)
	p.move_and_slide()
	a._rider(p,1.0/60.0)
	a._loops(1.0/60.0)
	ok(not p.is_on_floor() and silent(a),"takeoff stops all tire chain and freehub playback immediately and resets fades")
	ok(a.ring_bell(p),"bike bell remains available in the air")
	# 5c08ba0 (Oct 2026) retired the rider breathing loops; the bell above is the airborne feedback that remains.
	ok(not a.loops.has("breath_normal_loop") and not a.loops.has("breath_hard_loop"),"retired breathing loops are not recreated")
	p.throttle = 1.0
	for i in 120:
		await physics_frame
		p.velocity.y -= 12.0/60.0
		p.move_and_slide()
		a._rider(p,1.0/60.0)
		a._loops(1.0/60.0)
		if p.is_on_floor(): break
	ok(p.is_on_floor() and a.loops.tire_asphalt.playing,"landing resumes actual tire playback")
	p.parked = true
	a._rider(p,1.0/60.0)
	a._loops(1.0/60.0)
	ok(p.is_on_floor() and silent(a),"parked rider with stale floor contact stays silent")
	p.parked = false
	p.carried_by = world
	a._rider(p,1.0/60.0)
	a._loops(1.0/60.0)
	ok(silent(a),"carried rider with stale floor contact stays silent")
	p.carried_by = null
	a._rider(p,0.1)
	a._loops(0.1)
	a._rider_off()
	ok(silent(a),"rider removal immediately stops ground playback")
	# Real legacy crowd sources must stop; current emitters must not create replacements.
	var legacy := AudioStreamPlayer.new()
	legacy.stream = a.stream("crowd_stadium")
	world.add_child(legacy)
	legacy.play()
	a.beds.crowd_stadium = legacy
	a.gains.crowd_stadium = 1.0
	a.target.crowd_stadium = 1.0
	ok(legacy.playing,"legacy stadium crowd stream really plays before removal")
	a._fade_beds(0.01)
	ok(not legacy.playing and a.gains.crowd_stadium == 0.0,"stadium ambient crowd stops immediately without a four-second fade")
	var old_point := AudioStreamPlayer3D.new()
	old_point.stream = a.stream("market_crowd_distant")
	world.add_child(old_point)
	a._pts.append(old_point)
	old_point.play()
	a._stop_crowd_ambience()
	ok(not old_point.playing,"already-playing market source stops")
	a._world = world
	var playground := Node3D.new()
	world.add_child(playground)
	world.landmarks.unity_park_playground = playground
	var tent := Node3D.new()
	world.add_child(tent)
	world.market_tents.append(tent)
	a._points({"hour":12.0,"season":"summer"},Vector3.ZERO)
	ok(tent.get_node_or_null("audio_market") == null and playground.get_child_count() == 0,"market and playground do not spawn ambient crowd sources")
	var host := Host.new()
	root.add_child(host)
	a._people(host,{"hour":12.0},Vector3.ZERO)
	ok(a.get_node_or_null("audio_people") == null and a.murmur_w == 0.0,"downtown does not create a murmur bed")
	var human_events := []
	for tick in 120:
		human_events.append_array(a.people_tick(float(tick)*10.0,12.0,[[Vector3.ZERO,8]],[Vector3.ZERO],[],true))
	ok(human_events.is_empty(),"ambient human chatter and laugh scheduling stays off")
	var events = root.get_node("Events")
	var festival := AudioStreamPlayer3D.new()
	festival.stream = a.stream("market_crowd_distant")
	world.add_child(festival)
	festival.play()
	events._bed = festival
	events._festival_ambience()
	ok(events.BEDS.is_empty() and not festival.playing,"all festival ambient crowd beds remain disabled and old playback stops")
	var music = a.music
	var cheer := AudioStreamPlayer.new()
	cheer.stream = a.stream("parade_crowd_cheer")
	world.add_child(cheer)
	cheer.play()
	music.cheer = cheer
	music._cheer_want = -8.0
	music._cheer_tick(0.01)
	ok(not cheer.playing and music._cheer_db == -80.0,"parade crowd cheer stops immediately")
	ok(a.stream("bicycle_bell") != null and ResourceLoader.exists(music.STORY_DIR + "holiday_parade.ogg"),"bell and parade music assets remain available")
	for scene_path in ["res://content/story_parade.gd","res://content/mission_batting.gd"]:
		var script: Script = load(scene_path)
		ok(script != null and script.can_instantiate() and not script.get_script_property_list().any(func(prop): return prop.name == "cheers"),"%s no longer allocates a crowd cheer player" % scene_path.get_file())
	world.free()
	host.free()
	print("GROUND_CROWD_AUDIO failures=",fails)
	quit(1 if fails else 0)
