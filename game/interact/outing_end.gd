extends PanelContainer
# How every outing ends. She cheers, and a card comes up beside her with the outing's picture: a stamp lands on it, somebody
# in town has something to say, and the first time one small thing goes home to her shelf. The card leaves by itself and never
# takes a button away. While it is up and she stands still, the outing offers itself once more.
const ART = preload("res://ui/hud_art.gd")
const P = preload("res://ui/palette.gd")
const STAMP = preload("res://interact/outing_stamp.gd")
const LAYOUT = preload("res://ui/ui_layout.gd")
const FEEL = preload("res://player/feel_prefs.gd")
const PARTY = preload("res://explore/party_pickup.gd")
const SOUNDS = preload("res://content/handwork/sounds.gd")
const FX = preload("res://content/handwork/fx.gd")
const WIDE := 408.0
const LANDS := .85             # s after the card: the stamp comes down
const COMES := .32
const LEAVES := .45
const BITS := ["ffd15c", "f6a24a", "ea6a78", "7fb7d9", "81b29a", "fff4d6"]
const SECOND := ["", "", "That makes two.", "That makes three.", "Four times now.", "Five. You must like it here."]

var ex: Node
var waiting: Array = []
var now := {}
var t := 0.0
var shown := 0                 # how many endings there were this session (checks)
var last := {}
var _hold := 6.0
var _stamped := false
var _jolt := 0.0
var _picture := TextureRect.new()
var _kicker := Label.new()
var _title := Label.new()
var _words := Label.new()
var _who := Label.new()
var _home := Label.new()
var _gift := Label.new()
var _more := Label.new()
var _stamp := STAMP.new()

func _init(explore: Node = null):
	ex = explore
	name = "OutingEnd"
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false
	offset_transform_enabled = true
	custom_minimum_size.x = WIDE
	size.x = WIDE

func _ready():
	var paper := StyleBoxFlat.new()
	paper.bg_color = P.PAPER
	paper.border_color = P.OAT
	paper.set_border_width_all(3)
	paper.set_corner_radius_all(18)
	paper.content_margin_left = 18
	paper.content_margin_right = 18
	paper.content_margin_top = 14
	paper.content_margin_bottom = 14
	paper.shadow_color = Color(P.INK, .30)
	paper.shadow_size = 12
	paper.shadow_offset = Vector2(0, 5)
	add_theme_stylebox_override("panel", paper)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 7)
	add_child(page)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	page.add_child(top)
	_picture.custom_minimum_size = Vector2(96, 96)
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	top.add_child(_picture)
	var head := VBoxContainer.new()
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	head.size_flags_horizontal = SIZE_EXPAND_FILL
	head.add_theme_constant_override("separation", 1)
	top.add_child(head)
	_line(head, _kicker, ART.bold(), 15, P.MOSS)
	_line(head, _title, ART.heading(), 26, P.INK)
	_line(page, _words, ART.body(), 20, P.INK)
	_line(page, _who, ART.bold(), 16, P.LEATHER)
	_who.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 12)
	page.add_child(foot)
	var brought := VBoxContainer.new()
	brought.alignment = BoxContainer.ALIGNMENT_CENTER
	brought.size_flags_horizontal = SIZE_EXPAND_FILL
	brought.add_theme_constant_override("separation", 0)
	foot.add_child(brought)
	_line(brought, _home, ART.bold(), 15, P.MOSS)
	_line(brought, _gift, ART.heading(), 20, P.INK)
	_line(brought, _more, ART.body(), 17, P.LEATHER)
	_stamp.custom_minimum_size = Vector2(104, 104)
	foot.add_child(_stamp)
	for part in find_children("*", "Control", true, false): part.mouse_filter = MOUSE_FILTER_IGNORE
	LAYOUT.add(self, "tr", 9, {"group": "notice", "coop": true})

func _line(parent: Node, label: Label, font: Font, px: int, color: Color):
	ART.type(label, font, px, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)

# {kind, kicker, title, picture, says, who, gift {name}, extra, count, day, again: Callable, offer: "F to ..."}
func finish(e: Dictionary):
	last = e
	shown += 1
	if ex._toast_tw: ex._toast_tw.kill()
	ex.toast.visible = false          # "8 / 9" is old news now
	_cheer()
	waiting.append(e)
	if now.is_empty(): _next()

