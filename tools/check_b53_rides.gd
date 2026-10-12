extends SceneTree
var failures := 0
func check(ok: bool, message: String):
	print("B53RIDES ","PASS " if ok else "FAIL ",message)
	if not ok: failures += 1
func _initialize(): call_deferred("run")
func run():
	var pl = load("res://player/player.gd")
	if pl == null: quit(1); return
	var picker = load("res://ui/vehicle_selector.gd")
	check(picker.NAMES.get("bmx")=="BMX" and picker.NAMES.get("longboard")=="Longboard","picker labels expose both new rides")
	check(pl.MODES.longboard.accel < pl.MODES.bmx.accel and pl.MODES.longboard.turn < pl.MODES.bmx.turn,"distinct acceleration and carving / freestyle steering")
	var coast := 10.0
	for i in 120: coast = move_toward(coast,0,pl.drive_acceleration("longboard",5,0,coast,0)/60)
	check(coast>8 and coast<9,"longboard carries momentum after two seconds without throttle")
	check(pl.drive_acceleration("longboard",5,-1,10,-3.3)==10,"longboard reverse input brakes decisively")
	var kick_clear := true
	for i in 101:
		var foot: Vector3 = pl.NEW_RIDES.board_kick(i/100.0)
		if foot.y<.21: kick_clear = kick_clear and foot.x<-.30
	check(kick_clear and pl.NEW_RIDES.board_kick(0)==pl.NEW_RIDES.board_kick(1),"kick foot clears deck before dropping and loops without a snap")
	for mode in ["longboard","bmx"]:
		check(mode in pl.SPRINT_MODES and mode in pl.HOP_MODES and pl.CAM_DIST.has(mode) and pl.LEAN_MAX.has(mode),mode+" sprint, hops, camera and lean")
		for build in ["male","female"]:
			var p = pl.new()
			p.coop_index=1
			p.mode=mode
			p.appearance=pl.normalize({"build":build,"outfit":"casual"})
			root.add_child(p)
			p.set_physics_process(false)
			check(p.visual.find_children("RideWheel*","Node3D",true,false).size()==(4 if mode=="longboard" else 2),mode+" wheel geometry "+build)
			var contact_ok := true
			for wheel in p.visual.find_children("RideWheel*","Node3D",true,false):
				var tire: MeshInstance3D = wheel if wheel is MeshInstance3D else wheel.find_child("Tire",true,false)
				var bounds := tire.mesh.get_aabb()
				var bottom := INF
				for corner in 8: bottom = minf(bottom,(tire.global_transform*bounds.get_endpoint(corner)).y)
				contact_ok = contact_ok and absf(bottom)<.002
			check(contact_ok,mode+" visible wheels touch ground "+build)
			if mode=="bmx": check(not p.visual.get_node("CycleHeadlight").visible and not p.visual.get_node("CycleTaillight").visible,"BMX lamps stay off in daylight")
			# Party round changes rebuild the rider, so the first live tick has no clip yet.
			p.set_multiplayer_authority(2)
			p.on_roof = true
			p.speed = 8.0
			p.throttle = 1.0
			p.rider_anim.stop()
			check(p.rider_anim.current_animation=="",mode+" starts transition with no current animation "+build)
			p._animate(1.0/60)
			check(p.rider_anim.current_animation=="ride/drive",mode+" first live tick starts drive clip safely "+build)
			p.rider_anim.seek(.25*p.rider_anim.current_animation_length,true)
			p._animate(1.0/60)
			check(absf(p.rider_anim.current_animation_position-.25*p.rider_anim.current_animation_length)<.001,mode+" continuing clip keeps cadence through blend "+build)
			p.appearance = pl.normalize({"build":build,"outfit":"casual","gear":{"trailkit":"trailkit_firefly_wings"}})
			check(p.rider_anim.current_animation=="",mode+" wardrobe rebuild has no current animation "+build)
			p._animate(1.0/60)
			check(p.rider_anim.current_animation=="ride/drive",mode+" wardrobe rebuild safely resumes riding "+build)
			check(p.rider_anim.has_animation("ride/drive") and p.rider_anim.has_animation("ride/coast"),mode+" IK clips "+build)
			for clip in ["ride/drive","ride/coast"]:
				p.rider_anim.play(clip)
				var finite := true
				var lengths_ok := true
				for phase in [0.0,.25,.5,.75]:
					p.rider_anim.seek(phase*p.rider_anim.current_animation_length,true)
					p.rider_skel.force_update_all_bone_transforms()
					if mode=="longboard" and clip=="ride/drive" and phase==.25:
						var kick: Vector3 = p.rider_skel.get_bone_global_pose(p.rider_skel.find_bone("foot.R")).origin
						check(kick.x<-.30 and kick.y<.09,"posed kick foot reaches pavement outside deck "+build)
					for i in p.rider_skel.get_bone_count():
						finite = finite and p.rider_skel.get_bone_global_pose(i).origin.is_finite()
					for side in ["L","R"]:
						for pair in [["thigh","shin"],["shin","foot"],["upper_arm","forearm"],["forearm","hand"]]:
							var a: int = p.rider_skel.find_bone(pair[0]+"."+side)
							var b: int = p.rider_skel.find_bone(pair[1]+"."+side)
							var original: float = p.rider_skel.get_bone_global_rest(a).origin.distance_to(p.rider_skel.get_bone_global_rest(b).origin)
							var posed: float = p.rider_skel.get_bone_global_pose(a).origin.distance_to(p.rider_skel.get_bone_global_pose(b).origin)
							lengths_ok = lengths_ok and absf(original-posed)<.003
				check(lengths_ok,mode+" IK preserves limb lengths "+clip+" "+build)
				check(finite,mode+" finite IK "+clip+" "+build)
			p.free()
	print("B53RIDES DONE failures=",failures)
	quit(1 if failures else 0)
