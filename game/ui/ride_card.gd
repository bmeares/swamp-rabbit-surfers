extends PanelContainer
## What a driver says on the way: their picture, their name and hearts, and the words letter by letter in their own small voice
## (ui/talk_voice.gd). She only ever sees their back, so the picture has the face. It stands above the prompt at the bottom of
## the screen (ui/ui_layout.gd places it) and goes away by itself. crowd/ride_talk.gd says what and when.
const ART = preload("res://ui/hud_art.gd")
const P = preload("res://ui/palette.gd")
const LAYOUT = preload("res://ui/ui_layout.gd")
const WIDE := 430.0          # px a line may be long
const PICTURE := 66.0
const READ_S := 2.0          # s it stays when everything is said, and a little more for every letter
const READ_LETTER := 0.034
var voice: Node
var pitch := 1.0
var _picture := TextureRect.new()
var _name := Label.new()
var _hearts: Control = preload("res://content/hearts.gd").new(14.0)
var _words := Label.new()
var _due := PackedFloat32Array()
var _clock := 0.0
var _until := 0.0

func _ready():
	name = "RideCard"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	modulate.a = 0.0
	hide()
	add_theme_stylebox_override("panel", ART.sign(P.PAPER, 22, 16, 9))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 13)
	add_child(row)
	_picture.custom_minimum_size = Vector2.ONE * PICTURE
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_picture)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 0)
	page.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(page)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	page.add_child(head)
	head.add_child(_name)
	_hearts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_hearts.custom_minimum_size = Vector2(_hearts.heart * 5 + _hearts.gap * 4, _hearts.heart)
	head.add_child(_hearts)
	page.add_child(_words)
	_words.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	for c in find_children("*", "Control", true, false): c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	voice = preload("res://ui/talk_voice.gd").new()
	add_child(voice)
	LAYOUT.add(self, "bc", 3, {"voice": "speech"})
	set_process(false)

# level -1: somebody without a friendship. fresh: a heart has just filled.
func say(id: String, who: String, words: String, level := -1, part := 0.0, fresh := false):
	var picture := "res://sunday/portraits/%s.png" % id
	_picture.texture = load(picture) if ResourceLoader.exists(picture) else null
	_picture.visible = _picture.texture != null
	_name.text = who
	ART.type(_name, ART.bold(), 16, P.MOSS)
	_hearts.visible = level >= 0
	if level >= 0: _hearts.set_value(level, part, fresh)
	if fresh: voice.chime()
	var px := roundi(20.0 * preload("res://ui/a11y_prefs.gd").caption_scale())
	ART.type(_words, ART.body(), px, P.INK)
	_words.text = words
	var wide := ART.body().get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	_words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wide > WIDE else TextServer.AUTOWRAP_OFF
	_words.custom_minimum_size.x = WIDE if wide > WIDE else 0.0
	_words.visible_characters = 0
	_due = preload("res://ui/letters.gd").times(words)
	_clock = 0.0
	_until = _due[-1] + READ_S + words.length() * READ_LETTER if not _due.is_empty() else 0.0
	reset_size()
	show()
	set_process(true)

func speaking() -> bool:
	return is_processing() and _clock < _until

func hush():
	_until = minf(_until, _clock)

func _process(dt: float):
	_clock += dt
	var n := _words.visible_characters
	var before := n
	while n >= 0 and n < _due.size() and _due[n] <= _clock: n += 1
	if n != before:
		_words.visible_characters = n
		if n / 2 != before / 2 and _words.text[n - 1] != " ": voice.blip(pitch)
	modulate.a = move_toward(modulate.a, 1.0 if _clock < _until else 0.0, dt * 5.0)
	if modulate.a <= 0.0:
		hide()
		set_process(false)
