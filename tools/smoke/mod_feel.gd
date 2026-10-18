extends RefCounted
# b40 FEEL (docs/CHECKPOINT-b40-feel.md), pure data, no world: the calm caps on lean / FOV kick / squash, brick footsteps
# wired and present, the settings defaults (hold sprint, motion on), and the falls roar reaching further than the river.
# The movement itself (coyote, buffer, lean, squash, FOV, toggle sprint) is game/player/tests/check_b40_feel.gd (4 s).

func run(s) -> void:
	var service = load("res://crowd/service_closure.gd")
	var hold: Dictionary = service.advance(20.0,200.0,300.0,[[60.0,140.0]])
	var waiting: Dictionary = service.advance(hold.s,200.0,300.0,[[60.0,140.0]],true)
	var reopening: Dictionary = service.advance(hold.s,1.0,300.0,[],true)
	var wrap: Dictionary = service.advance(295.0,100.0,300.0,[[0.0,60.0]])
	s.check(hold.held and hold.s<60.0 and waiting.held and waiting.s==hold.s and not reopening.held and wrap.held and wrap.s<300.0, "bus/trolley service holds before closures, including wrap and large steps, until reopening")
	var PL = load("res://player/player.gd")
	var A = load("res://audio/audio.gd")
	var FEEL = load("res://player/feel_prefs.gd")
	var mission_audio:Dictionary=s.raw("res://assets/v3/audio/missions/manifest.json")
	var loop:AudioStream=load("res://assets/v3/audio/missions/gymnopedie.ogg")
	s.check(absf(loop.get_length()-230.4)<.05 and FileAccess.get_sha256("res://assets/v3/audio/missions/gymnopedie.ogg")==mission_audio.gymnopedie.encoded_sha256, "Ben Lord's full replacement recording matches the audio manifest")
	var contact=load("res://player/vehicle_contact.gd")
	s.check(not contact.overlaps_height(0,10,1.55) and not contact.overlaps_height(10,0,1.55) and contact.overlaps_height(10,10,1.55), "Vehicle contact separates bridge decks from the trail below")
	var fixture:=Node3D.new()
	s.root.add_child(fixture)
	var tag:=Label3D.new()
	tag.text="Main Street"
	tag.modulate.a=0.0
	tag.visible=false
	fixture.add_child(tag)
	var emitter:=CPUParticles3D.new()
	emitter.mesh=QuadMesh.new()
	emitter.emitting=false
	fixture.add_child(emitter)
	var warm=load("res://world/pipeline_warmup.gd")
	var wildlife=load("res://world/wildlife.gd")
	s.check(wildlife._dog_near(Vector3(1000,0,0),[Vector3.ZERO,Vector3(1001,0,0)],140.0) and not wildlife._dog_near(Vector3(1000,0,0),[Vector3.ZERO],180.0), "dog simulation includes split-screen observers and skips distant owners")
	var story_warm=load("res://world/story_pipeline_warmup.gd")
	s.check(not story_warm.enabled({"new_slot":true},true) and story_warm.enabled({"new_slot":true},false) and not story_warm.enabled({"new_slot":true,"free_play":true},false), "Android startup prepares the local view without touring the first mission route")
	var tags: Array=warm._collect(fixture)
	s.check(tags.size()==2 and tags.any(func(row): return row[0]=="label") and tags.any(func(row): return row[0]=="particles"), "graphics preparation includes hidden labels and inactive particle effects")
	fixture.free()
	var lean_ok := true
	for m in PL.LEAN_MAX:
		lean_ok = lean_ok and float(PL.LEAN_MAX[m]) <= 16.0
	s.check(lean_ok and PL.FOV_KICK <= 8.0 and PL.SQUASH_MAX <= 0.15 and PL.CAM_ROLL <= 0.25, "feel stays calm: lean <= 16 deg, FOV kick %.0f deg, squash %.0f %%, camera roll x%.2f" % [PL.FOV_KICK, PL.SQUASH_MAX * 100.0, PL.CAM_ROLL])
	s.check(PL.COYOTE > 0.0 and PL.COYOTE <= 0.2 and PL.JUMP_BUFFER > 0.0 and PL.JUMP_BUFFER <= 0.2, "coyote %.2f s and jump buffer %.2f s" % [PL.COYOTE, PL.JUMP_BUFFER])
	var st: Dictionary = A.rider_state({"mode": "walk", "speed": 3.0, "top": 4.8, "throttle": 1.0, "sprinting": false, "stamina": 1.0, "floor": true, "surface": "brick"})
	var files := true
	for i in 4:
		files = files and ResourceLoader.exists("res://assets/v2/audio/step_brick_%d.ogg" % (i + 1))
	s.check(st.step == "brick" and files and "brick" in A.SURFACES, "brick footsteps: walking on brick plays step_brick (4 variants present)")
	s.check(A.STEP.get("mulch", "") == "gravel" and A.TIRE.has("brick"), "leaf litter crunches, brick has its own tyre roll")
	var near: Dictionary = A.water({"falls_m": 60.0, "river_m": 1e9})
	var far: Dictionary = A.water({"falls_m": A.FALLS_FAR_M, "river_m": 1e9})
	s.check(near.river_falls_far > 0.05 and far.values().max() == 0.0, "falls roar audible at 60 m (%.2f), silent from %.0f m" % [near.river_falls_far, A.FALLS_FAR_M])
	s.check(load("res://camera/speed_lines.gd") != null and load("res://player/hop_puff.gd") != null and not FEEL.reduce_motion() and not FEEL.sprint_toggle(), "speed lines + hop puff load; defaults: hold to sprint, motion effects on")
