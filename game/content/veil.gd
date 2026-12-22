extends ColorRect
# A short warm dark over the picture while something is set right behind it: Veil.over(canvas, change). One at a time.
const DOWN_S := .3
const HOLD_S := .3
const UP_S := .6

static func over(canvas: CanvasLayer, change: Callable) -> bool:
	if canvas.has_node("Veil"): return false
	var veil: ColorRect = load("res://content/veil.gd").new()
	veil.name = "Veil"
	veil.color = Color(.05, .035, .02, 0.0)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(veil)
	var cover := veil.create_tween()
	cover.tween_property(veil, "color:a", 1.0, DOWN_S)
	cover.tween_callback(change)
	cover.tween_interval(HOLD_S)
	cover.tween_property(veil, "color:a", 0.0, UP_S)
	cover.tween_callback(veil.queue_free)
	return true
