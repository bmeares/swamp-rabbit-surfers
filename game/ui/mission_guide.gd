extends CanvasLayer
const ART = preload("res://ui/hud_art.gd")
const PROMPTS = preload("res://ui/input_prompts.gd")
const DIFF = preload("res://content/difficulty.gd")
const LAYOUT = preload("res://ui/ui_layout.gd")
const WORDS = preload("res://ui/hud_words.gd")
# One readable objective, one world beacon and a smooth camera-relative arrow.
var main: Node
var card: Label
var heading: Label
var navigation: Label
var task_progress: ProgressBar
var progress_label: Label
var panel: PanelContainer
# The goal is one short line (obj_panel) that comes with a new goal or progress and when she stops for a moment, and goes
# again: tell(). The whole card comes only when she asks for it, with D-pad up or Pause -> Show mission: peek().
const PEEK_S := 6.0
const PEEK_FADE := 0.8
var peek_t := 99.0            # seconds since the last peek
var _fade := 0.0
var road_arrows: MultiMeshInstance3D
var road_timer := 0.0
# b33 calm arrows: route-pinned road markings. Each live arrow: {pos, tpos (Vector3), rot, trot (Quaternion), a, ta
# (opacity now / wanted), s (arc length), ver (route version), k (slot along the route)}.
const ARROW_SPACING := 10.0   # m between arrows along the route
const ARROW_AHEAD := 115.0    # m of route ahead that carries arrows
const ARROW_MAX := 16
const ARROW_LIFT := 0.2       # m above the drawn surface (the shader draws no depth, so no fight with the road)
const ARROW_LANE := 2.0       # m right of the street centre line (b33 QA: off the double yellow)
var arrows: Array[Dictionary] = []
var _arrow_s := -1.0          # smoothed arc length of the player along the route
var _arrow_ver := -1
const NO_WINDOW := Vector3i(0, -1, -9)
var _arrow_window := NO_WINDOW  # first and last slot along the route, and the route's version, the arrows were handed out for
var _arrows_rest := false     # all of them are in place at their full strength
var _wp_init := false
var _arrow_id := 0
var waypoint: Polygon2D
var beacon: Node3D
var parcel: MeshInstance3D
var beam: MeshInstance3D
var outing := {}  # session-only guidance for the current Scrapbook activity
var near_action := "Meet here"
var _near_m := 5.0            # from here on the card says near_action: with a person exactly where F talks to them
var _map_hint := ""
var own_route := false        # the story draws its own route on the ground (A Greenville Welcome's gold line): no road arrows
var target := Vector3.INF
var timer := 0.0
var progress_t := 0.0
var summary := ""
var objective_key := ""
var dp := 1.0
var road = preload("res://content/road_guidance.gd").new()
var route_map: Control
var map_timer := 0.0
var onboarding: CanvasLayer
var lore_notes: CanvasLayer
const LINE_S := 3.8           # s the line stays
const STOP_S := 6.0           # s she stands still before it comes back, at most once per STOP_COOLDOWN
const STOP_COOLDOWN := 45.0   # s between automatic stand-still reminders for the same objective
var line_t := 99.0            # s the line has been read
var _still := 0.0
var _still_cd := 0.0
var _was_near := false
var _there := false
var _worked := ""             # the goal whose bar was looked at last
var obj_panel: PanelContainer
var obj_line: Label
var _obj_fade := 0.0
var _obj_dist := ""
var _line_text := ""          # what the quiet line was last laid out for: words, distance, screen
var _line_view := Vector2.ZERO
const ROUTE_S := 0.1          # the route is followed ten times a second; the arrows glide in between
var _road_t := 0.0
var _road_aim := Vector2.INF
var _resting := false         # hidden and faded out: nothing to do before it may show again

func _ready():
	layer = 9
	panel = PanelContainer.new()
	panel.name = "MissionPanel"
	# b35 (Bennett): no Help / Minimize / Hide buttons. The card is a quiet, non-interactive peek: it fades in for a
	# few seconds when a mission starts or its step changes, then fades away; the map always shows the full card.
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.theme = main.MENUS.make_theme()
	panel.add_theme_stylebox_override("panel", ART.sign(ART.PAPER, 22, 18, 11))
	panel.modulate.a = 0.0
	add_child(panel)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 3)
	panel.add_child(column)
	heading = Label.new()
	ART.type(heading, ART.heading(), 22, ART.INK)
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(heading)
	card = Label.new()
	card.name = "CurrentMission"
	card.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	card.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ART.type(card, ART.body(), 18, ART.INK)
	column.add_child(card)
	navigation = Label.new()
	navigation.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	navigation.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ART.type(navigation, ART.bold(), 16, ART.JADE)
	column.add_child(navigation)
	task_progress = ProgressBar.new()
	task_progress.show_percentage = false
	task_progress.custom_minimum_size.y = 7
	ART.progress(task_progress)
	column.add_child(task_progress)
	task_progress.hide()
	progress_label = Label.new()
	ART.type(progress_label, ART.body(), 16, ART.INK)
	progress_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	progress_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(progress_label)
	progress_label.hide()
	for c in column.get_children(): c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	waypoint = Polygon2D.new()
	waypoint.name = "MissionArrow"
	waypoint.color = ART.HONEY
	waypoint.antialiased = true
	var backing := Node2D.new()
	backing.show_behind_parent = true
	backing.draw.connect(func():
		backing.draw_circle(Vector2.ZERO, 19, ART.PAPER, true, -1, true)
		backing.draw_circle(Vector2.ZERO, 17, ART.PINE, true, -1, true))
	waypoint.add_child(backing)
	add_child(waypoint)
	_build_road_arrows()
	_build_beacon()
	_build_objective_line()
	get_viewport().size_changed.connect(_layout)
	_layout()
	LAYOUT.add(panel, "tc", 2, {"coop": true, "voice": "reply"})  # b39: placed by the overlap arbiter
	# b32: the first-steps walkthrough (and last-used input device) and the Greenville notes ride along.
	onboarding = preload("res://ui/onboarding.gd").new()
	onboarding.main = main
	add_child(onboarding)
	lore_notes = preload("res://ui/lore_notes.gd").new()
	lore_notes.main = main
	add_child(lore_notes)

