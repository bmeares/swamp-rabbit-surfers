extends Node
## Discover a real place on foot or by bike. The height window keeps a rider
## crossing the street above from finding the garden or tunnel below.
const ART = preload("res://ui/hud_art.gd")
const P = preload("res://ui/palette.gd")
const DATA = "res://data/content/spots.json"
const PARTY = preload("res://explore/party_pickup.gd")
const DISCOVERY = preload("res://explore/discovery.gd")
const LAYOUT = preload("res://ui/ui_layout.gd")
const HOLD_S := 2.0
const FADE_IN := 0.6
const FADE_OUT := 0.9

var ex: Node
var list := []                # spots.json "spots"
var default_frame := {}
var card: Control
var shown := 0                # title cards shown this session
var last_found := ""
var suggested_frame := ""
var _queue := []              # [spot, where found] while the camera or another discovery has the screen
var _t := 0.0
var _tw: Tween
var _compact := false

func _ready():
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	list = d.spots
	default_frame = d.default_frame
	card = _make_card()
	ex.ui.add_child(card)

const PASS = preload("res://interact/green_pass.gd")
const TONIGHT = preload("res://events/tonight.gd")
const BASKET = preload("res://explore/flower_basket.gd")
const RIVER_FRAME := {"kind":"frame","id":"reedy_ride","name":"Along the Reedy",
	"border":"#194B43","rule":"#F4BC69","ink":"#FFF1CE"}

func frame(id: String) -> Dictionary:
	if id == BASKET.FRAME.id: return BASKET.FRAME
	if id == TONIGHT.FRAME.id: return TONIGHT.FRAME
	if id==RIVER_FRAME.id: return RIVER_FRAME
	if id==PASS.FRAME.id: return PASS.FRAME
	if id == default_frame.id:
		return default_frame
	for s in list:
		if s.reward.id == id:
			return s.reward
	return {}

func inside(s: Dictionary, pos: Vector3) -> bool:
	if Vector2(pos.x - s.x, pos.z - s.z).length() > float(s.radius_m):
		return false
	var h: float = pos.y - ex.world.terrain.height(pos.x, pos.z)
	return h >= float(s.above_ground_m[0]) and h <= float(s.above_ground_m[1])

func at(pos: Vector3) -> Dictionary:  # the spot this point is in, or {}
	for s in list:
		if inside(s, pos):
			return s
	return {}

func found_count() -> int:
	return list.filter(func(s): return ex.journal().spots.has(s.id)).size()

func _process(dt):
	if not ex.bind():
		return
	# Fast travel moves the bike while loading still covers the city. Start
	# the discovery clock only once the rider gets the view back.
	if ex.main.get("travel_pending"):
		_t = 0.
		return
	var p: Node3D = ex.rider()
	if p == null:
		return
	if not _queue.is_empty() and not ex.photo.active and not card.visible:
		var pending: Array = _queue.pop_front()
		_show(pending[0], pending[1])
	_t -= dt
	if _t > 0.0:
		return
	_t = 0.25
	var j: Dictionary = ex.journal()
	for rider in PARTY.riders(ex.main):
		for s in list:
			if not j.spots.has(s.id) and inside(s, rider.global_position):
				find(s, rider.global_position)
				return

func find(s: Dictionary, at_position := Vector3.INF):
	var j: Dictionary = ex.journal()
	if j.spots.has(s.id):
		return
	j.spots[s.id] = ex.when()
	if s.reward.kind == "frame" and s.reward.id not in j.frames:
		j.frames.append(s.reward.id)
		suggested_frame = s.reward.id
	ex.commit()
	last_found = s.id
	if not at_position.is_finite(): at_position = ex.rider().global_position
	if ex.photo.active or card.visible:
		_queue.append([s, at_position])
	else:
		_show(s, at_position)

# --- the title card ------------------------------------------------------------------------------

