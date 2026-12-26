extends Label3D
## A single short-lived line follows the bike, including in the shared camera.
const PALETTE := preload("res://ui/palette.gd")
const FEEL := preload("res://player/feel_prefs.gd")
const GLINT := preload("res://explore/glint.gd")
var _fade: Tween

static func show_on(rider: Node3D, words: String, best: bool):
	if rider.rumble and best: rider.rumble.give("find", 0.6)
	var cue := rider.get_node_or_null("TrickCue")
	if not cue:
		cue = new()
		cue.name = "TrickCue"
		rider.add_child(cue)
	cue.flash(words, best)

func _ready():
	billboard = BaseMaterial3D.BILLBOARD_ENABLED
	font = preload("res://ui/ui_fonts.gd").bold()
	font_size = 48
	pixel_size = 0.0055
	outline_size = 12
	outline_modulate = PALETTE.INK
	visibility_range_end = 24.0
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func flash(words: String, best: bool):
	if _fade: _fade.kill()
	text = ("★ " if best else "") + words
	modulate = PALETTE.GOLD if best else PALETTE.PAPER
	transparency = 0.0
	var rider := get_parent()
	position = Vector3.UP * (2.7 if rider.has_node("CoopTag") else 2.15)
	if rider.visual and rider.visual.get_meta("first_person_active", false):
		position = rider.to_local(rider.cam_xf * Vector3(0, 1.8, -6.0))
	_fade = create_tween().set_parallel()
	if not FEEL.reduce_motion():
		_fade.tween_property(self, "position:y", position.y + 0.18, 1.1)
		# A pair of small trail glints lift away from the back tire.
		for side in [-1.0, 1.0]:
			var spark := GLINT.star(self, Vector3(side * 0.18, 0.25, 0.55) - position, modulate, 16.0, 0.18)
			var glint := spark.create_tween().set_parallel()
			glint.tween_property(spark, "position", spark.position + Vector3(side * 0.45, 0.45, 0.55), 0.4)
			glint.tween_property(spark, "transparency", 1.0, 0.3).set_delay(0.1)
			glint.chain().tween_callback(spark.queue_free)
	_fade.tween_property(self, "transparency", 1.0, 0.35).set_delay(0.85)
	_fade.chain().tween_callback(queue_free)