func _build_objective_line():
	obj_panel = PanelContainer.new()
	obj_panel.name = "ObjectiveLine"
	obj_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	obj_panel.theme = main.MENUS.make_theme()
	var st := ART.sign(ART.PINE, 22, 18, 8)
	st.content_margin_left = 44
	obj_panel.add_theme_stylebox_override("panel", st)
	obj_panel.draw.connect(func(): ART.flower(obj_panel, Vector2(23, obj_panel.size.y * 0.5), 11, ART.HONEY))
	obj_line = Label.new()
	obj_line.name = "Line"
	obj_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	obj_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	obj_line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	ART.type(obj_line, ART.body(), 18, ART.PAPER)
	obj_panel.add_child(obj_line)
	obj_panel.modulate.a = 0.0
	obj_panel.visible = false
	add_child(obj_panel)
	LAYOUT.add(obj_panel, "tc", 3, {"voice": "goal"})

# Whether something full-screen owns the view: a cutscene / story scene or photo mode (the HUD rules cover the rest).
func _cinematic() -> bool:
	var cs = main.get("cutscenes")
	if cs and cs.has_method("active") and cs.active(): return true
	if main.lifestyle and main.lifestyle.get("director") and is_instance_valid(main.lifestyle.director.get("panel")): return true
	var ix := get_node_or_null("/root/Interact")
	var ex = ix.get("explore") if ix else null
	return ex != null and ex.get("photo") != null and bool(ex.photo.get("active"))

func objective_text() -> String:
	if card == null or card.text == "": return ""
	var words: String = progress_label.text if _work_t > 0.0 and progress_label.text != "" else WORDS.goal(card.text)
	var left := _seconds_left()
	return words + ((" · " + _obj_dist) if _obj_dist != "" else "") + (" · %d s" % ceili(left) if left <= LAST_S else "")

# Show the goal line for a moment.
func tell():
	line_t = 0.0

