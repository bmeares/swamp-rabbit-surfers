extends SceneTree
# Native actual-world comparison; run separately with --camera=shared and --camera=split.
# Keep identical quality/window/loadouts. Synthetic controllers and stationary players are explicit.
# godot --path game --resolution 1920x1080 -s ../tools/render_party_six.gd -- --shots=/absolute/path --quality=Basic
var host: Node
var world: Node
var party: Node
var shots := ""
var quality := "Basic"
var samples_seconds := 6.0
var camera_mode := "shared"
var failures := 0
var _live_times: Array[float]=[]
var _live_previous:=0
func _record_live_frame():
	var now:=Time.get_ticks_usec()
	_live_times.append((now-_live_previous)/1000.0)
	_live_previous=now
func verify(condition: bool, message: String):
	print(("PASS " if condition else "FAIL ")+message)
	if not condition: failures+=1
var live_seconds := 8.0
var feature_loadouts := false
var evidence := {"synthetic_controllers":true,"stationary_riders":true,"modes":{}}
func viewport_evidence() -> Array:
	var rows: Array=[]
	var viewports: Array=[root]
	viewports.append_array(root.find_children("*","SubViewport",true,false))
	for viewport: Viewport in viewports:
		var active_camera: Camera3D=viewport.get_camera_3d()
		rows.append({"path":str(viewport.get_path()),"disable_3d":viewport.disable_3d,"camera":str(active_camera.get_path()) if active_camera else "none","world":viewport.find_world_3d().get_instance_id(),"update_mode":viewport.render_target_update_mode if viewport is SubViewport else -1})
	return rows
func world_image_evidence(frame: Image) -> Dictionary:
	# Sample the central world region, away from the top HUD and bottom-left pills.
	var mean:=0.0
	var square:=0.0
	var count:=0
	for y in range(int(frame.get_height()*0.25),int(frame.get_height()*0.78),12):
		for x in range(int(frame.get_width()*0.28),int(frame.get_width()*0.86),12):
			var color:=frame.get_pixel(x,y)
			var value: float=color.r*0.2126+color.g*0.7152+color.b*0.0722
			mean+=value
			square+=value*value
			count+=1
	mean/=maxi(1,count)
	return {"samples":count,"mean_luminance":mean,"variance":maxf(0,square/maxi(1,count)-mean*mean)}
func rider_mesh_evidence(rider: Node3D, camera: Camera3D) -> Dictionary:
	var row: Dictionary={"id":party._id(rider),"camera_distance":camera.global_position.distance_to(rider.global_position),"visual_visible":rider.visual.is_visible_in_tree() if rider.visual else false,"meshes":[],"eligible_body_meshes":0}
	if not rider.visual: return row
	var body_roots: Array=[rider.visual.get_child(0)]
	if rider.rider_lod1: body_roots.append(rider.rider_lod1)
	for body: Node in body_roots:
		for mesh: MeshInstance3D in body.find_children("*","MeshInstance3D",true,false):
			var center: Vector3=mesh.global_transform*mesh.get_aabb().get_center()
			var distance: float=camera.global_position.distance_to(center)
			var in_range: bool=(mesh.visibility_range_begin<=0 or distance>=mesh.visibility_range_begin) and (mesh.visibility_range_end<=0 or distance<mesh.visibility_range_end)
			var layers_match: bool=(camera.cull_mask & mesh.layers)!=0
			var eligible: bool=mesh.is_visible_in_tree() and in_range and layers_match and mesh.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			if eligible: row.eligible_body_meshes+=1
			row.meshes.append({"name":str(mesh.get_path()),"visible":mesh.is_visible_in_tree(),"begin":mesh.visibility_range_begin,"end":mesh.visibility_range_end,"distance":distance,"layers_match":layers_match,"eligible":eligible,"aabb":str(mesh.get_aabb())})
	return row
func _initialize(): call_deferred("run")
func frames(n: int):
	for _i in n: await process_frame
