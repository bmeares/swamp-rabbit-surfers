extends SceneTree
# Native real-world six-view capture; synthetic controller assignments, frozen riders.
# godot --path game --resolution 1920x1080 -s ../tools/render_party_six.gd -- --shots=/absolute/path --quality=Basic
var host: Node
var world: Node
var party: Node
var shots := ""
var quality := "Basic"
var samples_seconds := 8.0
var live_seconds := 0.0
var feature_loadouts := false
var evidence := {"synthetic_controllers":true,"stationary_riders":true,"modes":{}}
func _initialize(): call_deferred("run")
func frames(n: int):
	for _i in n: await process_frame
func run():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="): shots=arg.trim_prefix("--shots=")
		if arg.begins_with("--quality="): quality=arg.trim_prefix("--quality=")
		if arg.begins_with("--live-seconds="): live_seconds=float(arg.trim_prefix("--live-seconds="))
		if arg=="--feature-loadouts": feature_loadouts=true
	if DisplayServer.get_name()=="headless":
		push_error("Six-view native capture requires a display; use check_six_local_players.gd for headless plumbing.")
		quit(1); return
	if shots=="": shots=ProjectSettings.globalize_path("res://../build/b52-audit/party-six")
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
	evidence.window=[root.get_visible_rect().size.x,root.get_visible_rect().size.y]
	for kind in ["bumper","race"]:
		if not party.start_round(kind,"falls"):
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
		var row: Dictionary={"local_riders":6,"party_roster":party.state.roster.size(),"split_views":host.coop.members.size()+int(not host.coop._p1.is_empty()),"settle_seconds":(start/1000.0-begin)/1000.0,"near_ready":near_ready,"remaining_tiles":world.stream_pending(),"fps":times.size()/elapsed,"p50_ms":times[times.size()/2],"p95_ms":times[mini(times.size()-1,int(times.size()*0.95))],"draw_calls_mean":draw_sum/times.size(),"primitives_mean":primitive_sum/times.size(),"frames":times.size()}
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(shots.path_join(kind+"-six.png"))
		evidence.modes[kind]=row
		print("PARTY_SIX ",kind," ",JSON.stringify(row))
		if live_seconds>0.0:
			print("PARTY_SIX LIVE_BEGIN ",kind)
			host.set_physics_process(true)
			host.coop.set_physics_process(true)
			party.set_physics_process(true)
			for rider in host.local_riders(): rider.set_physics_process(true)
			var live_start:=Time.get_ticks_msec()
			var checks:=0
			while Time.get_ticks_msec()-live_start<int(live_seconds*1000):
				await physics_frame
				for rider in host.local_riders():
					if not rider.global_position.is_finite() or not rider.velocity.is_finite():
						push_error("Nonfinite live rider state "+str(rider.coop_index)+" in "+kind)
						quit(1); return
					checks+=1
			var riders:=[]
			for rider in host.local_riders():
				var p: Vector3=rider.global_position
				var terrain=rider._terrain
				var has_terrain: bool=terrain!=null and terrain.t3d!=null
				riders.append({"index":rider.coop_index,"at":[p.x,p.y,p.z],"velocity":[rider.velocity.x,rider.velocity.y,rider.velocity.z],"near_hole":rider._near_hole(p) if has_terrain else false,"over_hole":terrain.t3d.data.get_control_hole(p) if has_terrain else false,"hole_exception":rider._falls_hole_terrain_rid.is_valid(),"patch_builds":rider._hole_patch.builds if rider._hole_patch else 0})
			row.live={"seconds":live_seconds,"finite_state_checks":checks,"riders":riders}
			print("PARTY_SIX LIVE_END ",kind," ",JSON.stringify(row.live))
			host.set_physics_process(false)
			host.coop.set_physics_process(false)
			party.set_physics_process(false)
			for rider in host.local_riders(): rider.set_physics_process(false)
		party.stop_round()
		await frames(3)
	var f:=FileAccess.open(shots.path_join("party-six.json"),FileAccess.WRITE)
	f.store_string(JSON.stringify(evidence,"\t"))
	print("PARTY_SIX COMPLETE ",shots)
	host.coop.leave_all()
	quit(0)
