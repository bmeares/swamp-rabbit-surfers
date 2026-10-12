extends SceneTree
# Real title -> wardrobe -> new-slot reload -> loading timeline, isolated user profile.
var start_us := 0
var previous_us := 0
var phase := "boot"
var peaks := {}
var totals := {}
func record_frame():
	var now := Time.get_ticks_usec()
	if previous_us>0:
		var elapsed := (now-previous_us)/1000.0
		peaks[phase] = maxf(float(peaks.get(phase,0.0)),elapsed)
	previous_us=now
func mark(label: String):
	print("NEWGAME_TIMELINE ",label," ms=",(Time.get_ticks_usec()-start_us)/1000.0)
func _initialize(): call_deferred("run")
func run():
	start_us=Time.get_ticks_usec()
	process_frame.connect(record_frame)
	load("res://world/env.gd").save_quality("High")
	var main_scene := "res://main.tscn"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--main-scene="): main_scene = arg.trim_prefix("--main-scene=")
	var main: Node=load(main_scene).instantiate()
	root.add_child(main)
	current_scene=main
	mark("title_created")
	for i in 4: await process_frame
	phase="wardrobe"
	var begin := Time.get_ticks_usec()
	main.menus._new_game_wardrobe(1,"free",0)
	totals.wardrobe_open_ms=(Time.get_ticks_usec()-begin)/1000.0
	mark("wardrobe_open")
	for i in 8: await process_frame
	var wardrobe: Control=main.menus.wardrobe_ui
	var changes := []
	for key in ["outfit","hair","skin_tone","build","outfit","build"]:
		begin=Time.get_ticks_usec()
		wardrobe.step(key,1)
		changes.append({"key":key,"ms":(Time.get_ticks_usec()-begin)/1000.0})
		for i in 3: await process_frame
	totals.wardrobe_changes=changes
	phase="loading"
	begin=Time.get_ticks_usec()
	wardrobe.finish()
	mark("start_requested")
	while current_scene==null or (current_scene==main and not main.begin_pending): await process_frame
	main=current_scene
	while not main.world_ready or main.begin_pending: await process_frame
	totals.start_to_ready_ms=(Time.get_ticks_usec()-begin)/1000.0
	totals.world_stages=main.get_node("World").stats.ms
	totals.build_cache=main.get_node("World").bc_stats
	totals.tile_cache=main.get_node("World").cache_stats
	mark("gameplay_ready")
	print("NEWGAME_RESULT ",JSON.stringify({"timings":totals,"frame_peaks_ms":peaks,"headless":DisplayServer.get_name()=="headless"}))
	quit(0)
