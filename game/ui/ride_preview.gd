extends TextureRect
## One photograph per destination. Hold the compressed textures only for the
## lifetime of the title page and keep at most two photographs on screen.
const FEEL = preload("res://player/feel_prefs.gd")
const HOME := "res://ui/loading/reedy.png"
const STORY := "res://ui/loading/story.png"
const FREE := "res://ui/loading/unity_park.png"
const PARTY := "res://ui/loading/party.png"
const SUNDAY := "res://sunday/liberty.png"
const FALLS := "res://ui/loading/falls_park.png"
const DUCKS := "res://ui/loading/derby.png"
const PHOTOS := {
	"NewGame": STORY, "FreePlay": FREE, "PartyMode": PARTY, "Sunday": SUNDAY,
	"GameSlots": HOME, "Friends": DUCKS, "Back": HOME,
}
const CAPTIONS := {
	"NewGame": "Deliver a pizza for Mike and meet your new neighbors in Greenville.",
	"FreePlay": "Ride out from Unity Park at your own pace. Find outings in your Journal.",
	"PartyMode": "Short games for the couch or online. Up to twelve players, one Golden Carrot.",
	"Sunday": "Take a short spin through miniature Greenville, with its own ride book.",
	"GameSlots": "Pick up a saved ride or make room for a new one.",
	"Friends": "Join an online ride or play side by side on this screen.",
	"Back": "Return to the main menu.",
}

var _shots: Dictionary
var _previous := TextureRect.new()
var _fade: Tween

func _init():
	name = "TitleBackground"
	for layer in [self, _previous]:
		layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		layer.set_anchors_preset(Control.PRESET_FULL_RECT)
		layer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		layer.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_previous)
	show_photo("")

func show_photo(choice: String):
	var path: String = PHOTOS.get(choice, HOME)
	if not _shots.has(path):
		_shots[path] = load(path)
	if texture == _shots[path]: return
	if _fade and _fade.is_valid(): _fade.kill()
	# If the user skips over a row, retain whichever image is most visible.
	if _previous.texture == null or _previous.modulate.a < .5:
		_previous.texture = texture
	texture = _shots[path]
	if not is_inside_tree() or FEEL.reduce_motion() or _previous.texture == texture:
		_previous.texture = null
		return
	_previous.modulate.a = 1.0
	_fade = create_tween().set_trans(Tween.TRANS_SINE)
	_fade.tween_property(_previous, "modulate:a", 0.0, .23)
	_fade.tween_callback(_previous.set_texture.bind(null))
