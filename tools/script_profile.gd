extends SceneTree
# Listens to the engine's own script profiler during a benchmark ride: calls, own time and time with everything
# below it for every script function. Needs the editor build of the engine on both sides (docs/PERF.md, "Script profile"):
#   godot --headless --path EMPTY_PROJECT -s script_profile.gd -- --out=FOLDER [--secs=35] [--native]
#   godot --path game --remote-debug tcp://127.0.0.1:6018 --ignore-error-breaks -- --bench --bench-secs=70
# FOLDER/scripts.tsv holds the totals (tools/script_profile_top.py), "SLOW frame" lines name the functions of every slow picture.
var server := TCPServer.new()
var peers: Array = []
var out := ""
var secs := 35.0
var native := false
var state := 0
var t0 := 0
var names := {}
var frames := 0
var kinds := {}
var asked := 0
var running := false
var errs := {}
var sums := {"frame": 0.0, "process": 0.0, "physics": 0.0, "script": 0.0}
func _initialize():
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		if a.begins_with("--secs="): secs = float(a.trim_prefix("--secs="))
		if a == "--native": native = true
	print("listen ", server.listen(6018, "127.0.0.1"))
func say(what: String, data: Array):
	# size and content in one piece: the engine hangs up when the content comes a moment after the size
	var body := var_to_bytes([what, 1, data])
	var all := PackedByteArray(); all.resize(4); all.encode_u32(0, body.size()); all.append_array(body)
	for p: StreamPeerTCP in peers: p.put_data(all)
func _process(_dt):
	while server.is_connection_available():
		peers.append(server.take_connection()); print("connected")
	if state == 0 and running:
			state = 1; t0 = Time.get_ticks_msec()
	elif state == 1 and Time.get_ticks_msec() - t0 > 3000:
		state = 2; t0 = Time.get_ticks_msec(); say("profiler:servers", [true, [260, native]]); print("on")
	elif state == 2 and Time.get_ticks_msec() - t0 > secs * 1000:
		state = 3; t0 = Time.get_ticks_msec(); say("profiler:servers", [false]); print("off")
	elif state == 3 and Time.get_ticks_msec() - t0 > 3000 and asked < 12:
		t0 = Time.get_ticks_msec(); asked += 1; print("again ", asked, " ", kinds); say("profiler:servers", [false])
	for p: StreamPeerTCP in peers:
		p.poll()
		if p.get_status() != StreamPeerTCP.STATUS_CONNECTED: print("gone ", kinds); quit(); return true
		var guard := 0
		while p.get_available_bytes() > 4 and guard < 400:
			guard += 1
			var v = p.get_var()
			if not v is Array or v.size() < 3: continue
			var msg := str(v[0]); var data = v[2]
			kinds[msg] = int(kinds.get(msg, 0)) + 1
			if msg == "output" and state == 0 and "BENCH run" in str(data): running = true; print("the ride begins")
			if msg == "error":
				var st := ""
				for q in range(10, mini(data.size() - 2, 19), 3): st += " <- %s:%s %s" % [str(data[q]).get_file(), data[q + 2], data[q + 1]]
				var k := "%s %s:%s %s | %s%s" % ["RIDE" if state > 0 else "BOOT", str(data[4]).get_file(), data[6], data[5], "" if "synchronizations" in str(data[7]) else str(data[7]) + " | " + str(data[8]), st]
				errs[k] = int(errs.get(k, 0)) + 1
			if msg == "servers:function_signature": names[int(data[1])] = str(data[0])
			elif msg == "servers:profile_frame":
				frames += 1
				sums.frame += data[1]; sums.process += data[2]; sums.physics += data[3]; sums.script += data[5]
				if frames > 2 and (data[2] > 0.022 or data[3] > 0.018): slow(data)
			elif msg == "servers:profile_total": print("TOTAL ", data.size()); total(data); quit(); return true
	return false
func _finalize():
	for k in errs: print("ERR ", errs[k], "x ", k)
# the functions of one slow picture, by own time
func slow(d: Array):
	var i := 7
	for k in int(d[6]): i += 2 + int(d[i + 1])
	var n := int(d[i]) / 5
	i += 1
	var rows := []
	for k in n:
		rows.append([d[i + 2], 0, names.get(int(d[i]), "?"), d[i + 1], d[i + 3]])
		i += 5
	rows.sort_custom(func(a, b): return a[0] > b[0])
	var s := "SLOW frame %d total %.1f process %.1f physics %.1f |" % [frames, d[1] * 1000.0, d[2] * 1000.0, d[3] * 1000.0]
	for r in rows.slice(0, 7): s += " %s own %.1f all %.1f x%d;" % [str(r[2]).get_file(), r[0] * 1000.0, r[4] * 1000.0, r[3]]
	print(s)
func total(d: Array):
	var i := 7
	for k in int(d[6]): i += 2 + int(d[i + 1])
	var n := int(d[i]) / 5
	i += 1
	var f := FileAccess.open(out + "/scripts.tsv", FileAccess.WRITE)
	f.store_line("frames\t%d\tframe_ms\t%.3f\tprocess_ms\t%.3f\tphysics_ms\t%.3f\tscript_ms\t%.3f" % [frames, 1000.0 * sums.frame / frames, 1000.0 * sums.process / frames, 1000.0 * sums.physics / frames, 1000.0 * sums.script / frames])
	for k in n:
		f.store_line("%s\t%d\t%.6f\t%.6f\t%.6f" % [names.get(int(d[i]), "?"), d[i + 1], d[i + 2], d[i + 3], d[i + 4]])
		i += 5
	print("functions ", n, " frames ", frames)