func _tick_objective(dt: float, showing: bool):
	if obj_panel == null: return
	var p: Node3D = main.me()
	var moving: bool = p != null and p.get("velocity") != null and Vector2(p.velocity.x, p.velocity.z).length() > 0.4
	if _still_cd > 0.0: _still_cd = maxf(0.0, _still_cd - dt)
	var was := _still
	_still = 0.0 if moving or not showing else _still + dt
	if was < STOP_S and _still >= STOP_S and _still_cd <= 0.0 and line_t >= LINE_S and _fade <= 0.02:
		_still_cd = STOP_COOLDOWN
		tell()
	var held: bool = not LAYOUT.may(obj_panel) or main.get("begin_pending") == true     # nobody reads it under the loading picture
	_work_t -= dt
	var played: bool = _live()
	if showing and not held and _fade <= 0.02: line_t += dt
	var on: bool = showing and card.text != "" and not _there and not _cinematic() and _fade < 0.02 and peek_t >= PEEK_S
	# Split panes already name the current goal. Keep the live timer and
	# progress updates, plus the full mission card on demand.
	if not played and main.get("coop") and main.coop.split_active(): on = false
	var want := 1.0 if on and (played or (line_t < LINE_S and not LAYOUT.yielding(obj_panel))) else 0.0
	_obj_fade = move_toward(_obj_fade, want, dt / 0.25)
	if held: _obj_fade = minf(_obj_fade, LAYOUT.ASKING)
	obj_panel.modulate.a = _obj_fade
	obj_panel.visible = _obj_fade > 0.01
	LAYOUT.set_voice(obj_panel, "" if played else "goal")
	if not obj_panel.visible: return
	var size := get_viewport().get_visible_rect().size
	var words := objective_text()
	if _line_text == words and _line_view == size: return
	_line_text = words
	_line_view = size
	obj_line.text = words
	var fs := obj_line.get_theme_font_size("font_size")
	var text_w: float = obj_line.get_theme_font("font").get_string_size(obj_line.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var w := minf(text_w + obj_panel.get_theme_stylebox("panel").get_minimum_size().x + 2.0, size.x * 0.6)
	obj_panel.size = Vector2(w, 0)
	obj_panel.reset_size()
	obj_panel.size.x = w
	obj_panel.position.x = (size.x - w) * 0.5

# Something runs that she has to see all the time: warm bread against the clock, the work at this very spot, or the last
# minute of a mission with a time limit.
const LAST_S := 60.0
var _work_t := 0.0
func _live() -> bool:
	return (main.get("bakery") and main.bakery.timed) or _work_t > 0.0 or _seconds_left() <= LAST_S

func _seconds_left() -> float:
	if main.content == null or main.free_play() or _diff_level() == DIFF.EASY: return INF
	var id := objective_key.get_slice(":", 0)
	var run: Dictionary = main.content.st().get("quests", {}).get(id, {})
	var q: Dictionary = main.content.data.quests.get(id, {})
	if run.is_empty() or q.is_empty() or q.get("untimed", false): return INF
	return maxf(0.0, DIFF.mission_seconds(main, q) - float(run.get("elapsed", 0.0)))

func _layout():
	var touch: bool = preload("res://ui/touch_controls.gd").wanted()
	dp = preload("res://ui/touch_scroll.gd").dp(get_viewport()) if touch else 1.0
	var size := get_viewport().get_visible_rect().size
	var portrait := size.y > size.x
	var width := minf(size.x - 32 * dp, (390 if touch else clampf(size.x * 0.42, 480.0, 600.0)) * dp)  # b40 UX: a short wide block
	if not portrait: width = minf(width, size.x * 0.48)
	panel.position = Vector2((size.x - width) * 0.5, (106 * dp if touch and portrait else 18 * dp))
	panel.size.x = width
	panel.custom_minimum_size.x = width
	panel.reset_size()
	heading.add_theme_font_size_override("font_size", int(22 * dp))
	obj_line.add_theme_font_size_override("font_size", int(18 * dp))
	_line_view = Vector2.ZERO
	card.add_theme_font_size_override("font_size", int(18 * dp))
	navigation.add_theme_font_size_override("font_size", int(16 * dp))
	progress_label.add_theme_font_size_override("font_size", int(16 * dp))
	waypoint.polygon = PackedVector2Array([Vector2(0,-13),Vector2(10,9),Vector2(0,5),Vector2(-10,9)])
	waypoint.scale = Vector2.ONE * dp

func _build_beacon():
	beacon = Node3D.new()
	beacon.name = "MissionBeacon"
	main.add_child.call_deferred(beacon)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(ART.HONEY, 0.28)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam = MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = .7
	mesh.bottom_radius = 1.15
	mesh.height = 24
	mesh.radial_segments = 16
	beam.mesh = mesh
	beam.material_override = mat
	beam.position.y = 12
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beacon.add_child(beam)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.3
	torus.outer_radius = 1.48
	torus.rings = 24
	torus.ring_segments = 8
	ring.mesh = torus
	ring.position.y = .12
	var solid: StandardMaterial3D = mat.duplicate()
	solid.albedo_color = ART.HONEY
	solid.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	ring.material_override = solid
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beacon.add_child(ring)
	parcel=MeshInstance3D.new()
	parcel.name="PorchBag"
	parcel.mesh=preload("res://world/market/bread_bag.res")
	parcel.scale=Vector3.ONE*1.76
	parcel.position.y=.64
	parcel.visible=false
	beacon.add_child(parcel)
	beacon.visible = false

# b33 QA: _process stops when the tree pauses, so the "hide while paused" test below never ran and the guide card stayed
# frozen on screen behind the (translucent) pause menu, overlapping its tabs. Hide it as the pause lands; the next
# _process after unpausing restores it.
func _notification(what):
	if what == NOTIFICATION_PAUSED:
		for c in [panel, card, obj_panel]:
			if is_instance_valid(c): c.visible = false

func visiting() -> bool:
	return main and main.content and (main.get("bakery") or ((main.content.get("visiting") or not outing.is_empty()) and main.free_play()))

func set_outing(stop:Dictionary):
	visit_changed()
	outing = stop

# No pin persists in the city or on either map after greeting a neighbor.
func visit_changed():
	outing = {}
	refresh_destination()

# A temporary bread route can be laid over a pinned outing. Finishing or
# returning the bag restores that outing without changing the player's pin.
func refresh_destination():
	timer = 0.0
	target = Vector3.INF
	objective_key = ""
	road.destination = Vector2.INF
	road.path.clear()
	_road_aim = Vector2.INF
	arrows.clear()
	if is_instance_valid(beacon): beacon.visible=false
	_obj_dist = ""
	card.text = ""
	_wp_init = false
	if is_instance_valid(route_map): route_map.queue_redraw()

func _process(dt):
	# Labels reflow one layout pass after a resize or objective change.
	panel.size.y = panel.get_combined_minimum_size().y
	if not main.get("menus") or not main.get("lifestyle"): return
	if not is_instance_valid(route_map) and main.map:
		route_map = Control.new()
		route_map.name = "MissionRoute"
		route_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
		main.map.add_child(route_map)
		route_map.draw.connect(_draw_route)
	map_timer -= dt
	if map_timer<=0 and is_instance_valid(route_map):
		map_timer = .1
		if main.map.visible: route_map.queue_redraw()
	var p = main.me()
	if not beacon.is_inside_tree(): return
	var story: Node=main.get_node_or_null("StoryCoop")
	var shared: Dictionary=story.guidance() if story and story.guest() else {}
	var baking:bool=not not main.get("bakery")
	var following_host: bool=not baking and not shared.is_empty()
	var personal: bool = not following_host and visiting()
	var arena = main.world_missions.arena if main.world_missions else null
	var showing: bool = p != null and (following_host or personal or not main.free_play()) and (personal or not main.save.get("mission_guidance_hidden",false)) \
		and main.menus.title_ui == null and not get_tree().paused and not main.lifestyle.inside and main.lifestyle.concert_return.is_empty() \
		and not (arena and arena.active()) and not (onboarding and onboarding.stage == "welcome") \
		and not preload("res://ui/input_guard.gd").competition_active(main) and not ControllerUI.blocks_gameplay()
	if showing and main.content and main.content.get("seat_kind") not in ["",null]: showing = false
	if not showing and _resting: return
	_tick_peek(dt, showing)
	_tick_objective(dt, showing)
	_resting = not showing and _fade <= 0.0 and _obj_fade <= 0.0
	if not showing:
		if is_instance_valid(road_arrows): road_arrows.hide()
		waypoint.hide()
		beacon.hide()
		task_progress.visible = false
		progress_t = 0.0
		return
	if main.content == null and not following_host:
		waypoint.hide()
		beacon.hide()
		return
	progress_t -= dt
	if progress_t <= 0.0:
		progress_t = .1
		_show_progress(shared, following_host)
	timer -= dt
	var look_again: bool = timer <= 0  # 4x a second: where to, and the words for it
	if look_again:
		timer = .25
		var next_summary: String = "Co-op · %s\n%s" % [str(shared.get("title","Shared adventure")),str(shared.get("objective","Follow the host"))] if following_host else main.content.mission_text()
		var next_key: String = "coop:%s:%d:%s" % [str(shared.get("id","")),int(shared.get("step",-1)),str(shared.get("objective",""))] if following_host else _objective_key(next_summary)
		if baking:
			next_summary="Bakery run  ·  %d / 3\n%s"%[main.bakery.stop,main.bakery.street]
			next_key="bread:%s"%main.bakery.street
		elif personal and not outing.is_empty():
			next_summary = outing.title + "\n" + outing.label
			next_key = "outing:%s:%d" % [outing.id,outing.step]
		elif personal:
			var id: String = main.content.visiting
			next_summary = main.content.NEIGHBORS.STOPS[id].place + "\nVisit " + main.content.npc(id).name
			next_key = "visit:" + id
		if next_key!=objective_key: tell()
		objective_key = next_key
		summary = next_summary
		var lines := summary.split("\n", true, 1)
		heading.text = lines[0]
		card.text = short_objective(lines[1] if lines.size() > 1 else lines[0])
		target = Vector3.INF
		near_action = "Meet here"
		own_route = false
		var person := false
		if baking:
			target=main.target
			near_action="Leave bread"
		elif following_host:
			var point: Array=shared.get("target",[])
			if point.size()==3: target=Vector3(point[0],point[1],point[2])
			near_action=str(shared.get("near_action","Help here")) if shared.get("can_help",false) else "Wait for the host"
		elif personal and not outing.is_empty():
			target = outing.position
			near_action = outing.action
		elif personal:
			var neighbor = main.content.npcs.get(main.content.visiting)
			if is_instance_valid(neighbor): target = neighbor.global_position; person = true
			near_action = "Say hello"
		else:
			var marks: Array = main.content.story_marks()
			if not marks.is_empty():
				near_action = marks[0].get("near_action", "Meet here")
				own_route = bool(marks[0].get("own_route", false))
				var at: Vector2 = marks[0].xz
				target = marks[0].get("position", main.ground(at))
				for npc in main.content.npcs.values():
					if at.distance_squared_to(Vector2(npc.position.x, npc.position.z)) < 1: target = npc.global_position; person = true
		_near_m = main.content.TALK_R if person else 5.0
		_map_hint = "Tap Map" if PROMPTS.device()=="touch" else PROMPTS.key("map") + " Map"
		if main.has_method("map_block_reason") and main.map_block_reason() != "": _map_hint = ""  # b36: no map hint while a story beat blocks the map
	if not target.is_finite():
		if is_instance_valid(road_arrows): road_arrows.hide()
		waypoint.hide()
		beacon.hide()
		arrows.clear()
		road.path.clear()
		road.destination = Vector2.INF
		_road_aim = Vector2.INF
		_obj_dist = ""
		navigation.hide()
		return
	var at := Vector2(p.global_position.x,p.global_position.z)
	var distance := at.distance_to(Vector2(target.x,target.z))
	var aim := target
	var following_rider := not baking and personal and outing.has("trail")
	if following_rider:
		own_route = true
		var next: Vector2 = road.follow_trail(at,outing.trail)
		aim = Vector3(next.x,p.global_position.y,next.y)
	elif own_route:
		_road_aim = Vector2.INF
		road.path.clear()
		road.destination = Vector2.INF
	else:
		_road_t += dt
		if look_again or _road_t >= ROUTE_S:
			_road_aim = road.update(at,Vector2(target.x,target.z),_road_t,p.global_position.y,target.y)
			_road_t = 0.0
		var same_level := absf(p.global_position.y - target.y) <= 3.5
		if road.ready and road.path.size() >= 2 and not road._final and not road.looking() and (distance >= 15.0 or not same_level) and _road_aim.is_finite():
			aim = Vector3(_road_aim.x, p.global_position.y, _road_aim.y)
	if is_instance_valid(road_arrows): road_arrows.show()
	_tick_arrows(dt, at)
	var delta: Vector3 = aim - p.global_position
	if beacon.global_position != target: beacon.global_position = target
	beacon.visible = (baking or outing.is_empty()) and distance > 3.5 and not (main.content and main.content.flight.flying())   # in the air the gold ring is the mark
	parcel.visible=baking
	# never from the inside: with the camera in the beam the whole picture turns to light
	beam.visible=(not baking or distance>34.) and (p.cam==null or Vector2(p.cam.global_position.x-target.x,p.cam.global_position.z-target.z).length()>2.2)
	# near by, the light gives way to whoever stands in it; the ring stays
	if beam.visible: (beam.material_override as StandardMaterial3D).albedo_color.a = .28 * smoothstep(9.0, 26.0, distance)
	if baking:
		parcel.rotation.y=atan2(-delta.x,-delta.z)
		parcel.position.y=1.11+.094*sin(main.clock*2.4)
	var same_level_near := own_route or absf(p.global_position.y - target.y) <= 3.5
	var near: bool = distance < _near_m and same_level_near and not following_rider
	_there = near and near_action in ["Meet here", "Say hello"]      # a person needs no words, the button says it
	if near and not _was_near and not _there: tell()
	_was_near = near
	var local: Vector3 = (p.cam.global_basis if p.cam else p.global_basis).inverse() * delta
	if look_again:
		var use_road_text: bool = road.ready and (following_rider or not own_route)
		var direction := "Ahead" if absf(local.z) >= absf(local.x) and local.z < 0 else "Turn around" if absf(local.z) >= absf(local.x) else "To your right" if local.x > 0 else "To your left"
		var how_far: String = preload("res://ui/units.gd").distance(road.remaining if use_road_text else distance)
		var hint := _map_hint
		var at_near := distance < _near_m and same_level_near
		_obj_dist = how_far if not at_near else near_action
		if baking and main.bakery.timed:
			hint="%d s"%maxi(0,ceili(main.target_end-main.clock))
			_obj_dist+=" · "+hint
		navigation.text = "%s  ·  %s%s" % [near_action if at_near else road.instruction if use_road_text else direction, how_far, (" · " + hint) if hint != "" else ""]
	navigation.show()
	if main.get("coop") and main.coop.split_active():
		# A second floating arrow would cover the playfield and can glide
		# through another seat after a layout change.
		waypoint.hide()
		_wp_init = false
		return
	var pointing := false
	if distance > 4 and p.cam and (not following_rider or road.off_route>10.):
		var size := get_viewport().get_visible_rect().size
		var ucam: Camera3D = p.cam
		var off := Vector2.ZERO
		var point: Vector2 = preload("res://ui/viewport_pixels.gd").project(ucam,aim + Vector3.UP * 1.0,Rect2(off,size))
		if ucam.is_position_behind(aim): point = off + Vector2(0 if local.x < 0 else size.x, size.y * .55)
		var top: float = maxf((panel.position.y+panel.size.y if panel.visible else 0.0) + 24 * dp, 100 * dp)
		var wp := Vector2(clampf(point.x, off.x + 24 * dp, off.x + size.x - 24 * dp), clampf(point.y, top, size.y - 120 * dp))
		wp = LAYOUT.beside(wp, 24 * dp, size.y - 120 * dp)  # below a card or the clock, never on it
		var wr := Vector2(local.x, local.z).angle() + PI / 2
		var k := 1.0 - exp(-10.0 * dt)  # b33: eased, not snapped (the camera's own jitter no longer shakes it)
		waypoint.position = wp if not _wp_init else waypoint.position.lerp(wp, k)
		waypoint.rotation = wr if not _wp_init else lerp_angle(waypoint.rotation, wr, k)
		_wp_init = true
		# A sighting or a stamp can briefly occupy the projected point.
		# Keep tracking it behind the paper. Don't draw over the message.
		var ix := get_node_or_null("/root/Interact")
		var toast: Control = ix.explore.toast if ix and ix.explore else null
		pointing = not (is_instance_valid(toast) and toast.is_visible_in_tree() and toast.get_global_rect().grow(20. * dp).has_point(waypoint.position))
	# With the small map and the blue line on the road the arrow only helps when she has lost them, or asks.
	var hud: Node = main.get_node_or_null("HUD")
	var mapped: bool = hud != null and hud.minimap != null and hud.minimap.is_visible_in_tree()
	var lost: bool = own_route or not mapped or (road.ready and road.off_route > 25.0)
	waypoint.visible = pointing and (lost or _obj_fade > 0.5 or _fade > 0.5)

# How far along the errand is, looked up ten times a second.
func _show_progress(shared: Dictionary, following_host: bool):
	var progress:Dictionary={"visible":float(shared.get("progress",-1))>=0,"max":1.0,"value":float(shared.get("progress",0)),"label":str(shared.get("progress_label",""))} if following_host else main.world_missions.guidance_progress() if main.world_missions and main.world_missions.has_method("guidance_progress") else {}
	task_progress.visible=progress.get("visible",false);progress_label.visible=task_progress.visible
	if task_progress.visible:
		var value := float(progress.get("value",0))
		# A route whose stops fill while she waits in them: its bar has to be seen while it fills, not on the way there.
		if value>task_progress.value and _worked==objective_key and main.world_missions and main.world_missions.step_running(objective_key.get_slice(":",0)): _work_t=2.0
		elif _worked==objective_key and value<task_progress.max_value and int(4.0*value/task_progress.max_value)>int(4.0*task_progress.value/task_progress.max_value) and main.content and main.content.active_side_quest()!="": tell()   # skating, climbing: every quarter of the way
		_worked=objective_key
		task_progress.max_value=maxf(1,progress.get("max",1));task_progress.value=value;progress_label.text=progress.get("label","")

# b40 UX: J / D-pad up ("quest_log") re-peeks the mission card instead of the legacy quest-log text panel, so "what's
# next" lives in one place. content.gd calls this first; false (free play, no card) keeps the old log toggle there.
func on_quest_log() -> bool:
	var story: Node=main.get_node_or_null("StoryCoop") if main else null
	if story and story.guest() and story.shared(): peek();return true
	if visiting():
		peek()
		return true
	LAYOUT.ask()     # the clock, the balance and the place, in Free Play too
	if main == null or main.free_play() or main.content == null: return false
	if main.save.get("mission_guidance_hidden", false):
		main.save["mission_guidance_hidden"] = false
		if main.lifestyle: main.lifestyle.save()
	if main.content.get("log_panel") and main.content.log_panel.visible: main.content.log_panel.visible = false
	peek()
	return true

# Show the whole card for PEEK_S seconds, with the clock, the balance and the place (D-pad up, Pause -> "Show mission").
func peek():
	peek_t = 0.0
	line_t = LINE_S
	if LAYOUT.asked_until < Time.get_ticks_msec() + 1000: LAYOUT.ask(int((PEEK_S + PEEK_FADE) * 1000.0))

func _tick_peek(dt: float, showing: bool):
	if showing and not LAYOUT.held(panel): peek_t += dt  # b39: a held card keeps its peek
	# b47 (Bennett): no card without an objective. With no target and no objective text the card was blank except the
	# "Explore, revisit friends" line, so it stays down.
	var has_card: bool = target.is_finite() or (card.text.strip_edges() != "" and heading.text.strip_edges() != "")
	var want := 1.0 if showing and peek_t < PEEK_S and has_card else 0.0
	_fade = move_toward(_fade, want, dt / (0.35 if want > _fade else PEEK_FADE))
	panel.modulate.a = _fade
	panel.visible = showing and _fade > 0.01
	card.visible = panel.visible

func _draw_route():
	var story: Node=main.get_node_or_null("StoryCoop")
	if (main.free_play() and not visiting() and not (story and story.guest() and story.shared())) or road.path.size()<2: return
	var pixels := PackedVector2Array()
	for point in road.path: pixels.append(main.map.to_map(point))
	route_map.draw_polyline(pixels,ART.ROUTE_EDGE,8,true)
	route_map.draw_polyline(pixels,ART.ROUTE,4,true)
	# An arrow every 30 px of the way that is in the picture; where a ramp winds up on the spot, one is enough.
	var paper := Rect2(Vector2.ZERO,main.map.size)
	var put := PackedVector2Array()
	var next := 22.0
	for i in range(1,pixels.size()):
		var leg := pixels[i]-pixels[i-1]
		var dir := leg.normalized()
		while next<=leg.length():
			var at := pixels[i-1]+dir*next
			next+=30.0
			if not paper.has_point(at) or _crowded(at,put): continue
			put.append(at)
			var side := dir.orthogonal()
			route_map.draw_polyline(PackedVector2Array([at-dir*7+side*4,at,at-dir*7-side*4]),ART.ROUTE_EDGE,2,true)
		next-=leg.length()
	ART.destination(route_map, pixels[-1], 7)

func _crowded(at: Vector2, put: PackedVector2Array) -> bool:
	for other in put:
		if at.distance_squared_to(other)<400.0: return true
	return false

func _build_road_arrows():
	road_arrows = MultiMeshInstance3D.new()
	road_arrows.name = "RoadGuidanceArrows"
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(3.2, 3.2)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://ui/guide_arrow.gdshader")
	mat.set_shader_parameter("color", ART.ROUTE)
	mat.set_shader_parameter("core", ART.PAPER)
	mesh.material = mat
	road_arrows.multimesh = MultiMesh.new()
	road_arrows.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	road_arrows.multimesh.use_custom_data = true
	road_arrows.multimesh.mesh = mesh
	road_arrows.multimesh.instance_count = ARROW_MAX
	road_arrows.multimesh.visible_instance_count = 0
	road_arrows.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# b34: placed from _process, not the physics tick: never physics-interpolated (Deck / Low turn interpolation on)
	road_arrows.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if main: main.add_child.call_deferred(road_arrows)

func _free_slot() -> int:
	var taken := {}
	for ar in arrows: taken[ar.slot] = true
	for i in ARROW_MAX:
		if not taken.has(i): return i
	return -1

func _ground(xz: Vector2, under := false) -> Vector3:
	if main == null or not main.has_method("ground"): return Vector3(xz.x, 0.0, xz.y)
	return main.ground(xz, true) if under else main.ground(xz)

# b33 QA: the route runs on street centre lines, so the chevrons sat on the double yellow and the paint cut through
# them. On a carriageway they move to the right-hand lane (US traffic side) when the whole chevron still fits on the
# street; on trails and narrow lanes they stay centred. Decided once per placed arrow from fixed data: no jitter.
# b47 (Bennett): on foot the chevrons go on the right-hand sidewalk instead: just past the right kerb, when that spot is
# off every carriageway, outside any building footprint and near street level; otherwise the lane rule below applies.
# b48 (b47 leftover: "sidewalk chevrons read faint at 0.55 scale"): pale cyan on light concrete had next to no contrast
# and the 0.55 mark was a thin 1 m stroke, faded out over the nearest 11 m of route (most of what a walker sees). On
# foot the chevron is 0.72 (1.3 m wide on a ~3 m walk), carries a dark teal outline (guide_arrow.gdshader, INSTANCE_CUSTOM.b
# = how far the arrows have eased to the walking look) and fades in over 2-7 m ahead instead of 3-11 m.
const WALK_SCALE := 0.72      # on-foot chevrons are smaller (a ~1.3 m mark on a ~3 m sidewalk)
const WALK_KERB_MAX := 14.0   # m: widest half street searched for the kerb
const WALK_IN := 1.3          # m past the kerb
func _on_foot() -> bool:
	var p = main.me() if main and main.has_method("me") else null
	return p != null and str(p.get("mode")) == "walk"

func _sidewalk_offset(xz: Vector2, right: Vector2, w: Node) -> float:
	if not w.in_carriageway(xz):
		return 0.0  # a trail or a path: stay on it
	var off := 0.5
	while off <= WALK_KERB_MAX and w.in_carriageway(xz + right * off):
		off += 0.5
	if off > WALK_KERB_MAX:
		return -1.0
	var at := xz + right * (off + WALK_IN)
	if w.in_carriageway(at, 0.3) or (w.has_method("_poly_at") and not w._poly_at(at).is_empty()):
		return -1.0
	if absf(_ground(at).y - _ground(xz).y) > 1.2:
		return -1.0  # a wall, a deck edge or a drop, not a kerb
	return off + WALK_IN

func _lane_offset(xz: Vector2, d: Vector2) -> float:
	var w = main.get_node_or_null("World") if main else null
	# Painted crossings already run at right angles to the traffic lane.
	for crossing:Vector2 in preload("res://world/heritage_green.gd").CROSSINGS:
		if xz.distance_squared_to(crossing)<36. and absf(d.dot(preload("res://world/heritage_green.gd").ACROSS))>.84:
			return 0.
	if w == null or not w.has_method("in_carriageway"):
		return 0.0
	var right := Vector2(-d.y, d.x)
	if _walking:
		var sw := _sidewalk_offset(xz, right, w)
		if sw >= 0.0:
			return sw
	for off in [ARROW_LANE, ARROW_LANE * 0.7]:
		if w.in_carriageway(xz + right * (off + 1.5)) and w.in_carriageway(xz + right * off):
			return off
	return 0.0

# Where arrow slot k of the current route sits: on the route at k * spacing, heading smoothed over the bend, on the
# drawn surface (measured once when the arrow is placed, never re-sampled while it lives: no height flicker between
# surfaces), tilted to the slope only when both ends agree (not across a kerb or a deck edge).
func _arrow_target(s: float) -> Array:
	var smp: Array = road.sample(s, 3.0)
	var xz: Vector2 = smp[0]
	var d: Vector2 = smp[1]
	var under: bool = road.is_trail_at(s)
	if not under:
		xz += Vector2(-d.y, d.x) * _lane_offset(xz, d)
	var c := _ground(xz, under)
	var f := _ground(xz + d * 1.1, under)
	var b := _ground(xz - d * 1.1, under)
	var dy := f.y - b.y
	var fwd := Vector3(d.x, dy / 2.2 if absf(dy) < 0.6 and absf((f.y + b.y) * 0.5 - c.y) < 0.25 else 0.0, d.y).normalized()
	var right := fwd.cross(Vector3.UP).normalized()
	var up := right.cross(fwd)
	return [c + up * ARROW_LIFT, Basis(right, up, -fwd).get_rotation_quaternion()]

# Per frame: which slots of the route ahead should show, fade them in / out, glide any arrow whose spot moved (a new
# route) instead of popping it, and write the MultiMesh. A dozen arrows: cheap.
var _walking := false
var _arrow_k := 1.0           # drawn chevron scale, eased between riding (1) and walking (WALK_SCALE)
# Only arrows that fade or glide are written, and while she stands still none is.
func _tick_arrows(dt: float, at: Vector2):
	if not is_instance_valid(road_arrows):
		return
	var mm := road_arrows.multimesh
	if arrows.is_empty() and mm.visible_instance_count != 0:  # the list was cleared: leave no ghosts in its slots
		for i in ARROW_MAX: mm.set_instance_custom_data(i, Color(0.0, 0.0, 0.0, 0.0))
		mm.visible_instance_count = 0
		_arrow_window = NO_WINDOW
	var walking := _on_foot()
	if walking != _walking:  # on / off the rider: every placed arrow glides to its new spot (lane <-> sidewalk)
		_walking = walking
		for ar in arrows: ar.ver = -2
		_arrow_window = NO_WINDOW
	var arrow_k := move_toward(_arrow_k, WALK_SCALE if _walking else 1.0, dt * 1.5)
	var resized := arrow_k != _arrow_k
	_arrow_k = arrow_k
	var was_s := _arrow_s
	var window := Vector3i(0, -1, _arrow_ver)  # none wanted
	var p: Node3D = main.me() if main and main.has_method("me") else null
	var same_level := p == null or absf(p.global_position.y - target.y) <= 3.5
	var near_goal := not target.is_finite() or (same_level and at.distance_to(Vector2(target.x, target.z)) < 15.0)
	if road.ready and road.path.size() >= 2 and not near_goal and not own_route and (not road.has_method("show_arrows") or road.show_arrows(_diff_level())):  # b39 Hard: lighter arrows
		if road.version != _arrow_ver:
			_arrow_ver = road.version
			_arrow_s = road.progress
		# the player's place along the route, eased: a sideways step or a corner cut cannot jerk the arrow window
		_arrow_s = lerpf(_arrow_s, road.progress, 1.0 - exp(-4.0 * dt))
		if absf(_arrow_s - road.progress) < 0.005: _arrow_s = road.progress
		window = Vector3i(ceili((_arrow_s + 3.0) / ARROW_SPACING), floori(minf(_arrow_s + ARROW_AHEAD, road.length() - 8.0) / ARROW_SPACING), _arrow_ver)
	if window != _arrow_window: _hand_out(window)
	elif _arrows_rest and not resized and _arrow_s == was_s: return
	var kp := 1.0 - exp(-6.0 * dt)
	var walk_look := clampf((1.0 - _arrow_k) / (1.0 - WALK_SCALE), 0.0, 1.0)  # 0 riding .. 1 on foot (outline)
	var near_from := lerpf(3.0, 2.0, walk_look)
	var near_to := lerpf(11.0, 7.0, walk_look)
	var moved := false
	var gone := false
	_arrows_rest = true
	# b34 (Bennett: "when biking on street, the blue navigation arrows flicker"): the instances used to be re-sorted by
	# opacity every frame, so instance i changed arrow whenever a fade crossed another (all the time at bike speed:
	# an arrow fades in / out every ~1 s), and visible_instance_count jumped with them. Under physics interpolation
	# (Deck / Low tier) the renderer drew a re-assigned instance between its old and new arrow's spots for a frame.
	# Now every arrow owns one MultiMesh slot for its whole life; a free slot is drawn at zero opacity.
	for ar in arrows:
		if ar.on:
			var ahead: float = ar.s - _arrow_s  # fade with distance along the route at both ends of the window
			ar.ta = smoothstep(near_from, near_to, ahead) * (1.0 - smoothstep(ARROW_AHEAD - 30.0, ARROW_AHEAD, ahead))
		var write: bool = resized or not ar.still
		if write:
			ar.pos = (ar.pos as Vector3).lerp(ar.tpos, kp)
			ar.rot = (ar.rot as Quaternion).slerp(ar.trot, kp)
			if (ar.pos as Vector3).distance_squared_to(ar.tpos) < 1e-5 and absf((ar.rot as Quaternion).dot(ar.trot)) > 0.99999:
				ar.pos = ar.tpos
				ar.rot = ar.trot
				ar.still = true
			else: _arrows_rest = false
			mm.set_instance_transform(ar.slot, Transform3D(Basis(ar.rot).scaled_local(Vector3.ONE * _arrow_k), ar.pos))
			moved = true
		if ar.a != ar.ta:
			ar.a = move_toward(ar.a, ar.ta, dt * 1.8)  # ~0.5 s fades
			write = true
			if ar.a != ar.ta: _arrows_rest = false
		if write: mm.set_instance_custom_data(ar.slot, Color(ar.a, ar.s, walk_look, 0.0))
		if not ar.on and ar.a <= 0.002: gone = true
	if gone:
		var live: Array[Dictionary] = []
		for ar in arrows:
			if ar.on or ar.a > 0.002: live.append(ar)
			else: mm.set_instance_custom_data(ar.slot, Color(0.0, 0.0, 0.0, 0.0))
		arrows = live
	if not moved and not gone: return
	if arrows.is_empty():
		mm.visible_instance_count = 0
		return
	mm.visible_instance_count = ARROW_MAX
	# the MultiMesh keeps the bounds of its first transforms otherwise, and frustum culling toggled the arrows
	var lo := Vector3.INF
	var hi := -Vector3.INF
	for ar in arrows:
		lo = lo.min(ar.pos)
		hi = hi.max(ar.pos)
	road_arrows.custom_aabb = AABB(lo - Vector3(2, 1, 2), hi - lo + Vector3(4, 2, 4))

# One arrow for every slot from window.x to window.y along the route. An arrow of this route keeps its slot; the others
# fade out, and one that is near a new slot glides over to it.
func _hand_out(window: Vector3i):
	_arrow_window = window
	var spare: Array[Dictionary] = []
	var have := {}
	for ar in arrows:
		ar.on = ar.ver == window.z and ar.k >= window.x and ar.k <= window.y
		if ar.on:
			have[ar.k] = true
			continue
		ar.ta = 0.0
		if ar.ver != window.z: spare.append(ar)
	for k in range(window.x, window.y + 1):
		if have.has(k):
			continue
		var s := float(k) * ARROW_SPACING
		var tg := _arrow_target(s)
		var ar: Dictionary = {}
		for o in spare:  # a new route through the same street: the old arrow glides to its new spot
			if (o.pos as Vector3).distance_to(tg[0]) < 7.0:
				ar = o
				spare.erase(o)
				break
		if ar.is_empty():
			var slot := _free_slot()
			if slot < 0:
				_arrow_window = NO_WINDOW  # all slots busy (old arrows still fading out): this one comes a moment later
				continue
			_arrow_id += 1
			ar = {"pos": tg[0], "rot": tg[1], "a": 0.0, "id": _arrow_id, "slot": slot}
			arrows.append(ar)
		ar.tpos = tg[0]; ar.trot = tg[1]; ar.s = s; ar.k = k; ar.ver = window.z
		ar.on = true
		ar.still = false

func _exit_tree():
	if is_instance_valid(road_arrows): road_arrows.queue_free()
	road.shutdown()
	if is_instance_valid(route_map): route_map.queue_free()
	if is_instance_valid(beacon): beacon.queue_free()

func _objective_key(fallback:String) -> String:
	var quests:Dictionary=main.content.st().get("quests",{})
	var selected:String=main.content.st().get("tracked_world_mission","")
	if selected != "" and main.content.data.quests.has(selected) and not quests.has(selected): return "meet:"+selected
	if not quests.has(selected):
		selected=""
		for id in quests:
			if main.content.data.quests.get(id,{}).get("story",false):selected=id;break
	if selected=="":selected=main.content.active_side_quest()
	if selected=="":return fallback
	var state:Dictionary=quests[selected]
	return "%s:%d:%d:%d"%[selected,int(state.get("step",0)),int(state.get("world_route",{}).get("index",-1)),int(state.get("n",0)) if main.content.step(selected).type=="deliver" else 0]

# b35: the map's mission card when STORY's story_state node is absent (or has no active mission). {} in Free Play
# or when nothing is active or offered. Keys: title, giver, objective, step_text, progress (0..1, or -1), progress_label,
# state ("active" / "next").
func mission_summary() -> Dictionary:
	var story: Node=main.get_node_or_null("StoryCoop") if main else null
	if story and story.guest() and story.shared(): return story.guidance()
	if main == null or main.content == null or main.free_play(): return {}
	var c = main.content
	var quests: Dictionary = c.st().get("quests", {})
	var id := ""
	if main.world_missions and main.world_missions.has_method("tracked_id"): id = main.world_missions.tracked_id()
	if id == "":
		for q in quests:
			if c.data.quests.get(q, {}).get("story", false): id = q; break
	if id == "" and c.has_method("active_side_quest"): id = c.active_side_quest()
	if id == "":
		for q in c.data.quests.values():
			if q.get("story", false) and c.quest_available(q, false): id = q.id; break
	if id == "" or not c.data.quests.has(id): return {}
	var q: Dictionary = c.data.quests[id]
	var active := quests.has(id)
	var lines: PackedStringArray = c.mission_text().split("\n", true, 1)
	var giver: String = str(c.npc(str(q.get("giver", ""))).get("name", "")) if q.get("giver") else ""
	var out := {"id": id, "title": str(q.get("title", lines[0])), "giver": giver, "objective": lines[1] if lines.size() > 1 else _diff_text(str(q.get("description", "")), id),
		"step_text": "", "progress": -1.0, "progress_label": "", "state": "active" if active else "next"}
	if active:
		var n: int = q.get("steps", []).size()
		var stp: int = int(quests[id].get("step", 0))
		out.step_text = "Step %d of %d" % [stp + 1, n]
		out.progress = float(stp) / float(maxi(n, 1))
		var gp: Dictionary = main.world_missions.guidance_progress() if main.world_missions and main.world_missions.has_method("guidance_progress") else {}
		if gp.get("visible", false):
			out.progress_label = str(gp.get("label", ""))
			out.progress = (float(stp) + clampf(float(gp.get("value", 0)) / maxf(1.0, float(gp.get("max", 1))), 0.0, 1.0)) / float(maxi(n, 1))
	return out

# b39 difficulty (content/difficulty.gd, DIFFICULTY's): guarded so the guide never breaks without it
func _diff_level() -> int:
	return DIFF.level(main)

func _diff_text(t: String, id: String) -> String:
	var d = load("res://content/difficulty.gd") if ResourceLoader.exists("res://content/difficulty.gd") else null
	return d.text(main, t, [id]) if d and d.has_method("text") else t

# b39 polish: the peek card carries one objective line; a long instruction keeps its first sentence ("Meet Main St Mike at
# Main St Mike's Pizza." — the beacon and the prompt pill already say "F to talk"). Mission help keeps the full text.
static func short_objective(t: String) -> String:
	t = t.strip_edges()
	if t.length() <= 64: return t
	var i := t.find(". ")
	return t.left(i + 1) if i >= 20 else t