func run():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="): shots=arg.trim_prefix("--shots=")
		if arg.begins_with("--quality="): quality=arg.trim_prefix("--quality=")
		if arg.begins_with("--live-seconds="): live_seconds=float(arg.trim_prefix("--live-seconds="))
		if arg=="--feature-loadouts": feature_loadouts=true
		if arg.begins_with("--camera="): camera_mode=arg.trim_prefix("--camera=")
	if DisplayServer.get_name()=="headless":
		push_error("Six-view native capture requires a display; use check_six_local_players.gd for headless plumbing.")
		quit(1); return
	if shots=="": shots=ProjectSettings.globalize_path("res://../build/b54-audit/party-"+camera_mode)
	DirAccess.make_dir_recursive_absolute(shots)
	load("res://world/env.gd").save_quality(quality)
	host=load("res://main.tscn").instantiate()
	root.add_child(host)
	current_scene=host
	await frames(2)
	host._offline()
	await frames(3)
	if host.menus.title_ui: host.menus.hide_title()
	world=host.get_node("World")
	# _offline bypasses main.begin(), which normally enables the world after title.
	root.disable_3d=false
	world.visible=true
	verify(not root.disable_3d and world.visible,"fixture reproduces begin world visibility")
	for device in range(77,82): host.local_coop().join(device,0)
	await frames(3)
	if host.local_riders().size()!=6:
		push_error("Expected six actual local riders")
		quit(1); return
	party=host.competitive_party()
	party.set_physics_process(false)
	# Co-op normally re-enables each guest's physics every tick after travel.
	# Keep its process tick (six cameras/HUD/layout), freeze its physics owner too.
	host.coop.set_physics_process(false)
	host.set_physics_process(false)
	for rider in host.local_riders(): rider.set_physics_process(false)
	if host.cutscenes: host.cutscenes.set_process(false)
	if feature_loadouts:
		for i in host.local_riders().size():
			var rider: Node=host.local_riders()[i]
			var look: Dictionary=rider.appearance.duplicate(true)
			look.gear={"trailkit":["trailkit_sunset_scarf","trailkit_picnic_pack","trailkit_firefly_wings"][i%3]}
			rider.appearance=look
			party.choose_loadout(rider,{"vehicle":"bmx" if i%2==0 else "longboard"})
	evidence.feature_loadouts=feature_loadouts
	evidence.quality=quality
	evidence.requested_camera=camera_mode
	evidence.window=[root.get_visible_rect().size.x,root.get_visible_rect().size.y]
	var shared_before: bool=host.coop.shared
	for kind in ["bumper","shootout","race"]:
		if not party.start_round(kind,"falls",{"arena_camera":camera_mode}):
			push_error("Cannot start "+kind+": "+party.notice)
			quit(1); return
		party.state.phase="playing"
		party._prepare()
		party._hud_text()
		await frames(3)
		var frozen_positions: Array[Vector3]=[]
		for rider in host.local_riders():
			if rider.is_physics_processing() or not rider.global_position.is_finite() or not rider.velocity.is_finite():
				push_error("Stationary fixture lost rider physics/finite-state contract before "+kind)
				quit(1); return
			frozen_positions.append(rider.global_position)
			var target: Vector3=rider.global_position+Vector3.UP*1.3
			var eye: Vector3=target+rider.global_basis*Vector3(0,2.3,7)
			rider.cam.global_position=eye
			rider.cam.look_at(target)
			rider.cam_xf=rider.cam.global_transform
			rider.cam.reset_physics_interpolation()
		var arena: Node=party._arena_camera
		var want_shared: bool=camera_mode=="shared" and kind!="race"
		verify(arena.enabled() or arena.fallback_reason!="" or not want_shared,"shared camera runs or explains adaptive fallback: "+kind)
		verify(not arena.enabled() if kind=="race" or camera_mode=="split" else true,"race and requested split use rider cameras: "+kind)
		if want_shared and host.coop.effective_shared():
			arena.frame(0.0)
			var camera: Camera3D=arena.camera
			for member in host.coop.members:
				verify(member.view.vp.render_target_update_mode==SubViewport.UPDATE_DISABLED,"shared override disables guest render surface")
			verify(host.coop._p1.vp.render_target_update_mode==SubViewport.UPDATE_DISABLED if not host.coop._p1.is_empty() else true,"shared override disables P1 split surface")
			var bounds:=Rect2(Vector2.ZERO,root.get_visible_rect().size).grow(-8)
			for rider in host.local_riders():
				for height in [0.0,2.0]:
					var point: Vector3=rider.global_position+Vector3.UP*height
					verify(not camera.is_position_behind(point) and bounds.has_point(camera.unproject_position(point)),"alive rider projects inside shared arena "+kind+" P"+str(rider.coop_index))
			if kind=="bumper":
				var outlier: Node3D=host.local_riders()[5]
				var before: Vector3=outlier.global_position
				party.state.roster[party._id(outlier)].eliminated=true
				arena.frame(0.0)
				var fitted:=camera.global_transform
				outlier.global_position+=Vector3(400,-180,400)
				arena.frame(0.0)
				verify(camera.global_transform.is_equal_approx(fitted),"eliminated falling outlier does not alter framing")
				outlier.global_position=before
				party.state.roster[party._id(outlier)].eliminated=false
				arena.frame(0.0)
		var begin:=Time.get_ticks_msec()
		# Measure steady rendering after near geometry settles, report any remaining far queue.
		var near_ready:=false
		while Time.get_ticks_msec()-begin<45000:
			await frames(2)
			var p: Vector3=host.me().global_position
			near_ready=world.ring_progress(Vector2(p.x,p.z),100.0,true)>=0.999
			if near_ready and Time.get_ticks_msec()-begin>=5000: break
		var times: Array[float]=[]
		var draw_sum:=0.0
		var primitive_sum:=0.0
		var start:=Time.get_ticks_usec()
		var previous:=start
		while Time.get_ticks_usec()-start<int(samples_seconds*1000000):
			await process_frame
			var now:=Time.get_ticks_usec()
			times.append((now-previous)/1000.0)
			previous=now
			draw_sum+=Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
			primitive_sum+=Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		var elapsed: float=(Time.get_ticks_usec()-start)/1000000.0
		for i in host.local_riders().size():
			var rider: Node3D=host.local_riders()[i]
			if rider.is_physics_processing() or not rider.velocity.is_finite() or rider.global_position!=frozen_positions[i]:
				push_error("Stationary fixture moved or re-enabled rider "+str(i+1)+" during "+kind)
				quit(1); return
		times.sort()
		var row: Dictionary={"camera_mode":camera_mode,"split_active":host.coop._split,"quality":quality,"local_riders":6,"party_roster":party.state.roster.size(),"effective_rendered_views":6 if host.coop._split else 1,"fallback_reason":arena.fallback_reason,"settle_seconds":(start/1000.0-begin)/1000.0,"near_ready":near_ready,"remaining_tiles":world.stream_pending(),"fps":times.size()/elapsed,"p50_ms":times[times.size()/2],"p95_ms":times[mini(times.size()-1,int(times.size()*0.95))],"draw_calls_mean":draw_sum/times.size(),"primitives_mean":primitive_sum/times.size(),"frames":times.size()}
		await RenderingServer.frame_post_draw
		var captured: Image=root.get_texture().get_image()
		captured.save_png(shots.path_join(kind+"-"+camera_mode+"-six.png"))
		row.viewports=viewport_evidence()
		row.world_image=world_image_evidence(captured)
		verify(float(row.world_image.variance)>0.00015,"captured central world contains visible scene variation: "+kind)
		verify(float(row.primitives_mean)>50000,"actual world geometry renders instead of HUD-only surface: "+kind)
		if arena.enabled() and host.coop.effective_shared():
			verify(root.get_camera_3d()==arena.camera,"overview is the root viewport's actual active camera: "+kind)
			verify(not root.disable_3d,"shared root viewport renders 3D: "+kind)
			verify(arena.camera.get_viewport()==root,"shared camera belongs to the root viewport: "+kind)
			verify(not host.coop._layer.visible,"split overlay is hidden over shared world: "+kind)
			verify(arena.camera.get_world_3d()==world.get_world_3d() and root.find_world_3d()==world.get_world_3d(),"shared camera and root viewport use the streamed world: "+kind)
		print("PARTY_B54 VIEWPORTS ",JSON.stringify(row.viewports))
		row.rider_meshes=[]
		for rider in host.local_riders():
			var active_camera: Camera3D=arena.camera if arena.enabled() and host.coop.effective_shared() else rider.cam
			var mesh_row:=rider_mesh_evidence(rider,active_camera)
			row.rider_meshes.append(mesh_row)
			verify(mesh_row.visual_visible and int(mesh_row.eligible_body_meshes)>0,"alive avatar has body meshes visible at actual camera distance P"+str(rider.coop_index))
		print("PARTY_B54 RIDER_MESHES ",JSON.stringify(row.rider_meshes))
		evidence.modes[kind]=row
		print("PARTY_B54 ",kind," ",JSON.stringify(row))
		if want_shared and kind=="shootout":
			var moved: Node3D=host.me()
			var home: Vector3=moved.global_position
			moved.global_position+=Vector3(2000,0,2000)
			arena.sync()
			arena.frame(0.0)
			await frames(3)
			verify(not arena.enabled() and host.coop._split and arena.fallback_reason!="","unreadable spread falls back to six rider views")
			moved.global_position=home
			var recovery:=Time.get_ticks_msec()
			while Time.get_ticks_msec()-recovery<2400:
				arena.sync()
				await process_frame
			print("PARTY_B54 FALLBACK_RECOVERY ",JSON.stringify({"enabled":arena.enabled(),"effective_shared":host.coop.effective_shared(),"reason":arena.fallback_reason}))
		if live_seconds>0.0:
			print("PARTY_B54 LIVE_BEGIN ",kind)
			host.set_physics_process(true)
			host.coop.set_physics_process(true)
			party.set_physics_process(true)
			for rider in host.local_riders(): rider.set_physics_process(true)
			var live_start:=Time.get_ticks_msec()
			_live_times.clear()
			_live_previous=Time.get_ticks_usec()
			process_frame.connect(_record_live_frame)
			var checks:=0
			var input_started:=false
			var input_stopped:=false
			var live_initial: Vector3=host.me().global_position
			while Time.get_ticks_msec()-live_start<int(live_seconds*1000):
				await physics_frame
				var live_age: float=(Time.get_ticks_msec()-live_start)/1000.0
				if kind=="shootout" and live_age>=2.0 and not input_started:
					Input.action_press("move_right")
					Input.action_press("move_forward")
					input_started=true
				if input_started and live_age>=4.0 and not input_stopped:
					Input.action_release("move_right")
					Input.action_release("move_forward")
					input_stopped=true
				for rider in host.local_riders():
					if not rider.global_position.is_finite() or not rider.velocity.is_finite():
						push_error("Nonfinite live rider state "+str(rider.coop_index)+" in "+kind)
						quit(1); return
					checks+=1
				if arena.enabled() and host.coop.effective_shared() and party.active():
					var bounds:=Rect2(Vector2.ZERO,root.get_visible_rect().size).grow(-4)
					for rider in host.local_riders():
						if party.state.roster[party._id(rider)].eliminated: continue
						var point: Vector3=rider.global_position+Vector3.UP*1.3
						if arena.camera.is_position_behind(point) or not bounds.has_point(arena.camera.unproject_position(point)):
							verify(false,"live shared camera crops an alive participant")
							break
			process_frame.disconnect(_record_live_frame)
			var live_elapsed: float=(Time.get_ticks_msec()-live_start)/1000.0
			var live_first_ms: float=_live_times.front() if not _live_times.is_empty() else 0.0
			_live_times.sort()
			Input.action_release("move_right")
			Input.action_release("move_forward")
			if kind=="shootout": verify(host.me().global_position.distance_to(live_initial)>1.0,"real P1 input moves live shootout rider")
			var riders:=[]
			for rider in host.local_riders():
				var p: Vector3=rider.global_position
				var terrain=rider._terrain
				var has_terrain: bool=terrain!=null and terrain.t3d!=null
				riders.append({"index":rider.coop_index,"at":[p.x,p.y,p.z],"velocity":[rider.velocity.x,rider.velocity.y,rider.velocity.z],"near_hole":rider._near_hole(p) if has_terrain else false,"over_hole":terrain.t3d.data.get_control_hole(p) if has_terrain else false,"hole_exception":rider._falls_hole_terrain_rid.is_valid(),"patch_builds":rider._hole_patch.builds if rider._hole_patch else 0})
			row.live={"seconds":live_elapsed,"finite_state_checks":checks,"riders":riders,"render_frames":_live_times.size(),"fps":_live_times.size()/maxf(0.001,live_elapsed),"first_frame_ms":live_first_ms,"p95_ms":_live_times[mini(_live_times.size()-1,int(_live_times.size()*0.95))] if not _live_times.is_empty() else 0.0,"worst_ms":_live_times.back() if not _live_times.is_empty() else 0.0}
			print("PARTY_B54 LIVE_END ",kind," ",JSON.stringify(row.live))
			host.set_physics_process(false)
			host.coop.set_physics_process(false)
			party.set_physics_process(false)
			for rider in host.local_riders(): rider.set_physics_process(false)
		if kind=="shootout" and party.active():
			party._finish()
			party._show_result_controls()
			await frames(3)
			var voting_round: int=party.state.round
			var expected_course: String=party.COURSES.keys()[(party.COURSES.keys().find(party.state.scheduled_course)+1)%party.COURSES.size()]
			for device in [0,77,78,79,80,81]:
				for button in [JOY_BUTTON_DPAD_RIGHT,JOY_BUTTON_A]:
					var event:=InputEventJoypadButton.new()
					event.device=device
					event.button_index=button
					event.pressed=true
					Input.parse_input_event(event)
					await process_frame
					event.pressed=false
					Input.parse_input_event(event)
					await process_frame
				print("PARTY_B54 DEVICE_VOTE ",JSON.stringify({"device":device,"votes":party.state.get("votes",{}),"phase":party.state.phase,"round":party.state.round}))
				verify(party.state.round==voting_round and party.state.phase=="results","actual controller vote does not advance stage device "+str(device))
				var expected_id: String="1" if device==0 else "local"+str(device-75)
				verify(party.state.get("votes",{}).get(expected_id,"")==expected_course,"one controller event changes exactly its owned ballot once device "+str(device))
			verify(party.state.get("votes",{}).size()==6,"all six actual device routes cast separate ballots")
		party.stop_round()
		await frames(3)
		verify(host.coop.shared==shared_before and host.coop.effective_shared()==shared_before and not arena.enabled(),"stop restores exploration camera preference and override")
	var f:=FileAccess.open(shots.path_join("party-b54.json"),FileAccess.WRITE)
	f.store_string(JSON.stringify(evidence,"\t"))
	print("PARTY_B54 COMPLETE ",shots)
	host.coop.leave_all()
	quit(0 if failures==0 else 1)
