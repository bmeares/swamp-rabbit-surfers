# Explore: small rewards for looking (docs/CHECKPOINT-explore.md). A child of the Interact autoload that binds to Main
# the way Interact does (it never edits main.gd / player.gd) and owns four pieces:
#   ui/photo_mode.gd       P / R1: the world eases to a stop, a free orbit camera (40-70 mm, tilt, dolly), three grades,
#                          a rule-of-thirds grid, Enter / RT saves a framed, captioned postcard to user://postcards/
#   interact/sit.gd        sit and watch: on a seat, after 3 s without input the day runs at 60x, audio ducks, a caption
#   interact/sightings.gd  the wildlife journal: within 8 m, looking at an animal for 1.5 s stamps "first seen"
#   interact/spots.gd      hidden spots (data/content/spots.json): a quiet title card once, a postcard frame unlock
# Pause menu: JOURNAL and POSTCARDS links under the Paused heading open ui/journal.gd / ui/postcards.gd beside the
# column. Everything persists in save.json under "journal": {species, spots, frames, postcards}. Runs headless too.
extends Node

const MENUS = preload("res://ui/menus.gd")
const CONTENT = preload("res://content/content.gd")
const MONTHS := ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
const DAYS := ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]

var main: Node
var world: Node3D
var photo: Node
var sit: Node
var sightings: Node
var spots: Node
var minigames: Node
var ui := CanvasLayer.new()   # toasts, the hidden-spot title card, the sitting caption
var theme: Theme
var places := {}              # res://data/places.json (parks, neighborhoods); content has its own copy on the host
var profiles := {}
var landmarks := []           # [name, Vector2]
var page: Control             # the open pause page (journal / postcards)
var _pause_seen: Control
var _journal := {}            # a co-op client's own copy (the host's set_save carries no journal back)
var toast: VBoxContainer
var _toast_tw: Tween
var _toast_modal_held := false

func _ready():
	name = "explore"
	process_mode = Node.PROCESS_MODE_ALWAYS  # decorates the pause menu while the tree is paused
	ui.layer = 6
	add_child(ui)
	theme = MENUS.make_theme()
	for l in JSON.parse_string(FileAccess.get_file_as_string("res://data/landmarks.json")):
		landmarks.append([_clean(l.name), Vector2(l.x, l.z)])
	if FileAccess.file_exists("res://data/places.json"):
		places = JSON.parse_string(FileAccess.get_file_as_string("res://data/places.json"))
	profiles = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/profiles.json"))
	for k in ["photo", "sit", "sightings", "spots", "minigames"]:
		var n: Node = load({"photo": "res://ui/photo_mode.gd", "sit": "res://interact/sit.gd", "sightings": "res://interact/sightings.gd",
			"spots": "res://interact/spots.gd", "minigames": "res://interact/minigames.gd"}[k]).new()
		n.name = k
		n.set("ex", self)
		n.process_mode = Node.PROCESS_MODE_PAUSABLE
		set(k, n)
		add_child(n)
	photo.process_priority = 1000  # after main.gd, which re-shows its HUD layer every frame
	_make_toast()

static func _clean(n: String) -> String:  # "Falls Park on the Reedy" stays; "Paris Mountain State Park (Lake Placid)" drops the aside
	return n.get_slice(" (", 0)

# Main / World / the local rider, re-found after a rebuild or a quit to title. False: nothing to do this frame.
func bind() -> bool:
	if main == null or not is_instance_valid(main):
		main = null
		for n in get_tree().root.get_children():
			if n.has_method("me") and n.has_method("ground") and n.get("env") != null:
				main = n
		if main == null:
			return false
	if preload("res://party/input_guard.gd").competition_active(main): return false
	var w: Node3D = main.get_node_or_null("World")
	if w == null or w.terrain == null or main.env == null:
		return false
	world = w
	return true

func rider() -> Node3D:
	return main.me() if main else null

func _party_playing() -> bool:
	if not is_instance_valid(main) and is_inside_tree():
		main=null
		for host in get_tree().root.get_children():
			if host.has_method("me") and host.has_method("ground") and host.get("env")!=null:
				main=host;break
	return is_instance_valid(main) and (main.get("party_session")==true or preload("res://party/input_guard.gd").competition_active(main))

func _process(_dt):
	var bound:=bind()
	if _party_playing():
		if is_instance_valid(toast): toast.hide()
		if _toast_tw: _toast_tw.kill();_toast_tw=null
		_toast_modal_held=false
		return
	_sync_toast_modal()
	if not bound:
		return
	var pu: Control = main.menus.pause_ui if main.menus else null
	if pu and pu != _pause_seen:
		_pause_seen = pu
		if photo.active:
			photo.exit(true)  # Esc from photo mode: leave it, the pause menu opens over the live view
		_decorate(pu)
	elif pu == null:
		_pause_seen = null
		page = null

