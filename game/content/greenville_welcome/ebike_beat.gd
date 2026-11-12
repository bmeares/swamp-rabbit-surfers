extends "res://content/greenville_welcome/beat.gd"
# FINALE · CATCH THE TROLLEY. Shannon calls: the delegates' trolley is about to leave and their welcome
# bags are still with her at City Hall. Her e-bike waits beside you (switch to it with Switch wheels,
# the same card and glyph as Mike's first ride, or Use beside it). Ride to City Hall, sweep up the bags,
# then on to the trolley on Main Street, using the e-bike's boost (Sprint). The countdown is friendly:
# the driver waits, and arriving in time only earns a star and a wave from every window. Then the tour's
# star card, and Shannon's thanks (the chapter's own scene) with the Rabbit Bucks and the e-bike to keep.
const FIRST_RIDE_PATH := "res://content/first_ride.gd"
const BOARD_M := 12.0
const USE_M := 3.0
const RACK := Vector3(0, 1.0, .78)       # the bags ride on the e-bike's rear rack
const CURB_M := 6.0                      # the trolley parks this far from Main Street's centre line
const CHEER_S := 2.4
var dash: Dictionary
var bike: Node3D
var bags_pile: Node3D
var bags_rack: Node3D
var trolley: Node3D
var _trolley_at := Vector3.INF
var _trolley_yaw := 0.0
var _sidewalk := Vector2(-1, 0)
var _cheer_t := -1.0
var _card := false
var _boost_hinted := false
var _lesson_t := 0.0

func begin():
	if not saved.get("dash") is Dictionary: saved.dash = RULES.new_dash()
	dash = saved.dash
	if not saved.get("bike") is Array:
		var p := rider()
		var side := Vector2(p.global_basis.x.x, p.global_basis.x.z).normalized() * RULES.BIKE_SIDE_M
		saved.bike = [rider_xz().x + side.x, rider_xz().y + side.y]
	_find_trolley_spot()
	bike = PROPS.ebike(); root.add_child(bike)
	bike.global_position = ground(_bike_xz())
	bike.rotation.y = facing_yaw(_bike_xz(), RULES.BAGS_XZ)
	bike.visible = str(dash.phase) == "bike"
	if not bool(dash.bags):
		bags_pile = PROPS.bags(RULES.BAGS); add(bags_pile, RULES.BAGS_XZ, PI * .3)
		var tag := PROPS.label("Welcome bags", PROPS.GOLD, 54, .008); bags_pile.add_child(tag); tag.position = Vector3(0, 1.6, 0)
	trolley = PROPS.trolley(); root.add_child(trolley)
	trolley.global_position = _trolley_at; trolley.rotation.y = _trolley_yaw
	take_group(_queue_spot(0), Vector3(-_sidewalk.x, 0, -_sidewalk.y))
	for i in group.size():
		group[i].global_position = footing(_queue_spot(i))
	if not saved.get("intro", false):
		saved.intro = true
		mission.hud.say("Shannon (on the phone)", "Lovely photo! Their trolley leaves any minute, and the welcome bags are still with me at City Hall.", 4.5)
		mission.hud.say("Shannon (on the phone)", "Take my e-bike, it's right beside you. Bags first, then the trolley!", 4.0)

# The delegates' trolley: the Main Street curb nearest TROLLEY_XZ, in the parking lane, facing up the street.
func _find_trolley_spot():
	var target := RULES.TROLLEY_XZ
	var best := target
	var best_d := INF
	var dir := Vector2(.35, -.94)
	var wj = mission.content.main.get("wj")
	var roads: Array = wj.roads if wj and wj.get("roads") else []
	for r in roads:
		if str(r.get("name", "")) not in ["North Main Street", "South Main Street"]: continue
		var pts: Array = r.pts
		for k in pts.size() - 1:
			var a := Vector2(pts[k][0], pts[k][1]); var b := Vector2(pts[k + 1][0], pts[k + 1][1])
			var q := Geometry2D.get_closest_point_to_segment(target, a, b)
			if q.distance_to(target) < best_d:
				best_d = q.distance_to(target); best = q; dir = (b - a).normalized()
	if dir.y > 0.0: dir = -dir                   # facing north, up Main Street
	var across := Vector2(-dir.y, dir.x)
	var curb := best + across * CURB_M
	if (best - across * CURB_M).distance_to(target) < curb.distance_to(target): curb = best - across * CURB_M
	_trolley_at = ground(curb)
	_trolley_yaw = atan2(-dir.x, -dir.y)
	_sidewalk = (curb - best).normalized() if curb.distance_to(best) > .1 else across
	saved.trolley = [curb.x, curb.y]