func _cheer():
	for rider in PARTY.riders(ex.main):
		if rider.get("parked"): continue
		rider.celebrate(2.2)
		if rider.get("rumble"): rider.rumble.give("find")
		if not FEEL.reduce_motion():
			FX.burst(ex.main, rider.global_position + Vector3.UP * 1.9, FX.DOT, BITS, 26, 3.4, .10, -4.2, 1.5)
			FX.stars(ex.main, rider.global_position + Vector3.UP * 1.6)
	var audio := get_node_or_null("/root/Audio")
	if audio: audio.play_event("victory_chime", null, -3.0)

func _next():
	if waiting.is_empty(): return
	now = waiting.pop_front()
	ex.main.msg = ""      # the card says it all, and in large letters it needs the room of that line
	t = 0.0
	_stamped = false
	var count := int(now.get("count", 1))
	_picture.texture = load(str(now.picture)) if ResourceLoader.exists(str(now.get("picture", ""))) else null
	_kicker.text = str(now.get("kicker", "")).to_upper()
	_title.text = str(now.title)
	_words.text = "“%s”" % now.says if str(now.get("says", "")) != "" else ""
	_who.text = str(now.get("who", ""))
	_words.visible = _words.text != ""
	_who.visible = _words.visible
	var gift: Dictionary = now.get("gift", {})
	_home.text = "FOR YOUR SHELF AT HOME" if not gift.is_empty() else "STAMPED AGAIN" if count > 1 else "STAMPED"
	_gift.text = str(gift.get("name", "")) if not gift.is_empty() else SECOND[count] if count < SECOND.size() else "Number %d. We've stopped counting. Almost." % count
	_gift.visible = _gift.text != ""
	_more.text = str(now.get("extra", ""))
	_more.visible = _more.text != ""
	_stamp.set_stamp(str(now.get("kind", "")), str(now.get("day", "")), count)
	_stamp.lift()
	_hold = clampf(3.6 + .24 * (_words.text + _gift.text + _title.text + _more.text).split(" ", false).size(), 6.5, 11.0)
	modulate.a = 0.0
	visible = true
	reset_size()

func _process(dt: float):
	if now.is_empty(): return
	if not is_instance_valid(ex.main) or ex.main.me() == null:   # back at the title
		visible = false
		now = {}
		waiting.clear()
		return
	if ControllerUI.blocks_gameplay() or ex.photo.active or (ex.main.cutscenes and ex.main.cutscenes.active()):
		visible = false       # the card waits for the map, a talk or the camera
		return
	visible = true
	# With two views side by side the map lies at the right edge of the first one: there the card is smaller, on the left.
	var two: bool = ex.main.coop != null and ex.main.coop.split_active()
	LAYOUT.set_region(self, "tl" if two else "tr")
	scale = Vector2.ONE * (.8 if two else 1.0)
	if size.y > get_combined_minimum_size().y + 1.0: reset_size()   # the lines know how high they are once they have their width
	if LAYOUT.held(self): return
	t += dt
	var there := smoothstep(0.0, COMES, t) * (1.0 - smoothstep(_hold - LEAVES, _hold, t))
	modulate.a = maxf(there, .03)      # the layout only finds a place for what can be seen
	var calm := FEEL.reduce_motion()
	offset_transform_pivot = size * .5
	_jolt = move_toward(_jolt, 0.0, dt * 6.0)
	offset_transform_position = Vector2(0 if calm else 46.0 * (1.0 - smoothstep(0.0, COMES, t)) + 3.0 * _jolt, 0 if calm else 4.0 * _jolt)
	offset_transform_rotation = 0.0 if calm else -.012 + .010 * _jolt
	if not _stamped and t >= LANDS:
		_stamped = true
		_stamp.press()
		_jolt = 1.0
		SOUNDS.play(self, "press", null, -2.0, 1.12)
		for rider in PARTY.riders(ex.main):
			if rider.get("rumble"): rider.rumble.give("bump", .45)
	if t >= _hold:
		visible = false
		now = {}
		_next()

# Once more, for as long as the card is up and she has stopped (explore/secrets.gd puts it on the prompt line, after everything else).
# Not while something else is said down there: button, message and card together have no room in large letters.
func offer(sec: Node, p: Node3D):
	if now.is_empty() or t < LANDS or t >= _hold - LEAVES or not visible or Vector2(p.velocity.x, p.velocity.z).length_squared() > 2.25: return
	var hud: Node = ex.main.get_node_or_null("HUD")
	if hud and hud.toast.visible: return
	var again: Callable = now.get("again", Callable())
	if again.is_valid(): sec.offer(str(now.get("offer", "F to go again")), _again.bind(again))

func _again(run: Callable):
	t = maxf(t, _hold - LEAVES)
	run.call()