# --- save ----------------------------------------------------------------------------------------

func st() -> Dictionary:
	return main.econ.get(multiplayer.get_unique_id(), main.save)

# save.journal, created on first use. A new game drops it with the rest of the save.
func journal() -> Dictionary:
	var s := st()
	if not s.get("journal") is Dictionary:
		s.journal = _journal if not _journal.is_empty() and not multiplayer.is_server() else {}
	var j: Dictionary = s.journal
	for k in ["species", "spots"]:
		if not j.get(k) is Dictionary: j[k] = {}
	for k in ["frames", "postcards"]:
		if not j.get(k) is Array: j[k] = []
	_journal = j
	return j

# Host / offline: through main.set_save like content.commit (writes save.json, keeps the HUD line). Co-op client: its
# local save.json only (the host keeps no journal for other peers).
func commit():
	var s := st()
	var uid := multiplayer.get_unique_id()
	if main.econ.has(uid):
		main.set_save.rpc_id(uid, s, main.msg)
	else:
		main.save.journal = journal()
		if not bool(main.get("party_session")):
			FileAccess.open(main.SAVE, FileAccess.WRITE).store_string(JSON.stringify(main.save))

# --- place and time words --------------------------------------------------------------------------

# The caption place: a hidden spot you are in, a landmark within 60 m, the park you are in, a landmark within 250 m,
# the neighborhood, else Greenville.
func place_name(pos: Vector3) -> String:
	var here := Vector2(pos.x, pos.z)
	if spots:
		var s: Dictionary = spots.at(pos)
		if s: return s.name
	var near := _landmark(here, 60.0)
	if near != "": return near
	for pk in places.get("parks", []):
		if CONTENT.in_rings(pk.rings, here):
			return pk.display
	near = _landmark(here, 250.0)
	if near != "": return near
	for np in places.get("neighborhoods", []):
		if CONTENT.in_rings(np.rings, here):
			return profiles.get(np.key, {}).get("display_name", str(np.name).capitalize())
	return "Greenville"

func _landmark(here: Vector2, r: float) -> String:
	var best := ""
	var bd := r
	for l in landmarks:
		if l[1].distance_to(here) < bd:
			bd = l[1].distance_to(here)
			best = l[0]
	return best

static func clock_text(h: float) -> String:  # 18.7 -> "6:42 pm"
	var m := int(round(fposmod(h, 24.0) * 60.0)) % 1440
	var hh := m / 60
	return "%d:%02d %s" % [12 if hh % 12 == 0 else hh % 12, m % 60, "am" if hh < 12 else "pm"]

# {date "Tuesday, September 1", short "Tue Sep 1", season, hour, clock "6:42 pm", day}
func when() -> Dictionary:
	var e: Node3D = main.env
	var ev := get_node_or_null("/root/Events")
	var out := {"season": e.season, "hour": snappedf(e.hour, 0.01), "clock": clock_text(e.hour), "day": e.day}
	if ev and ev.has_method("date"):
		var d: Dictionary = ev.date()
		out.date = "%s, %s %d" % [DAYS[d.weekday], MONTHS[d.month - 1], d.day]
		out.short = ev.date_text()
	else:
		out.date = "Day %d" % (e.day + 1)
		out.short = out.date
	return out

# --- quiet UI: a journal toast (right side), shared by sightings and photo mode ---------------------------

func _make_toast():
	toast = VBoxContainer.new()
	toast.theme = theme
	toast.anchor_left = 1.0
	toast.anchor_right = 1.0
	toast.anchor_top = 0.3
	toast.offset_left = -420
	toast.offset_right = -48
	toast.alignment = BoxContainer.ALIGNMENT_BEGIN
	toast.add_theme_constant_override("separation", 2)
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var k := Label.new()
	k.name = "Kicker"
	k.theme_type_variation = "SmallCaps"
	k.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	toast.add_child(k)
	var t := Label.new()
	t.name = "Title"
	t.theme_type_variation = "Heading"
	t.add_theme_font_size_override("font_size", 28)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	toast.add_child(t)
	var l := Label.new()
	l.name = "Line"
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", 15)
	l.add_theme_color_override("font_color", Color(MENUS.TEXT, 0.82))
	toast.add_child(l)
	toast.modulate.a = 0.0
	toast.visible = false
	ui.add_child(toast)