# The delegates queue on the sidewalk beside the trolley's door, in two short rows.
func _queue_spot(i: int) -> Vector3:
	var along := Vector2(-sin(_trolley_yaw), -cos(_trolley_yaw))
	var xz := Vector2(_trolley_at.x, _trolley_at.z) + _sidewalk * (2.6 + (i % 2) * .9) + along * (2.5 - float(i / 2) * 1.3)
	return ground(xz)

func _bike_xz() -> Vector2:
	return Vector2(float(saved.bike[0]), float(saved.bike[1]))

# --- per frame -------------------------------------------------------------------------------
func tick(dt: float):
	pump_people()
	var p := rider()
	if "ebike" not in p.allowed: p.allowed.append("ebike")   # Shannon's loan (main._apply_play keeps it too)
	_people(dt)
	if _card: return
	if _cheer_t >= 0.0:
		_cheer_t -= dt
		if _cheer_t < 0.0: _show_card()
		return
	match str(dash.phase):
		"bike":
			_lesson()
			if str(p.mode) == "ebike" and rider_xz().distance_to(_bike_xz()) < BOARD_M: _mount(p)
		"bags", "trolley":
			_ride(p, dt)
	_update_hud()

func _lesson():
	var how := "tap the Wheels button" if PROMPTS.device() == "touch" else "press " + PROMPTS.key("cycle_mode")
	if ResourceLoader.exists(FIRST_RIDE_PATH): how = str(load(FIRST_RIDE_PATH).how())
	var body := "%s to switch to the e-bike, or %s beside it." % [how.left(1).to_upper() + how.substr(1), PROMPTS.action("use").to_lower()]
	mission.hud.show_lesson(true, "SWITCH WHEELS", "Hop on Shannon's e-bike", body)

func _mount(p: Node3D):
	dash.phase = "bags"
	bike.visible = false
	p.velocity = Vector3.ZERO
	mission.sound("bicycle_bell")
	mission.hud.popup("Go, go, go!")
	_lesson_t = 6.0
	mission.hud.show_lesson(true, "E-BIKE BOOST", "Hold %s for a boost" % _boost_key(), "The e-bike's motor pushes you along. City Hall first, then the trolley.")
	save_now()

func _boost_key() -> String:
	match PROMPTS.device():
		"touch": return "Sprint"
		"pad": return PROMPTS.key("sprint")
	return PROMPTS.key("sprint")

func _ride(p: Node3D, dt: float):
	dash.clock = float(dash.clock) + dt
	saved.seconds = float(saved.seconds) + dt
	dash.seconds = saved.seconds
	if str(p.mode) == "ebike" and bool(p.get("sprinting")):
		dash.boost = float(dash.boost) + dt
		if float(dash.boost) >= RULES.BOOST_S and not _boost_hinted:
			_boost_hinted = true
			mission.hud.popup("Boost!", PROPS.GREEN, 1.0)
			_lesson_t = minf(_lesson_t, .6)
	if _lesson_t > 0.0:
		_lesson_t -= dt
		if _lesson_t <= 0.0: mission.hud.show_lesson(false)
	if str(dash.phase) == "bags" and rider_xz().distance_to(RULES.BAGS_XZ) < RULES.BAG_M: _grab_bags(p)
	elif str(dash.phase) == "trolley" and rider_xz().distance_to(Vector2(_trolley_at.x, _trolley_at.z)) < RULES.TROLLEY_M and flat_speed() < 7.0: _arrive()
	if float(dash.clock) > RULES.dash_s(mission.level()) and not saved.get("late_said", false):
		saved.late_said = true
		mission.hud.say("Trolley driver", "No rush, we'll wait for you!", 3.0)

func _grab_bags(p: Node3D):
	dash.bags = true; dash.phase = "trolley"
	if is_instance_valid(bags_pile): bags_pile.queue_free()
	bags_rack = PROPS.bags(RULES.BAGS); bags_rack.scale = Vector3.ONE * .55
	p.add_child(bags_rack); bags_rack.position = RACK
	mission.hud.popup("Welcome bags aboard!", PROPS.GOLD)
	mission.sound("party_pickup")
	var shannon: Node3D = mission.content.npcs.get("shannon_lavrine")
	if is_instance_valid(shannon): mission.content._clip(shannon, "wave")
	mission.hud.say("Shannon", "Perfect! Now catch that trolley on Main Street!", 3.0)
	save_now()

func _arrive():
	dash.phase = "done"
	var in_time := float(dash.clock) <= RULES.dash_s(mission.level())
	if is_instance_valid(bags_rack): bags_rack.queue_free()
	if in_time:
		mission.hud.popup("Right on time! Every window waves!", PROPS.GREEN, 2.0)
		PROPS.confetti(root, _trolley_at + Vector3.UP * 3.0, 70)
	else:
		mission.hud.popup("The driver waited. Hop on!", PROPS.GOLD, 2.0)
	mission.sound("trolley_bell", _trolley_at)
	mission.sound("party_cup", null, -3.0)
	for a in group:
		clip(a, "wave"); PROPS.hop(a)
	mission.hud.show_lesson(false)
	mission.hud.say("Delegates", "Thank you! Best welcome ever. See you, Greenville!", 3.0)
	_cheer_t = CHEER_S
	save_now()

