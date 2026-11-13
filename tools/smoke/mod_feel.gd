extends RefCounted
class ShootoutHost extends Node:
	var state: Dictionary={"round":1}
	func _ground(at: Vector2) -> Vector3:return Vector3(at.x,0,at.y)
	func _authority() -> bool:return false
# b40 FEEL (docs/CHECKPOINT-b40-feel.md), pure data, no world: the calm caps on lean / FOV kick / squash, brick footsteps
# wired and present, the settings defaults (hold sprint, motion on), and the falls roar reaching further than the river.
# The movement itself (coyote, buffer, lean, squash, FOV, toggle sprint) is game/player/tests/check_b40_feel.gd (4 s).

func run(s) -> void:
	var local_seats: Script=load("res://coop/seat_limits.gd")
	var coop_probe: Node=load("res://coop/coop.gd").new()
	var panes: Array=coop_probe._rects(12,Vector2(1280,800))
	s.check(local_seats.MAX_PLAYERS==12 and local_seats.COLORS.size()==12 and panes.size()==12 and panes.all(func(rect):return Rect2(0,0,1280,800).encloses(rect)),"twelve player seats have distinct colours and twelve on-screen split panes")
	coop_probe.free()
	var service = load("res://crowd/service_closure.gd")
	var hold: Dictionary = service.advance(20.0,200.0,300.0,[[60.0,140.0]])
	var waiting: Dictionary = service.advance(hold.s,200.0,300.0,[[60.0,140.0]],true)
	var reopening: Dictionary = service.advance(hold.s,1.0,300.0,[],true)
	var wrap: Dictionary = service.advance(295.0,100.0,300.0,[[0.0,60.0]])
	s.check(hold.held and hold.s<60.0 and waiting.held and waiting.s==hold.s and not reopening.held and wrap.held and wrap.s<300.0, "bus/trolley service holds before closures, including wrap and large steps, until reopening")
	var PL = load("res://player/player.gd")
	var movement_probe: Node=PL.new()
	var movement_sync: SceneReplicationConfig=movement_probe.get_node("Sync").replication_config
	s.check(movement_sync.has_property(NodePath(".:motion_hint")) and movement_sync.has_property(NodePath(".:_dive_t")) and movement_sync.has_property(NodePath(".:_dive_floor_time")) and PL.DIVE_SLIDE<=.6, "co-op movement carries grounded/contact phases and dive slide recovery stays brief")
	movement_probe.free()
	# Structural release guard; the focused ragdoll check exercises real solver
	# contacts, falls, recovery, network timing and six simultaneous characters.
	var physical_character: Node3D=PL.new()
	s.root.add_child(physical_character)
	physical_character.set_physics_process(false)
	physical_character.party_stats={"hops":1}
	var ragdoll=load("res://party/physical_ragdoll.gd")
	ragdoll.sync(physical_character)
	var body: Node=ragdoll.find_pose(physical_character)
	var body_ids: Array=body.bodies.map(func(part):return part.get_instance_id()) if body else []
	var physical_ok: bool=body!=null and body.bodies.size()==11 and body.joints.size()==10 and body.contacts_valid() and body.bodies.all(func(part):return part is RigidBody3D and not part.freeze and part.collision_layer==0)
	if body:body.activate("dive",Vector2(0,-8),.6)
	s.check(physical_ok and body.state=="dive" and body.bodies.map(func(part):return part.get_instance_id())==body_ids and not physical_character.visual.visible, "Party characters retain eleven active physical segments and ten joints through a dive")
	physical_character.party_stats={}
	ragdoll.sync(physical_character)
	s.check(ragdoll.find_pose(physical_character)==null and physical_character.visual.visible, "leaving Party removes the physical rig and restores the normal character")
	var preparation_host:=ShootoutHost.new()
	var shootout=load("res://party/ground_shootout.gd").new(preparation_host)
	shootout.prepare_rider(physical_character,{})
	ragdoll.sync(physical_character)
	var stable_visual: Node=physical_character.visual
	var stable_skeleton: Node=physical_character.rider_skel
	var stable_body: Node=ragdoll.find_pose(physical_character)
	var stable_tool: Node=physical_character.get_node("PartyToy")
	for tick in 12:
		shootout.prepare_rider(physical_character,{})
		ragdoll.sync(physical_character)
	s.check(is_instance_valid(stable_visual) and physical_character.visual==stable_visual and physical_character.rider_skel==stable_skeleton and ragdoll.find_pose(physical_character)==stable_body and physical_character.get_node("PartyToy")==stable_tool, "shootout preparation retains live visuals, skeleton, tool and physical rig across physics ticks")
	physical_character.party_stats={};ragdoll.sync(physical_character)
	stable_tool.free();preparation_host.free()
	physical_character.mode="bike"
	physical_character._post_visual(0)
	physical_character.knock(Vector2(3,0))
	var story_contact: Node=physical_character.get_node("RideContact")
	story_contact._process(0)
	s.check(physical_character.knock_t>0 and ragdoll.find_pose(physical_character).get_script()==load("res://party/bonk_pose.gd"), "Story bike impacts retain their temporary tumble without invoking the Party crank solver")
	physical_character.free()
	var scooter: Node3D=PL.new()
	scooter.mode="scooter";s.root.add_child(scooter);scooter.set_physics_process(false)
	var scooter_grips: bool=scooter.rider_anim.has_animation("ride/coast") and scooter.rider_anim.has_animation("ride/drive")
	if scooter_grips:
		scooter.rider_anim.play("ride/coast");scooter.rider_anim.advance(0)
		for side in ["L","R"]:
			var sk: Skeleton3D=scooter.rider_skel
			var hand: Transform3D=sk.global_transform*sk.get_bone_global_pose(sk.find_bone("hand."+side))
			var grip: Vector3=Vector3.INF
			for part in scooter.visual.get_node("NewRide").get_children():
				if str(part.name).begins_with("Grip") and part.position.x*(1 if side=="L" else -1)>0:grip=part.global_position;break
			scooter_grips=scooter_grips and (hand.origin+hand.basis.y*.045).distance_to(grip)<.025
	s.check(scooter_grips,"scooter coast and push clips keep authored hands on the actual handle grips")
	scooter.free()
	var A = load("res://audio/audio.gd")
	s.check(A.EVENT_VOICE_LIMITS.get("party_blaster_pew",99)==2 and A.event_priority("party_tag")>A.event_priority("party_blaster_pew"), "full-couch blaster volleys stay bounded below scoring feedback")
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