func show_toast(kicker: String, title: String, line := "", secs := 3.2):
	if _party_playing(): return
	toast.get_node("Kicker").text = kicker.to_upper()
	toast.get_node("Title").text = title
	toast.get_node("Line").text = line
	toast.get_node("Line").visible = line != ""
	toast.visible = true
	if _toast_tw: _toast_tw.kill()
	_toast_tw = create_tween().set_ignore_time_scale(true)
	_toast_tw.tween_property(toast, "modulate:a", 1.0, 0.5)
	_toast_tw.tween_interval(secs)
	_toast_tw.tween_property(toast, "modulate:a", 0.0, 0.9)
	_toast_tw.tween_callback(func(): toast.visible = false)
	_sync_toast_modal()

# Announcements yield to dialogue, maps and other modal screens. Only their
# presentation waits; seasonal/event progress and the rest of the HUD continue.
func _sync_toast_modal():
	if not is_instance_valid(toast): return
	var controls := get_node_or_null("/root/ControllerUI")
	var blocked: bool = controls != null and controls.blocks_gameplay()
	if blocked:
		if toast.visible:
			_toast_modal_held=true
			toast.hide()
		if _toast_modal_held and _toast_tw and _toast_tw.is_valid(): _toast_tw.pause()
	elif _toast_modal_held:
		_toast_modal_held=false
		toast.show()
		if _toast_tw and _toast_tw.is_valid(): _toast_tw.play()

# --- pause menu: JOURNAL · POSTCARDS links, pages beside the column ----------------------------------------

# LinkButtons in the Source Sans small caps (not Buttons: the column's own items stay exactly as menus.gd builds them).
func _decorate(pu: Control):
	var resume: Control = pu.find_child("Resume", true, false)
	if resume == null:
		return
	var row := HBoxContainer.new()
	row.name = "ExploreLinks"
	row.add_theme_constant_override("separation", 14)
	for k in ["Journal", "Postcards"]:
		if row.get_child_count():
			var dot := Label.new()
			dot.text = "·"
			dot.theme_type_variation = "SmallCaps"
			row.add_child(dot)
		row.add_child(_link(k, open_page.bind(k)))
	var v := resume.get_parent()
	v.add_child(row)
	v.move_child(row, resume.get_index())

func _link(text: String, f: Callable) -> LinkButton:
	var b := LinkButton.new()
	b.name = text
	b.text = "%s  %s" % [text.to_upper(), _count(text)]
	b.underline = LinkButton.UNDERLINE_MODE_ON_HOVER
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_font_override("font", theme.get_font("font", "SmallCaps"))
	b.add_theme_font_size_override("font_size", 16)
	b.add_theme_color_override("font_color", MENUS.ACCENT)
	b.add_theme_color_override("font_hover_color", MENUS.GOLD)
	b.add_theme_color_override("font_focus_color", MENUS.GOLD)
	b.add_theme_color_override("font_pressed_color", MENUS.GOLD)
	var fsb: StyleBoxFlat = theme.get_stylebox("focus", "Button").duplicate()
	fsb.content_margin_left = 6
	fsb.content_margin_right = 6
	b.add_theme_stylebox_override("focus", fsb)
	b.pressed.connect(f)
	return b

func _count(k: String) -> String:
	if k == "Journal":
		return "%d / %d" % [journal().species.size(), main.wildlife.SPECIES.size() if main.wildlife else 0]
	return "%d" % journal().postcards.size()

func open_page(k: String) -> Control:
	var pu: Control = main.menus.pause_ui if main.menus else null
	if pu == null:
		return null
	var was: String = page.name if page and is_instance_valid(page) else ""
	if page and is_instance_valid(page):
		page.queue_free()
		page = null
	if was == k:
		return null  # the same link again closes it
	page = load("res://ui/journal.gd" if k == "Journal" else "res://ui/postcards.gd").new()
	page.name = k
	page.set("ex", self)
	pu.add_child(page)
	# The page sits over the pause screen's right-hand column: an opaque card keeps those buttons from showing through.
	var back := Panel.new()
	back.name = "PageBacking"
	back.mouse_filter = Control.MOUSE_FILTER_STOP
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	var MENUS = load("res://ui/menus.gd")
	var sb: StyleBoxFlat = MENUS._box(Color(MENUS.INK, 0.97), Color(MENUS.ACCENT, 0.4), 1, 16, 0, 0)
	back.add_theme_stylebox_override("panel", sb)
	back.offset_left = -16
	back.offset_right = 16
	back.offset_top = -12
	back.offset_bottom = 12
	page.add_child(back)
	page.move_child(back, 0)
	return page
