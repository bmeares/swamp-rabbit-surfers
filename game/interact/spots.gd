# Hidden spots (res://data/content/spots.json, validated by tools/check_content.py): eight real, quiet places along
# the trail and in the parks. Standing inside one (radius_m around x/z, the rider's height over the terrain inside
# above_ground_m: the tower top needs the deck, the tunnel needs its floor, the lawn is under the bridge deck) finds it
# once per save: journal.spots[id] = {date, season, hour, clock, day}, its postcard frame joins journal.frames, and a
# title card fades in for 2 s: small caps "HIDDEN SPOT · 3 OF 8", the name in Fraunces, a gold rule, the two lines
# of lore, and the frame it unlocked. No Rabbit Bucks, no HUD line: a reward for looking, not a chore.
extends Node

const MENUS = preload("res://ui/menus.gd")
const DATA = "res://data/content/spots.json"
const HOLD_S := 2.0
const FADE_IN := 0.6
const FADE_OUT := 0.9

var ex: Node
var list := []                # spots.json "spots"
var default_frame := {}
var card: Control
var shown := 0                # title cards shown this session
var last_found := ""
var _queue := []              # found while photo mode hides the UI: shown after
var _t := 0.0
var _tw: Tween

func _ready():
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	list = d.spots
	default_frame = d.default_frame
	card = _make_card()
	ex.ui.add_child(card)

func frame(id: String) -> Dictionary:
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
	var p: Node3D = ex.rider()
	if p == null:
		return
	if not _queue.is_empty() and not ex.photo.active:
		_show(_queue.pop_front())
	_t -= dt
	if _t > 0.0:
		return
	_t = 0.25
	var j: Dictionary = ex.journal()
	for s in list:
		if not j.spots.has(s.id) and inside(s, p.global_position):
			find(s)
			break

func find(s: Dictionary):
	var j: Dictionary = ex.journal()
	if j.spots.has(s.id):
		return
	j.spots[s.id] = ex.when()
	if s.reward.kind == "frame" and s.reward.id not in j.frames:
		j.frames.append(s.reward.id)
	ex.commit()
	last_found = s.id
	var audio := get_node_or_null("/root/Audio")
	if audio:
		audio.play_event("park_discovered", null, -8.0)  # the discovery chime, softer
	if ex.photo.active:
		_queue.append(s)
	else:
		_show(s)

# --- the title card ------------------------------------------------------------------------------

func _make_card() -> Control:
	var c := Control.new()
	c.name = "SpotCard"
	c.theme = ex.theme
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.visible = false
	var glow := TextureRect.new()  # a soft warm pool of shade behind the text, so it reads over sky and snow
	var g := GradientTexture2D.new()
	g.gradient = Gradient.new()
	g.gradient.set_color(0, Color(MENUS.INK, 0.62))
	g.gradient.set_color(1, Color(MENUS.INK, 0.0))
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.5)
	g.fill_to = Vector2(1.0, 0.5)
	glow.texture = g
	glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glow.stretch_mode = TextureRect.STRETCH_SCALE
	glow.anchor_left = 0.5
	glow.anchor_right = 0.5
	glow.anchor_top = 0.3
	glow.anchor_bottom = 0.3
	glow.offset_left = -520
	glow.offset_right = 520
	glow.offset_top = -170
	glow.offset_bottom = 170
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(glow)
	var v := VBoxContainer.new()
	v.name = "Box"
	v.anchor_left = 0.5
	v.anchor_right = 0.5
	v.anchor_top = 0.3
	v.anchor_bottom = 0.3
	v.offset_left = -330
	v.offset_right = 330
	v.offset_top = -110
	v.grow_vertical = Control.GROW_DIRECTION_BOTH
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 6)
	var k := Label.new()
	k.name = "Kicker"
	k.theme_type_variation = "SmallCaps"
	k.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(k)
	var t := Label.new()
	t.name = "Title"
	t.theme_type_variation = "Heading"
	t.add_theme_font_size_override("font_size", 44)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(t)
	var rule := TextureRect.new()  # a gold rule fading out both ways
	rule.texture = MENUS._gradient(Vector2(1, 0), [[0.0, Color(MENUS.ACCENT, 0.0)], [0.5, Color(MENUS.ACCENT, 0.85)], [1.0, Color(MENUS.ACCENT, 0.0)]])
	rule.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rule.stretch_mode = TextureRect.STRETCH_SCALE
	rule.custom_minimum_size = Vector2(240, 1)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(rule)
	var l := Label.new()
	l.name = "Lore"
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", 18)
	l.add_theme_constant_override("line_spacing", 3)
	v.add_child(l)
	var r := Label.new()
	r.name = "Reward"
	r.theme_type_variation = "SmallCaps"
	r.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	r.add_theme_font_size_override("font_size", 13)
	r.add_theme_color_override("font_color", Color(MENUS.TEXT, 0.72))
	v.add_child(r)
	c.add_child(v)
	return c

func _show(s: Dictionary):
	var i := found_count()
	card.get_node("Box/Kicker").text = "HIDDEN SPOT  ·  %d OF %d" % [i, list.size()]
	card.get_node("Box/Title").text = s.name
	card.get_node("Box/Lore").text = s.lore
	card.get_node("Box/Reward").text = ("POSTCARD FRAME UNLOCKED  ·  %s" % str(s.reward.name).to_upper()) if s.reward.kind == "frame" else ""
	card.visible = true
	card.modulate.a = 0.0
	shown += 1
	if _tw: _tw.kill()
	_tw = create_tween().set_ignore_time_scale(true)
	_tw.tween_property(card, "modulate:a", 1.0, FADE_IN).set_trans(Tween.TRANS_SINE)
	_tw.tween_interval(HOLD_S)
	_tw.tween_property(card, "modulate:a", 0.0, FADE_OUT).set_trans(Tween.TRANS_SINE)
	_tw.tween_callback(func(): card.visible = false)