func _people(dt: float):
	for i in group.size():
		var a: Node3D = group[i]
		if walk(a, footing(_queue_spot(i)), 1.6, dt):
			face(a, rider().global_position if rider().global_position.distance_to(_trolley_at) < 60.0 else _trolley_at, dt)
			if str(dash.phase) != "done": clip(a, "wave" if rider().global_position.distance_to(_trolley_at) < 40.0 and (i + int(Time.get_ticks_msec() / 1500)) % 3 == 0 else "idle")

# --- the star card and the end of the chapter -----------------------------------------------------
func _show_card():
	_card = true
	var level: int = mission.level()
	var rec: Dictionary = mission.record()
	rec.stars.ebike = RULES.dash_stars(dash, level)
	var stars: Dictionary = rec.stars
	var rows: Array = []
	for b in RULES.BEATS: rows.append([RULES.BEAT_NAMES[b], int(stars.get(b, 1))])
	var total := RULES.overall(stars)
	var pay: int = mission.content.quest_reward(RULES.QUEST)
	var note := "Shannon's e-bike is yours to keep.  +%d Rabbit Bucks" % pay
	var pic: Texture2D = null
	var photo: Dictionary = rec.get("photo", {}) if rec.get("photo") is Dictionary else {}
	for k in ["thumb", "file"]:
		var path := str(photo.get(k, ""))
		if path != "" and FileAccess.file_exists(path):
			var img := Image.load_from_file(path)
			if img and not img.is_empty(): pic = ImageTexture.create_from_image(img); break
	mission.hud.show_card(rows, total, note, pic)
	mission.hud.continued.connect(_continued, CONNECT_ONE_SHOT)
	mission.sound("quest_complete")

func _continued():
	var level: int = mission.level()
	var result := {"stars": RULES.dash_stars(dash, level), "in_time": float(dash.clock) <= RULES.dash_s(level), "boost": snappedf(float(dash.boost), .1),
		"clock": snappedf(float(dash.clock), .1), "seconds": snappedf(float(saved.seconds), .1), "overall": RULES.overall(mission.record().stars)}
	mission.complete(result)

func card_open() -> bool:
	return _card

# --- input and guidance ---------------------------------------------------------------------------------
func use(p: Node3D) -> bool:
	if str(dash.phase) != "bike" or rider_xz().distance_to(_bike_xz()) > USE_M: return false
	p.mode = "ebike"
	mission.content.main._apply_play(p)
	_mount(p)
	return true

func prompt() -> String:
	if str(dash.phase) == "bike" and rider_xz().distance_to(_bike_xz()) <= USE_M: return "%s: ride Shannon's e-bike" % PROMPTS.key("use")
	return ""

func instruction() -> String:
	match str(dash.phase):
		"bike": return "Hop on Shannon's e-bike"
		"bags": return "Grab the welcome bags at City Hall"
	return "Catch the delegates' trolley"

func marks() -> Array:
	match str(dash.phase):
		"bike": return [mark(_bike_xz(), "Shannon's e-bike", "Switch to the e-bike")]
		"bags": return [mark(RULES.BAGS_XZ, "Welcome bags", "Ride through")]
		"trolley": return [mark(Vector2(_trolley_at.x, _trolley_at.z), "The delegates' trolley", "Stop at the trolley")]
	return []

func _update_hud():
	if str(dash.phase) == "bike":
		mission.hud.show_banner(true, "CATCH THE TROLLEY", "Hop on the e-bike to start", -1)
		mission.hud.show_meter(false)
		return
	var left := RULES.dash_s(mission.level()) - float(dash.clock)
	var t := "Trolley leaves in %d:%02d" % [int(maxf(left, 0.0)) / 60, int(maxf(left, 0.0)) % 60] if left > 0.0 else "The driver is waiting for you"
	var text := ("Bags ✓  ·  " if bool(dash.bags) else "Bags at City Hall  ·  ") + t
	mission.hud.show_banner(true, "CATCH THE TROLLEY", text, RULES.dash_stars(dash, mission.level()))
	mission.hud.show_meter(true, "countdown", clampf(left / RULES.dash_s(mission.level()), 0.0, 1.0), "BOOST %s" % ("✓" if float(dash.boost) >= RULES.BOOST_S else "· hold " + _boost_key()))

func on_blocked(blocked: bool):
	if blocked: mission.hud.show_lesson(false)

func end():
	if is_instance_valid(bags_rack): bags_rack.queue_free()
	mission.clear_ebike_loan()
	mission.hud.show_lesson(false)
	if mission.hud.continued.is_connected(_continued): mission.hud.continued.disconnect(_continued)
