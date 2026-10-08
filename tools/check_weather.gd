# Weather, standalone (no world build): forced states give the expected wetness / fog / overcast / snow and
# shader globals, rain particles + the rain ambience; river fog only 05:30..09:00 and only near the Reedy or
# Furman Lake; the daily plans only schedule fog in spring/fall mornings; rain thins the event crowd hint;
# transitions ease over 2..5 min; a storm flashes and schedules thunder; a client applies the host's snapshot.
# Run: godot --headless --path game -s ../tools/check_weather.gd
extends SceneTree

var wx: Node
var ev: Node
var net: Node
var bad := 0

func ok(name: String, pass_: bool, info: String):
	print("%-9s %s  %s" % [name, "ok  " if pass_ else "FAIL", info])
	bad += int(not pass_)

func _initialize():
	for n in [["Weather", "res://weather/weather.gd"], ["Events", "res://events/events.gd"], ["Net", "res://net/net.gd"]]:
		if root.get_node_or_null(n[0]) == null:  # until registered as autoloads
			var x: Node = load(n[1]).new()
			x.name = n[0]
			root.add_child(x)
	wx = root.get_node("Weather"); ev = root.get_node("Events"); net = root.get_node("Net")
	await process_frame
	wx.hour = 12.0
	wx.season = "fall"
	var g = func(n): return RenderingServer.global_shader_parameter_get(n)
	wx.force("clear"); await process_frame
	ok("clear", wx.wetness == 0.0 and absf(wx.fog_density - 1.0) < 0.01 and wx.overcast == 0.0, "wet %.2f fog %.2f overcast %.2f  globals wet=%s fog=%s" % [wx.wetness, wx.fog_density, wx.overcast, g.call("weather_wetness"), g.call("weather_fog")])
	wx.force("rain"); await process_frame
	var audio := root.get_node_or_null("Audio")
	ok("rain", wx.wetness > 0.99 and absf(wx.fog_density - 1.8) < 0.01 and wx.overcast > 0.8 and wx.rain_fx.emitting and (audio == null or audio.rain > 0.99), "wet %.2f fog %.2f overcast %.2f particles %s Audio.rain %s globals wet=%s" % [wx.wetness, wx.fog_density, wx.overcast, wx.rain_fx.emitting, audio.rain if audio else "-", g.call("weather_wetness")])
	wx.force("snow"); await process_frame
	var initial_cover: float = wx.snow
	wx._process(90.0)
	ok("snow", initial_cover >= 0.15 and wx.snow > initial_cover and wx.snow <= 0.65 and wx.snow_fx.emitting and not wx.rain_fx.emitting,
		"light dusting %.2f -> %.2f after 90 s, gentle particles %s" % [initial_cover, wx.snow, wx.snow_fx.emitting])
	# fog: places and hours
	wx.force("fog")
	var river := Vector2(21, 116)      # reedy_river_falls
	var dry: Vector2 = ev.xz_of("paris_mountain_state_park") + Vector2(400, 0)
	var lake: Vector2 = ev.xz_of("furman_lake")
	var at := {}
	for h in [5.0, 6.5, 8.75, 9.5, 12.0]:
		wx.hour = h
		at[h] = wx.fog_at(river)
	ok("fog", at[6.5] > 0.8 and at[8.75] > 0.0 and at[8.75] < at[6.5] and at[5.0] == 0.0 and at[9.5] == 0.0 and at[12.0] == 0.0 and wx.fog_at(lake) == 0.0, "Reedy 05:00 %.2f 06:30 %.2f 08:45 %.2f 09:30 %.2f noon %.2f" % [at[5.0], at[6.5], at[8.75], at[9.5], at[12.0]])
	wx.hour = 7.0
	ok("fog_place", wx.fog_at(lake) > 0.9 and wx.fog_at(dry) == 0.0, "07:00 Furman Lake %.2f, Paris Mountain slope %.2f" % [wx.fog_at(lake), wx.fog_at(dry)])
	var n := 0
	var wrong := 0
	var counts := {}
	for s in ["spring", "summer", "fall", "winter"]:
		for d in 365:
			for e in wx.plan(d, s):
				counts[e[1]] = counts.get(e[1], 0) + 1
				if e[1] == "fog":
					n += 1
					wrong += int(s in ["summer", "winter"] or e[0] != wx.FOG_HOURS.x)
				if e[1] == "snow": wrong += int(s != "winter")
				if e[1] == "storm": wrong += int(s != "summer" or e[0] < 17.0)
	ok("plans", wrong == 0 and n > 50 and counts.get("snow", 0) < 60, "365 days x 4 seasons: %s" % [counts])
	var short_rain := true
	for season_name in ["spring", "summer", "fall", "winter"]:
		for d in 365:
			var entries: Array = wx.plan(d, season_name)
			for i in entries.size():
				if entries[i][1] in ["rain", "storm"]:
					short_rain = short_rain and i + 1 < entries.size() and entries[i + 1][0] - entries[i][0] <= 1.25
	ok("showers", short_rain, "All seasonal showers and storms end within 75 game minutes")
	# crowd hint
	ev.set_date(ev.epoch.year if ev.epoch.month <= 10 else ev.epoch.year + 1, 10, 10, 12.0)
	var mid: Vector2 = ev.path_at(ev.main_st_path(["hyatt_regency", "fluor_field"]), 500.0)[0]
	wx.force("clear"); var c0: float = ev.crowd_at(mid)
	wx.force("rain"); var c1: float = ev.crowd_at(mid)
	ok("crowd", c0 == 1.0 and c1 < 0.5, "Fall for Greenville crowd: clear %.2f, light rain %.2f" % [c0, c1])
	# transitions
	wx.force("clear")
	wx.force("overcast", false)
	wx._process(wx.transition_s / 8.0)
	var mid_o: float = wx.overcast
	ok("ease", wx.transition_s >= 120.0 and wx.transition_s <= 300.0 and mid_o > 0.05 and mid_o < 0.65, "transition %.0f s; overcast %.2f after 1/8 of it" % [wx.transition_s, mid_o])
	# storm
	wx.hour = 20.0
	wx.force("storm")
	wx._flash_t = 0.0
	wx._storm(0.1, 20.0)
	ok("storm", wx.flashes == 1 and wx.flash.visible and wx.flash.rotation.x > deg_to_rad(-10), "flash low on the horizon (%.0f deg), thunder in 3..8 s" % rad_to_deg(wx.flash.rotation.x))
	await create_timer(8.5).timeout
	ok("thunder", wx.thunders == 1, "thunder rumbles=%d (sound: %s)" % [wx.thunders, audio.played.filter(func(x): return x.begins_with("thunder")) if audio else "-"])
	# The pause-menu storm is a separate overhead state: dense rain, immediate wet roads, nearby flashes at any hour.
	wx.hour = 12.0
	wx.force("thunderstorm")
	await process_frame
	await process_frame
	wx._flash_t = 0.0
	wx._storm(0.1, 12.0)
	var overhead: bool = wx.storm_fx.emitting and wx.wetness > 0.99 and wx.flash.visible and wx.flash.light_energy > 1.5 and wx.flash.rotation.x < deg_to_rad(-50)
	await create_timer(2.5).timeout
	ok("overhead", overhead and wx.thunders == 2, "dense rain=%s wet %.2f flash %.1f at %.0f deg thunder=%d" % [wx.storm_fx.emitting, wx.wetness, wx.flash.light_energy, rad_to_deg(wx.flash.rotation.x), wx.thunders])
	var snap: Dictionary = wx.snapshot()
	ok("snapshot", snap.state == "thunderstorm" and snap.has("snow_cover") and snap.forced == "thunderstorm", "host snapshot state=%s snow_cover=%.2f" % [snap.state, snap.snow_cover])
	wx.remote = true
	var denied: bool = not wx.force("clear") and wx.state == "thunderstorm"
	wx.remote = false
	ok("host_only", denied, "remote client cannot change forced weather")
	# co-op: a client applies the host's snapshot from Net.world_state
	var host_snap: Dictionary = snap
	wx.force("clear")
	net.world_state({"hour": 20.0, "day": 0, "season": "summer", "frozen": false, "epoch": ev.epoch, "active": [], "banner": "", "weather": "thunderstorm",
		"seed": 1, "names": {}, "shared": {}, "wx": host_snap})
	await process_frame
	ok("client", wx.remote and wx.state == "thunderstorm" and absf(wx.overcast - 0.98) < 0.01 and wx.wetness > 0.99,
		"client state %s overcast %.2f wet %.2f (host sent overhead storm)" % [wx.state, wx.overcast, wx.wetness])
	wx.remote = false
	wx.forced = null
	wx.hour = 10.0
	wx.season = "spring"
	wx._plan_day = -1
	await process_frame
	print("forecast  e.g. '%s'" % wx.forecast())
	print("WEATHER %s" % ("PASS" if bad == 0 else "FAIL (%d)" % bad))
	quit(bad)