# A single paper ticket leaves the road, the clock and the minimap visible.
# Content height follows the wrapped text at every viewport scale.
func _make_card() -> Control:
	var c := PanelContainer.new()
	c.name = "SpotCard"
	c.theme = ex.theme
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.visible = false
	c.set_anchors_preset(Control.PRESET_CENTER_TOP)
	c.grow_horizontal = Control.GROW_DIRECTION_BOTH
	var paper := ART.sign(P.PAPER, 19, 22, 14)
	paper.border_color = P.OAT
	paper.set_border_width_all(2)
	c.add_theme_stylebox_override("panel", paper)
	var v := VBoxContainer.new()
	v.name = "Box"
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 4)
	c.add_child(v)
	_line(v,"Kicker",ART.bold(),13,P.EDGE)
	_line(v,"Title",ART.heading(),28,P.WALNUT)
	_line(v,"Lore",ART.body(),16,P.LEATHER)
	var line := ColorRect.new()
	line.custom_minimum_size = Vector2(142,1)
	line.color = P.OAT
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(line)
	_line(v,"Reward",ART.bold(),13,P.MOSS)
	_line(v,"Park",ART.bold(),14,P.LEATHER)
	v.get_node("Park").hide()
	get_viewport().size_changed.connect(_fit)
	return c

func _line(v: VBoxContainer, title: String, font: Font, px: int, tint: Color):
	var l := Label.new()
	l.name = title
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ART.type(l,font,px,tint)
	v.add_child(l)

func _fit():
	if not is_instance_valid(card) or not card.is_inside_tree(): return
	var available := card.get_parent_area_size()
	var w := minf(538., maxf(264.,available.x - (346. if available.x >= 730. else 36.)))
	if _compact: w = minf(w, 330.0)
	card.anchor_left = .5
	card.anchor_right = .5
	card.offset_left = -w*.5
	card.offset_right = w*.5
	card.offset_top = 63. if available.y>476. else 14.
	card.offset_bottom = card.offset_top

func frame_count() -> int:
	return 5 + list.size() # cream, three outings, a pressed bouquet and the hidden spots

func take_suggestion(pos: Vector3) -> String:
	# Offer the new frame the first time the camera opens at the discovery.
	# Moving on or choosing another frame is respected on subsequent visits.
	var id := suggested_frame
	suggested_frame = ""
	if id in [TONIGHT.FRAME.id, BASKET.FRAME.id] and id in ex.journal().frames: return id
	if id==PASS.FRAME.id and PASS.SITE.BOUNDS.has_point(Vector2(pos.x,pos.z)):return id
	if not id.is_empty() and at(pos).get("reward",{}).get("id","")==id: return id
	return ""

func _show(s: Dictionary, at_position: Vector3):
	DISCOVERY.spot(ex.world, at_position, s.reward)
	var i := found_count()
	# Leave the longer story in the journal when views are divided. Let the
	# same layout as other notices keep this ticket off the navigation aids.
	var coop: Node = ex.main.get("coop")
	_compact = is_instance_valid(coop) and coop.split_active()
	if _compact:
		LAYOUT.add(card, "tc", 12, {"group": "notice", "coop": true, "tween": func(): return _tw, "drop": card.hide})
	else:
		LAYOUT.remove(card)
	card.get_node("Box/Lore").visible = not _compact
	card.get_node("Box/Title").add_theme_font_size_override("font_size", 20 if _compact else 28)
	card.get_node("Box/Kicker").text = "HIDDEN SPOT  ·  %d OF %d" % [i, list.size()]
	card.get_node("Box/Title").text = s.name
	card.get_node("Box/Lore").text = s.lore
	var reward := "NEW FRAME" if _compact else "POSTCARD FRAME UNLOCKED"
	card.get_node("Box/Reward").text = ("%s  ·  %s" % [reward, str(s.reward.name).to_upper()]) if s.reward.kind == "frame" else ""
	card.get_node("Box/Park").hide()
	card.visible = true
	var notes: Node = ex.main.get_node_or_null("InfoCards") if ex.main else null
	if notes and notes.has_method("feature"): notes.feature(card,s.name)
	_fit()
	card.modulate.a = 0.0
	shown += 1
	if _tw: _tw.kill()
	_tw = create_tween().set_ignore_time_scale(true)
	_tw.tween_property(card, "modulate:a", 1.0, FADE_IN).set_trans(Tween.TRANS_SINE)
	_tw.tween_interval(HOLD_S)
	_tw.tween_property(card, "modulate:a", 0.0, FADE_OUT).set_trans(Tween.TRANS_SINE)
	_tw.tween_callback(func(): card.visible = false)
